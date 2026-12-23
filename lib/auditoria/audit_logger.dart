// O registro de auditoria do piloto.
//
// Quem usa chama duas coisas: `audited(nome, () async {...})` em volta de uma
// ação do cliente, e `AuditLogger.registrar(...)` para o resto. Antes de
// `iniciar` as duas não fazem nada além de rodar o corpo, então teste e
// ferramenta que não ligam a auditoria não a percebem.
//
// O caminho de um evento: Redactor -> memória -> disco -> servidor. O primeiro
// passo é obrigatório (ver Evento); o último só existe depois do aceite.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/registro_de_rede.dart';
import 'aparelho.dart';
import 'consentimento.dart';
import 'evento.dart';
import 'fila.dart';
import 'relato.dart';
import 'remetente.dart';

const _chaveDaAcao = #acaoAuditada;
const _chaveDaTela = #telaJaMudou;

/// Para gravar o que a tela já mostra: a ação que nascer em [gravar] sai como
/// otimista, e falhar nela é voltar atrás.
Future<T> telaJaMudou<T>(Future<T> Function() gravar) =>
    runZoned(gravar, zoneValues: const {_chaveDaTela: true});

/// Uma ação do cliente enquanto acontece.
class AcaoEmCurso {
  AcaoEmCurso(this.nome,
      {this.otimista = false, this.desfazer = false, this.dados = const {}});

  final String nome;
  final bool otimista;
  final bool desfazer;
  final Map<String, Object?> dados;
  final String tela = AuditLogger.telaAtual;
  final Stopwatch relogio = Stopwatch()..start();
  bool encerrada = false;
  final String correlacao = novoId();
  bool rollback = false;

  /// A falha de um pedaço interno, mesmo que a tela a tenha engolido para
  /// mostrar um aviso.
  Object? falha;
  final Map<String, int> _tentativas = {};

  static AcaoEmCurso? get atual => Zone.current[_chaveDaAcao] as AcaoEmCurso?;

  int _tentativa(String alvo) =>
      _tentativas.update(alvo, (n) => n + 1, ifAbsent: () => 1);
}

/// Roda [corpo] como uma ação do cliente: mede, registra o resultado e liga a
/// ele tudo o que o app pediu à rede no caminho.
///
/// Dentro de outra ação não abre uma segunda: o toque é um só. O erro segue
/// para quem chamou, do mesmo jeito que sem isto.
Future<T> audited<T>(
  String acao,
  Future<T> Function() corpo, {
  bool otimista = false,
  bool desfazer = false,
  Map<String, Object?> dados = const {},
}) async {
  if (!AuditLogger.ligado) return corpo();
  final deFora = AcaoEmCurso.atual;
  if (deFora != null) {
    try {
      return await corpo();
    } catch (e) {
      deFora.falha ??= e;
      rethrow;
    }
  }

  final jaMudou = Zone.current[_chaveDaTela] == true;
  final a = AcaoEmCurso(acao,
      otimista: otimista || jaMudou, desfazer: desfazer, dados: dados);
  return runZoned(() async {
    try {
      final r = await corpo();
      AuditLogger._fimDaAcao(a);
      return r;
    } catch (e, pilha) {
      a.falha = e;
      if (jaMudou) a.rollback = true;
      AuditLogger._fimDaAcao(a, pilha);
      rethrow;
    }
  }, zoneValues: {_chaveDaAcao: a});
}

class AuditLogger {
  AuditLogger._();

  static bool _iniciado = false;
  static late Directory _raiz;
  static late ServidorDaAuditoria _servidor;
  static late EnviarRelato _enviarRelato;
  static Aparelho aparelho = const Aparelho();
  static String _instalacao = '';

  static String? _uid;
  static Consentimento? consentimento;
  static FilaEmDisco? _fila;
  static LogLocal? _log;
  static CaixaDeRelatos? relatos;
  static Remetente? _remetente;

  static String _sessao = novoId();
  static DateTime _inicioDaSessao = DateTime.now();
  static DateTime? _foiParaOFundo;
  static String get telaAtual => _telaAtual;
  static String _telaAtual = 'desconhecida';
  static set telaAtual(String tela) {
    _telaAtual = tela;
    // Se o processo cair, a tela da queda é esta.
    if (_ciclo == null || _foiParaOFundo != null) return;
    SharedPreferences.getInstance()
        .then((p) => _marcarSessao(p, 'aberta'))
        .ignore();
  }

  static String _rede = 'desconhecida';
  static String? _plano;
  static Map<String, Object?> Function() _dadosDaSessao = () => const {};
  static Future<void> _troca = Future.value();

  static final List<Map<String, Object?>> _trilha = [];
  static final List<String> _naMemoria = [];
  static Timer? _gravacao;
  static Timer? _envio;
  static StreamSubscription<Object?>? _redeMudou;
  static StreamSubscription<Object?>? _contaMudou;
  static AppLifecycleListener? _ciclo;

  static final Map<String, _Repetido> _repetidos = {};

  /// Se o que acontece agora vira evento (no log, ou no log e na fila).
  static bool get ligado =>
      _iniciado && consentimento?.estado != Participacao.recusada;

  static bool get iniciado => _iniciado;
  static String get sessao => _sessao;

  static bool get _podeEnviar =>
      consentimento?.estado == Participacao.aceita;

  // ------------------------------------------------------------- vida

  static Future<void> iniciar({
    required Directory raiz,
    required ServidorDaAuditoria servidor,
    required EnviarRelato enviarRelato,
    Aparelho? emQualAparelho,
    String? uid,
    Stream<String?>? contas,
    Map<String, Object?> Function()? dadosDaSessao,
  }) async {
    if (_iniciado) return;
    _raiz = raiz;
    _servidor = servidor;
    _enviarRelato = enviarRelato;
    _dadosDaSessao = dadosDaSessao ?? () => const {};
    aparelho = emQualAparelho ?? await Aparelho.ler();
    final prefs = await SharedPreferences.getInstance();
    _instalacao = prefs.getString('piloto_instalacao') ?? novoId();
    await prefs.setString('piloto_instalacao', _instalacao);
    _novaSessao();
    await trocarConta(uid);
    _iniciado = true;

    RegistroDeRede.marcaDaChamada = () => AcaoEmCurso.atual;
    RegistroDeRede.aoTerminar = _requisicaoTerminou;
    _contaMudou = contas?.listen((u) => unawaited(trocarConta(u)));
    try {
      _anotarRede(await Connectivity().checkConnectivity());
      _redeMudou = Connectivity().onConnectivityChanged.listen((r) {
        final antes = _rede;
        _anotarRede(r);
        if (antes == 'offline' && _rede != 'offline') {
          unawaited(enviar(jaTemRede: true));
        }
      });
    } catch (_) {
      // Sem o plugin (testes): a rede fica como desconhecida.
    }
    _ciclo = AppLifecycleListener(
      onHide: () => unawaited(_paraOFundo()),
      onShow: _deVolta,
    );
    _envio = Timer.periodic(const Duration(minutes: 1), (_) {
      // Se o processo cair, a hora da queda é a deste último sinal.
      if (_foiParaOFundo == null) unawaited(_marcarSessao(prefs, 'aberta'));
      unawaited(enviar());
    });

    _fimDaAnterior(prefs);
    _registrarInicio('frio');
    await _marcarSessao(prefs, 'aberta');
  }

  /// Só para teste: desliga e esquece tudo o que está na memória. O disco
  /// fica, como numa morte do processo.
  @visibleForTesting
  static Future<void> morrer() async {
    _iniciado = false;
    _gravacao?.cancel();
    _gravacao = null;
    _envio?.cancel();
    await _redeMudou?.cancel();
    await _contaMudou?.cancel();
    _ciclo?.dispose();
    _ciclo = null;
    RegistroDeRede.marcaDaChamada = null;
    RegistroDeRede.aoTerminar = null;
    await _fila?.fechar();
    await _log?.terminar();
    for (final r in _repetidos.values) {
      r.fim.cancel();
    }
    _repetidos.clear();
    _naMemoria.clear();
    _trilha.clear();
    _uid = null;
    _fila = null;
    _log = null;
    relatos = null;
    _remetente = null;
    consentimento = null;
    _rede = 'desconhecida';
    _plano = null;
  }

  static void _registrarInicio(String inicio) =>
      registrar('sessao_inicio', dados: {
        'inicio': inicio,
        'memoria_mb': memoriaMb,
        ..._dadosDaSessao(),
      });

  static void _novaSessao() {
    _sessao = novoId();
    _inicioDaSessao = DateTime.now();
    _plano = null;
    _trilha.clear();
  }

  static Map<String, Object?> get _contexto => {
        'sessao': _sessao,
        'instalacao': _instalacao,
        'versao': aparelho.versao,
        'build': aparelho.build,
        'modelo': aparelho.modelo,
        'sistema': aparelho.sistema,
        'fuso': DateTime.now().timeZoneOffset.inMinutes,
      };

  /// O que acompanha um relato: a mesma identificação dos eventos.
  static Map<String, Object?> get contexto => {..._contexto, 'rede': _rede};

  /// Cada conta tem a sua pasta, a sua resposta ao termo e a sua fila.
  ///
  /// Uma troca espera a anterior: o login e o aviso do Auth chegam juntos.
  static Future<void> trocarConta(String? uid) =>
      _troca = _troca.then((_) => _trocarConta(uid)).catchError((Object e) {
        debugPrint('auditoria, troca de conta: $e');
      });

  static Future<void> _trocarConta(String? uid) async {
    if (uid == _uid && _log != null) return;
    if (_iniciado) await gravarAgora();
    _remetente?.parado = true;
    await _fila?.fechar();
    _uid = uid;

    final chave = uid == null
        ? 'sem_conta'
        : sha256.convert(utf8.encode(uid)).toString().substring(0, 16);
    final pasta = '${_raiz.path}/$chave';
    _log = LogLocal(Directory('$pasta/log'));
    _fila = null;
    _remetente = null;
    relatos = null;
    consentimento = null;
    if (uid == null) return;

    final c = Consentimento(chave, _servidor);
    await c.carregar();
    consentimento = c;
    _fila = FilaEmDisco(Directory('$pasta/fila'));
    relatos = CaixaDeRelatos(Directory('$pasta/relatos'), _enviarRelato);
    _ligarRemetente();
  }

  static void _ligarRemetente() {
    _remetente = Remetente(
      fila: _fila!,
      consentimento: consentimento!,
      servidor: _servidor,
      aoRecuperar: (falhas, lotes) => registrar('sincronizacao',
          ok: true, dados: {'falhas': falhas, 'fila': lotes}),
      aoPerderAceite: () async {
        await consentimento?.responder(Participacao.recusada);
        await consentimento?.jaNoServidor();
        await _limparAparelho();
        // Quem aceitar de novo precisa de um remetente que não esteja parado.
        if (_fila != null && consentimento != null) _ligarRemetente();
      },
    );
  }

  // --------------------------------------------------- consentimento

  /// Aceitar começa a valer daqui em diante: o que já estava no log local
  /// continua só no aparelho.
  static Future<void> aceitarTermo() async {
    await gravarAgora();
    await consentimento?.responder(Participacao.aceita);
    _plano = null;
    // O início desta sessão ficou só no log local.
    _registrarInicio('frio');
    unawaited(enviar(jaTemRede: true));
  }

  /// Recusar ou revogar: para a coleta e apaga o que estava no aparelho.
  static Future<void> recusarTermo() async {
    // O estado muda antes de esvaziar: nada novo entra no meio.
    final resposta = consentimento?.responder(Participacao.recusada);
    await _limparAparelho();
    await resposta;
    if (_fila != null && consentimento != null) _ligarRemetente();
    unawaited(enviar(jaTemRede: true));
  }

  static Future<void> _limparAparelho() async {
    _gravacao?.cancel();
    _gravacao = null;
    _naMemoria.clear();
    _trilha.clear();
    _remetente?.parado = true;
    await _fila?.esvaziar();
    await _log?.esvaziar();
    await relatos?.esvaziar();
  }

  /// A conta foi excluída: some com tudo dela no aparelho.
  static Future<void> esquecerConta() async {
    if (!_iniciado || _uid == null) return;
    consentimento?.estado = Participacao.recusada;
    await _limparAparelho();
    await consentimento?.esquecer();
    // Até a saída da conta, nada volta a ser gravado.
    consentimento?.estado = Participacao.recusada;
  }

  /// "Apagar meus dados de diagnóstico", a parte do aparelho. A coleta segue
  /// como o cliente a deixou. Espera o lote que já estava no ar: ele não pode
  /// chegar ao servidor depois do pedido de exclusão.
  static Future<void> apagarNoAparelho() async {
    final enviando = _remetente;
    await _limparAparelho();
    await enviando?.terminar();
    if (_fila != null && consentimento != null) _ligarRemetente();
  }

  // ------------------------------------------------------- registrar

  static void registrar(
    String tipo, {
    Severidade severidade = Severidade.info,
    String? tela,
    String? acao,
    num? ms,
    bool? ok,
    Object? erro,
    String? correlacao,
    String? sessao,
    DateTime? em,
    Map<String, Object?> dados = const {},
  }) {
    if (!ligado) return;
    try {
      final emCurso = AcaoEmCurso.atual;
      final e = Evento(
        tipo,
        severidade: severidade,
        tela: tela ?? telaAtual,
        acao: acao ?? emCurso?.nome,
        ms: ms,
        ok: ok,
        erro: erro,
        correlacao: correlacao ?? emCurso?.correlacao,
        rede: _rede,
        sessao: sessao,
        em: em,
        dados: dados,
      );
      _guardar(e);
    } catch (falha) {
      assert(() {
        debugPrint('auditoria: $falha');
        return true;
      }());
    }
  }

  static void _guardar(Evento e) {
    _trilha.add(e.passo);
    if (_trilha.length > 50) _trilha.removeAt(0);

    final linha = jsonEncode(e.toJson());
    // Antes de qualquer tentativa de envio, e antes da próxima linha do app.
    if (e.severidade.index >= Severidade.error.index) {
      if (_podeEnviar) {
        _fila?.gravarJa(_contexto, linha);
        Timer(const Duration(seconds: 2), () => unawaited(enviar()));
      }
      unawaited(_log?.gravar([linha]));
      return;
    }
    _naMemoria.add(linha);
    if (_naMemoria.length >= 20) {
      unawaited(gravarAgora());
    } else {
      _gravacao ??= Timer(const Duration(seconds: 2), gravarAgora);
    }
  }

  static Future<void> gravarAgora() async {
    _gravacao?.cancel();
    _gravacao = null;
    if (_naMemoria.isEmpty) return;
    final linhas = List.of(_naMemoria);
    _naMemoria.clear();
    await Future.wait([
      if (_podeEnviar && _fila != null) _fila!.gravar(_contexto, linhas),
      if (_log != null) _log!.gravar(linhas),
    ]);
  }

  static Future<void> enviar({bool jaTemRede = false}) async {
    if (!_iniciado || _rede == 'offline') return;
    // O relato foi mandado de propósito: não depende do aceite.
    await relatos?.enviarPendentes(jaTemRede: jaTemRede);
    final r = _remetente;
    if (r == null) return;
    await gravarAgora();
    await r.enviar(jaTemRede: jaTemRede);
  }

  static Future<int> bytesNaFila() async => await _fila?.bytes() ?? 0;

  /// Os últimos passos da sessão, já limpos.
  static List<Map<String, Object?>> get trilha => List.unmodifiable(_trilha);

  static Future<String> logLocal() async {
    await gravarAgora();
    return await _log?.ler() ?? '';
  }

  // ------------------------------------------------------------ erros

  /// Um erro que ninguém tratou, ou a falha de uma ação.
  static void erro(
    Object e,
    StackTrace? pilha, {
    Severidade severidade = Severidade.error,
    String? tela,
  }) {
    if (!ligado) return;
    final tipo = _tipoDoErro(e);
    // Um erro de layout se repete a cada quadro. O primeiro é gravado inteiro;
    // os iguais dos 10 s seguintes viram uma contagem.
    final chave = '$tipo|${tela ?? telaAtual}|${_primeiraLinha(pilha)}';
    final repetido = _repetidos[chave];
    if (repetido != null) {
      repetido.vezes++;
      return;
    }
    void gravar([int? vezes]) => registrar('erro',
            severidade: severidade,
            tela: tela,
            ok: false,
            erro: codigoDe(e),
            dados: {
              'erro_tipo': tipo,
              'mensagem': '$e',
              'pilha': pilha,
              'trilha': List.of(_trilha),
              if (vezes != null) 'repeticoes': vezes,
            });
    final novo = _Repetido();
    novo.fim = Timer(const Duration(seconds: 10), () {
      _repetidos.remove(chave);
      if (novo.vezes > 0) gravar(novo.vezes);
    });
    _repetidos[chave] = novo;
    gravar();
  }

  static String _primeiraLinha(StackTrace? pilha) =>
      pilha == null ? '' : '$pilha'.split('\n').first;

  // O nome privado (_TypeError) e o genérico (Map<...>) atrapalham o agrupar.
  static String _tipoDoErro(Object e) {
    final t = '${e.runtimeType}'.split('<').first.replaceFirst('_', '');
    if (e is FlutterError) return 'FlutterError';
    return t.endsWith('Error') || t.endsWith('Exception') ? t : 'OutroError';
  }

  static String codigoDe(Object e) => switch (e) {
        PostgrestException(:final code) => code ?? 'outro',
        AuthException(:final code, :final statusCode) =>
          code ?? statusCode ?? 'outro',
        TimeoutException() => 'timeout',
        SocketException() || http.ClientException() => 'sem_rede',
        _ => 'erro_do_app',
      };

  /// O que o cliente pediu acabou, mesmo que o código ainda vá mostrar outra
  /// coisa. Sem isto, entrar "demoraria" o tempo de ler o termo do piloto.
  static void encerrarAcao() {
    final a = AcaoEmCurso.atual;
    if (a != null) _fimDaAcao(a);
  }

  static void _fimDaAcao(AcaoEmCurso a, [StackTrace? pilha]) {
    if (a.encerrada) return;
    a.encerrada = true;
    final falha = a.falha;
    registrar('acao',
        severidade: falha == null ? Severidade.info : Severidade.warn,
        tela: a.tela,
        acao: a.nome,
        correlacao: a.correlacao,
        ms: a.relogio.elapsedMilliseconds,
        ok: falha == null,
        erro: falha == null ? null : codigoDe(falha),
        dados: {
          ...a.dados,
          if (a.otimista) 'otimista': true,
          if (a.rollback) 'rollback': true,
          if (a.desfazer) 'desfazer': true,
        });
    if (falha != null) erro(falha, pilha, tela: a.tela);
  }

  /// A tela mudou antes da resposta e teve de voltar atrás.
  static void marcarRollback() => AcaoEmCurso.atual?.rollback = true;

  /// Um passo da ação falhou, mas quem o chamou tratou sem deixar o erro subir.
  static void marcarFalha(Object e) => AcaoEmCurso.atual?.falha ??= e;

  // ------------------------------------------------------ requisições

  static const _daPropriaAuditoria = {
    'rpc/registrar_eventos',
    'rpc/responder_termo_do_piloto',
    'rpc/enviar_relato',
  };

  static void _requisicaoTerminou(ChamadaDeRede c) {
    if (_daPropriaAuditoria.contains(c.alvo)) return;
    final a = c.marca as AcaoEmCurso?;
    final ok = c.status >= 200 && c.status < 400;
    registrar('requisicao',
        severidade: ok ? Severidade.info : Severidade.warn,
        tela: c.tela,
        acao: a?.nome,
        correlacao: a?.correlacao,
        ms: c.ms,
        ok: ok,
        erro: ok ? null : (c.status == 0 ? 'sem_rede' : c.status),
        dados: {
          'alvo': c.alvo,
          'metodo': c.metodo,
          'status': c.status,
          'bytes': c.bytes,
          if (a != null) 'tentativa': a._tentativa('${c.metodo} ${c.alvo}'),
        });
  }

  // --------------------------------------------------------- sistema

  static void plano(String codigo) {
    if (_plano == codigo) return;
    _plano = codigo;
    registrar('plano', dados: {'plano': codigo});
  }

  /// Só quando muda. Negada depois de concedida é "revogada": foi o cliente,
  /// nas configurações do Android.
  static Future<void> permissao(String qual, bool concedida) async {
    if (!ligado) return;
    final prefs = await SharedPreferences.getInstance();
    final chave = 'piloto_permissao_$qual';
    final antes = prefs.getBool(chave);
    if (antes == concedida) return;
    await prefs.setBool(chave, concedida);
    registrar('permissao', ok: concedida, dados: {
      'permissao': qual,
      'estado': concedida
          ? 'concedida'
          : antes == true
              ? 'revogada'
              : 'negada',
    });
  }

  static int get memoriaMb => ProcessInfo.currentRss ~/ (1024 * 1024);

  static void _anotarRede(List<ConnectivityResult> r) {
    _rede = r.contains(ConnectivityResult.none) || r.isEmpty
        ? 'offline'
        : r.contains(ConnectivityResult.wifi)
            ? 'wifi'
            : r.contains(ConnectivityResult.mobile)
                ? 'movel'
                : 'outra';
  }

  // ---------------------------------------------------------- sessão

  static final List<void Function()> aoIrParaOFundo = [];
  static final List<void Function()> aoVoltar = [];

  static Future<void> _paraOFundo() async {
    _foiParaOFundo = DateTime.now();
    for (final f in aoIrParaOFundo) {
      f();
    }
    await gravarAgora();
    await _marcarSessao(await SharedPreferences.getInstance(), 'fundo');
    await enviar();
  }

  static void _deVolta() {
    final saiu = _foiParaOFundo;
    _foiParaOFundo = null;
    if (saiu != null &&
        DateTime.now().difference(saiu) > const Duration(minutes: 30)) {
      registrar('sessao_fim',
          em: saiu, ms: saiu.difference(_inicioDaSessao).inMilliseconds);
      unawaited(_trocarSessao());
    } else {
      SharedPreferences.getInstance()
          .then((p) => _marcarSessao(p, 'aberta'))
          .ignore();
    }
    for (final f in aoVoltar) {
      f();
    }
  }

  static Future<void> _trocarSessao() async {
    // O lote leva a sessão no cabeçalho: fecha o antigo antes de trocar.
    final gravou = gravarAgora();
    _novaSessao();
    _registrarInicio('quente');
    await gravou;
    await _marcarSessao(await SharedPreferences.getInstance(), 'aberta');
  }

  static Future<void> _marcarSessao(SharedPreferences prefs, String estado) =>
      prefs.setString(
          'piloto_sessao',
          jsonEncode({
            'id': _sessao,
            'inicio': _inicioDaSessao.millisecondsSinceEpoch,
            'visto': DateTime.now().millisecondsSinceEpoch,
            'estado': estado,
            'tela': _telaAtual,
          }));

  /// O app não tem um aviso confiável de que vai morrer: o fim de uma sessão é
  /// descoberto na abertura seguinte. Se ela não chegou a ir para o fundo, o
  /// processo caiu na mão do cliente.
  static void _fimDaAnterior(SharedPreferences prefs) {
    final texto = prefs.getString('piloto_sessao');
    if (texto == null) return;
    final j = jsonDecode(texto) as Map<String, dynamic>;
    final visto = DateTime.fromMillisecondsSinceEpoch(j['visto'] as int);
    final id = j['id'] as String;
    final tela = j['tela'] as String?;
    if (j['estado'] == 'aberta') {
      registrar('encerramento_anormal',
          severidade: Severidade.fatal,
          ok: false,
          sessao: id,
          tela: tela,
          em: visto);
    }
    registrar('sessao_fim',
        sessao: id,
        tela: tela,
        em: visto,
        ms: (j['visto'] as int) - (j['inicio'] as int));
  }
}

class _Repetido {
  late Timer fim;
  int vezes = 0;
}

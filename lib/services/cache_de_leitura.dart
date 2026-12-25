// As leituras das telas, guardadas em memória e em disco.
//
// A tela abre com a última resposta do banco e a conferência corre por trás; ela
// só se refaz se algo mudou. Isto mora abaixo do cliente do Supabase, na altura
// do HTTP, então nenhum repositório precisa saber que existe:
//
//   * só entra aqui o que roda dentro de uma [LeituraDeTela]. Leitura que decide
//     uma escrita (em qual fatura a compra cai, o que a rotina do mês já gerou)
//     vai sempre ao banco;
//   * o que vence uma resposta é a escrita, não o relógio: gravar numa tabela
//     vence tudo que a lê, inclusive pelas views;
//   * a chave é o endereço inteiro da consulta, e o mês faz parte dele: um mês
//     nunca responde por outro;
//   * a senha da sessão vence a cada hora, e renová-la é uma ida ao servidor. O
//     que está guardado aparece sem esperar por ela ([ClienteDeLeitura]).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/services/registro_de_rede.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Serve como está; serve a quem põe as mudanças do cliente por cima; ou só
/// serve se não houver rede.
enum _Validade { boa, coberta, vencida }

class _Guardada {
  _Guardada({
    required this.status,
    required this.corpo,
    required this.cabecalhos,
    required this.tabelas,
    required this.lidaEm,
    this.conferidaEm,
  });

  final int status;
  final Uint8List corpo;
  final Map<String, String> cabecalhos;

  /// De quais tabelas ela saiu.
  final Set<String> tabelas;

  /// Quando foi lida, no relógio de `Mudancas`.
  final int lidaEm;
  final DateTime? conferidaEm;
  var validade = _Validade.boa;

  /// Quantas gravações já feitas ela ainda não traz.
  var cobertas = 0;

  bool get deu => status >= 200 && status < 300;

  /// `content-range` traz a contagem, que não aparece no corpo.
  bool mesmaQue(_Guardada o) =>
      cabecalhos['content-range'] == o.cabecalhos['content-range'] &&
      listEquals(corpo, o.corpo);

  http.StreamedResponse resposta(http.BaseRequest pedido) =>
      http.StreamedResponse(
        http.ByteStream.fromBytes(corpo),
        status,
        contentLength: corpo.length,
        request: pedido,
        headers: cabecalhos,
      );
}

/// Uma consulta que uma tela fez, e a resposta que ela está mostrando.
class _Uso {
  _Uso(this.chave, this.pedido, this.guardada, this.limpezas);

  final String chave;
  final http.Request pedido;
  _Guardada guardada;

  /// Quantas limpezas já tinha havido quando a leitura começou.
  final int limpezas;
}

typedef _Busca = ({Set<String> tabelas, Future<_Guardada> resposta});

class CacheDeLeitura extends http.BaseClient {
  CacheDeLeitura(
    this._rede, {
    Future<Directory> Function()? pasta,
    this.descanso = const Duration(minutes: 1),
    this.maximoEmMemoria = 8 << 20,
  }) : _raiz = pasta ?? getApplicationCacheDirectory {
    atual = this;
  }

  static CacheDeLeitura? atual;

  final http.Client _rede;
  final Future<Directory> Function() _raiz;
  late final _cliente = ClienteDeLeitura(this);

  /// Uma resposta conferida há menos que isto não é conferida de novo: ir e
  /// voltar entre duas telas não baixa nada.
  final Duration descanso;
  final int maximoEmMemoria;

  /// Da usada há mais tempo para a mais recente.
  final _memoria = <String, _Guardada>{};
  var _bytes = 0;
  final _noAr = <String, _Busca>{};

  /// As escritas que o banco ainda não respondeu, e quantas já começaram em cada
  /// tabela. A leitura que cruza com uma delas pode ter visto o antes ou o
  /// depois.
  final _gravando = <Set<String>>[];
  final _escritas = <String, int>{};

  /// Quantas vezes alguém saiu da conta. A leitura anota o número ao começar, e
  /// não ao ir à rede: a saída pode chegar enquanto ela procura no disco.
  var _limpezas = 0;

  // ── o que é leitura, o que é escrita e em que tabelas ────────────────────

  static const _rest = '/rest/v1/';

  static const _funcoesQueLeem = {'rpc/month_report', 'rpc/my_plan'};

  static const _todas = '*';

  /// De onde cada view tira os números. A função que não está aqui lê de tudo.
  static const _tabelasDaView = {
    'account_balances': {'accounts', 'transactions'},
    'user_balances': {'accounts', 'transactions'},
    'card_invoice_totals': {'card_invoices', 'transactions'},
    'monthly_summary': {'transactions'},
    'client_overview': {_todas},
    'rpc/my_plan': {'subscriptions'},
  };

  static const _tabelasDaFuncao = {
    'rpc/settle_transaction': {'transactions'},
    'rpc/unsettle_transaction': {'transactions'},
    'rpc/pay_card_invoice': {'transactions'},
    'rpc/undo_invoice_payment': {'transactions'},
    'rpc/mudar_lancamentos': {'transactions'},
    'rpc/importar_planilha': {
      'transactions', 'csv_imports', 'sms_imported_hashes', //
    },
    'rpc/desfazer_importacao': {
      'transactions', 'csv_imports', 'sms_imported_hashes', //
    },
    // Só anota quem fez o quê; nenhuma tela lê.
    'rpc/audit': <String>{},
    // Só leem.
    'rpc/export_my_data': <String>{},
    'rpc/grupo_do_convite': <String>{},
    'rpc/resumo_dos_meus_diagnosticos': <String>{},
    // O diagnóstico do piloto tem as próprias tabelas. Sem isto, cada lote de
    // eventos enviado jogaria fora tudo que está guardado.
    'rpc/registrar_eventos': <String>{},
    'rpc/enviar_relato': {'bug_reports'},
    'rpc/apagar_meus_diagnosticos': {'audit_events', 'bug_reports'},
    'rpc/responder_termo_do_piloto': {'consents', 'audit_events'},
  };

  static Set<String> _lidasPor(String alvo, Uri url) {
    if (alvo.startsWith('rpc/')) return _tabelasDaView[alvo] ?? const {_todas};
    final embutidas = RegExp(r'(\w+)(?:!\w+)?\(')
        .allMatches(url.queryParameters['select'] ?? '')
        .map((m) => m[1]!);
    return {
      for (final t in [alvo, ...embutidas]) ...(_tabelasDaView[t] ?? {t}),
    };
  }

  /// Apagar nas outras solta ou leva junto linhas de mais tabelas.
  static const _semDependentes = {
    'transactions',
    'spending_goals',
    'savings_goals',
    'subcategories',
    'group_members',
    'recommendations',
    'meetings',
    'professional_notes',
  };

  static Set<String> _escritasPor(String alvo, String metodo) =>
      alvo.startsWith('rpc/')
          ? _tabelasDaFuncao[alvo] ?? const {_todas}
          : metodo == 'DELETE' && !_semDependentes.contains(alvo)
              ? const {_todas}
              : {alvo};

  static bool _tocam(Set<String> escritas, Set<String> lidas) =>
      escritas.isNotEmpty &&
      (escritas.contains(_todas) ||
          lidas.contains(_todas) ||
          escritas.any(lidas.contains));

  @override
  Future<http.StreamedResponse> send(http.BaseRequest pedido) {
    final onde = pedido.url.path.indexOf(_rest);
    if (onde < 0) return _rede.send(pedido);

    final alvo = pedido.url.path.substring(onde + _rest.length);
    final le = pedido.method == 'GET' ||
        pedido.method == 'HEAD' ||
        _funcoesQueLeem.contains(alvo);
    if (!le) return _escrever(pedido, _escritasPor(alvo, pedido.method));

    final rodada = LeituraDeTela._aqui;
    final usuario = _usuario;
    if (rodada == null || usuario == null || pedido is! http.Request) {
      return _mandar(pedido);
    }
    return _ler(pedido, usuario, _lidasPor(alvo, pedido.url), rodada);
  }

  // ── quem pede ────────────────────────────────────────────────────────────

  static GoTrueClient get _conta => Supabase.instance.client.auth;

  static String? get _usuario => _conta.currentUser?.id;

  /// Uma senha que o banco ainda aceita: a mesma conta que o cliente do Supabase
  /// faz antes de cada pedido.
  static Future<String?> _senha() async {
    final conta = _conta;
    if (conta.currentSession?.isExpired ?? false) {
      try {
        await conta.refreshSession();
      } catch (_) {
        // Ela é dada como vencida um pouco antes da hora.
        final ate = (conta.currentSession?.expiresAt ?? 0) * 1000;
        if (DateTime.now().millisecondsSinceEpoch > ate) rethrow;
      }
    }
    return conta.currentSession?.accessToken;
  }

  /// O que vem de uma leitura chegou aqui sem esperar a senha.
  Future<http.StreamedResponse> _mandar(http.BaseRequest pedido) async {
    if (LeituraDeTela._aqui != null) {
      if (await _senha() case final senha?) {
        pedido.headers['Authorization'] = 'Bearer $senha';
      }
    }
    return _rede.send(pedido);
  }

  // ── leitura ──────────────────────────────────────────────────────────────

  Future<http.StreamedResponse> _ler(http.Request pedido, String usuario,
      Set<String> tabelas, _Rodada rodada) async {
    final chave = _chave(pedido, usuario);
    final limpezas = _limpezas;
    final idade = IdadeDaLeitura.aqui;
    rodada.tabelas.addAll(tabelas);
    if (idade == null) rodada.semMudancas.addAll(tabelas);

    http.StreamedResponse servir(_Guardada g) {
      rodada.usos.add(_Uso(chave, pedido, g, limpezas));
      idade?.vale(g.lidaEm);
      return g.resposta(pedido);
    }

    final guardada =
        _daMemoria(chave) ?? await _doDisco(chave, tabelas, limpezas);
    final serve = switch (guardada?.validade) {
      _ when rodada.daRede => false,
      _Validade.boa => true,
      _Validade.coberta => idade != null,
      _Validade.vencida || null => false,
    };
    if (serve) {
      final resposta = servir(guardada!);
      if (_velha(guardada) && !rodada.adiantada) {
        _conferir(rodada.usos.last, rodada);
      }
      return resposta;
    }

    try {
      final nova = await _buscar(chave, pedido, tabelas, limpezas);
      if (!nova.deu) rodada.faltou = true;
      if (nova.validade == _Validade.vencida) rodada.cruzou = true;
      return servir(nova);
    } catch (_) {
      rodada.faltou = true;
      // Sem rede, o que se sabia é melhor que uma tela vazia.
      if (guardada == null) rethrow;
      idade?.vale(guardada.lidaEm);
      return guardada.resposta(pedido);
    }
  }

  bool _velha(_Guardada g) {
    final em = g.conferidaEm;
    return em == null ||
        g.validade != _Validade.boa && g.deu ||
        DateTime.now().difference(em) > descanso;
  }

  /// Pergunta ao banco, por trás, se ele ainda diz o que a tela mostra.
  Future<void> _conferir(_Uso uso, _Rodada rodada) async {
    try {
      final nova = await _buscar(
          uso.chave, uso.pedido, uso.guardada.tabelas, uso.limpezas);
      if (!nova.deu) rodada.faltou = true;
    } catch (_) {
      rodada.faltou = true;
    }
  }

  /// Chegou a resposta de uma consulta que telas abertas já mostram: quem está
  /// com outra se refaz.
  void _comparar(String chave, _Guardada nova) {
    for (final l in LeituraDeTela._vivas) {
      for (final uso in l._atual?.usos ?? const <_Uso>[]) {
        if (uso.chave != chave) continue;
        if (nova.mesmaQue(uso.guardada)) {
          uso.guardada = nova;
        } else {
          l._refazerDaquiAPouco(coberta: false);
        }
      }
    }
  }

  /// Vai ao banco. Duas telas que pedem a mesma coisa ao mesmo tempo dividem a
  /// resposta.
  Future<_Guardada> _buscar(
      String chave, http.Request pedido, Set<String> tabelas, int limpezas) {
    if (_noAr[chave] case final busca?) return busca.resposta;

    final antes = _carimbo(tabelas);
    final cruza = _gravandoEm(tabelas);
    Future<_Guardada> buscar() async {
      final em = Mudancas.instancia.agora();
      final r = await _perguntar(pedido).timeout(_espera);
      final nova = _Guardada(
        status: r.statusCode,
        corpo: r.bodyBytes,
        cabecalhos: r.headers,
        tabelas: tabelas,
        lidaEm: em,
        conferidaEm: DateTime.now(),
      );
      if (nova.deu && limpezas == _limpezas) {
        if (cruza || antes != _carimbo(tabelas)) {
          nova.validade = _Validade.vencida;
        }
        _guardar(chave, nova);
        _comparar(chave, nova);
      }
      return nova;
    }

    late final _Busca busca;
    busca = (
      tabelas: tabelas,
      resposta: buscar().whenComplete(() {
        if (_noAr[chave] == busca) _noAr.remove(chave);
      }),
    );
    _noAr[chave] = busca;
    return busca.resposta;
  }

  int _carimbo(Set<String> tabelas) => tabelas.contains(_todas)
      ? _escritas.values.fold(0, (a, b) => a + b)
      : [_todas, ...tabelas].fold(0, (a, t) => a + (_escritas[t] ?? 0));

  bool _gravandoEm(Set<String> tabelas) =>
      _gravando.any((g) => _tocam(g, tabelas));

  static String _chave(http.Request p, String usuario) => [
        usuario,
        p.method,
        p.url,
        for (final c in const ['accept', 'prefer', 'range'])
          p.headers.entries
              .where((e) => e.key.toLowerCase() == c)
              .map((e) => e.value)
              .join(),
        if (p.method == 'POST') p.body,
      ].join(' ');

  /// O cliente do Supabase não tem prazo: uma conexão que morreu calada deixaria
  /// a tela esperando para sempre.
  static const _espera = Duration(seconds: 30);

  /// Sempre uma cópia: o mesmo pedido é repetido a cada conferência.
  Future<http.Response> _perguntar(http.Request p) async {
    final copia = http.Request(p.method, p.url)
      ..headers.addAll(p.headers)
      ..bodyBytes = p.bodyBytes;
    if (await _senha() case final senha?) {
      copia.headers['Authorization'] = 'Bearer $senha';
    }
    return http.Response.fromStream(await _rede.send(copia));
  }

  // ── escrita ──────────────────────────────────────────────────────────────

  /// `Mudancas` guarda as últimas 200. Bem antes disso a tela relê.
  static const _maximoCobertas = 50;

  Future<http.StreamedResponse> _escrever(
      http.BaseRequest pedido, Set<String> tabelas) async {
    if (tabelas.isEmpty) return _mandar(pedido);
    // Só o lançamento aparece na tela antes de gravar. A fatura que nasce com a
    // compra, não.
    final coberta =
        Mudancas.aTelaJaMostra && tabelas.every((t) => t == 'transactions');
    for (final t in tabelas) {
      _escritas[t] = (_escritas[t] ?? 0) + 1;
    }
    _gravando.add(tabelas);
    try {
      final r = await _mandar(pedido);
      _gravando.remove(tabelas);
      // Só a recusa do banco é certeza de que nada mudou.
      _vencer(tabelas, coberta: coberta, gravou: r.statusCode < 400);
      return r;
    } catch (_) {
      // Sem resposta não é o mesmo que sem gravação: conferir quando der. O
      // disco fica como está, que sem rede é só o que há para mostrar.
      _gravando.remove(tabelas);
      _vencer(tabelas, coberta: coberta, noDisco: false);
      rethrow;
    }
  }

  void _vencer(Set<String> tabelas,
      {required bool coberta, bool gravou = true, bool noDisco = true}) {
    if (gravou) {
      for (final g in _memoria.values) {
        if (_tocam(tabelas, g.tabelas) && g.validade != _Validade.vencida) {
          g.validade = coberta && ++g.cobertas < _maximoCobertas
              ? _Validade.coberta
              : _Validade.vencida;
        }
      }
      _noAr.removeWhere((_, b) => _tocam(tabelas, b.tabelas));
      if (noDisco) {
        _aGravar.removeWhere((_, g) => _tocam(tabelas, g.tabelas));
        _emDisco((pasta) async {
          await for (final f in pasta.list()) {
            if (_tocam(tabelas, _tabelasDoArquivo(f))) await f.delete();
          }
        });
      }
    }
    for (final l in LeituraDeTela._vivas) {
      final r = l._atual;
      if (r == null || !_tocam(tabelas, r.tabelas)) continue;
      if (!gravou && !r.cruzou) continue;
      final jaMostra = coberta && !r.cruzou;
      // Quem soma as mudanças ao que leu já está certo. De tempos em tempos
      // relê assim mesmo: a lista de mudanças não cresce para sempre.
      if (jaMostra &&
          !_tocam(tabelas, r.semMudancas) &&
          ++r.cobertas < _maximoCobertas) {
        continue;
      }
      l._refazerDaquiAPouco(coberta: jaMostra);
    }
  }

  // ── memória e disco ──────────────────────────────────────────────────────

  _Guardada? _daMemoria(String chave) {
    final g = _memoria.remove(chave);
    if (g != null) _memoria[chave] = g;
    return g;
  }

  void _naMemoria(String chave, _Guardada g) {
    _bytes += g.corpo.length - (_memoria.remove(chave)?.corpo.length ?? 0);
    _memoria[chave] = g;
    while (_bytes > maximoEmMemoria && _memoria.length > 1) {
      _bytes -= _memoria.remove(_memoria.keys.first)!.corpo.length;
    }
  }

  void _guardar(String chave, _Guardada nova) {
    final antiga = _memoria[chave];
    final jaEmDisco = antiga != null &&
        antiga.validade == _Validade.boa &&
        antiga.mesmaQue(nova);
    _naMemoria(chave, nova);
    if (nova.validade != _Validade.boa || jaEmDisco) return;
    _aGravar[chave] = nova;
    _gravarUma();
  }

  /// O que ainda vai para o disco. Uma a uma, e quem lê ou apaga passa na
  /// frente: na abertura chegam dezenas de respostas de uma vez, e a primeira
  /// tela que o cliente abria esperava por todas.
  final _aGravar = <String, _Guardada>{};
  Future<void>? _gravacao;

  void _gravarUma() {
    if (_gravacao != null || _aGravar.isEmpty) return;
    final MapEntry(key: chave, value: nova) = _aGravar.entries.first;
    bool aindaVale() => identical(_aGravar[chave], nova);

    _gravacao = _emDisco((pasta) async {
      // Pode ter vencido enquanto esperava a vez.
      if (!aindaVale()) return;
      final f = _arquivo(pasta, chave, nova.tabelas);
      // Por outro nome e depois troca: o app fechado no meio não deixa um
      // arquivo pela metade.
      final novo = File('${f.path}.novo');
      final cabeca = jsonEncode({
        'chave': chave,
        'status': nova.status,
        'cabecalhos': nova.cabecalhos,
      });
      final tudo = BytesBuilder(copy: false)
        ..add(utf8.encode('$cabeca\n'))
        ..add(nova.corpo);
      await novo.writeAsBytes(tudo.takeBytes());
      await novo.rename(f.path);
    }).whenComplete(() {
      if (aindaVale()) _aGravar.remove(chave);
      _gravacao = null;
      _gravarUma();
    });
  }

  Future<_Guardada?> _doDisco(
      String chave, Set<String> tabelas, int limpezas) async {
    if (_aGravar[chave] case final g?) {
      _naMemoria(chave, g);
      return g;
    }
    // Vencer apaga o arquivo, e as operações correm em ordem: o que ainda está
    // aqui traz tudo que foi gravado até agora.
    final em = Mudancas.instancia.agora();
    _Guardada? achada;
    await _emDisco((pasta) async {
      final f = _arquivo(pasta, chave, tabelas);
      if (!await f.exists()) return;
      final tudo = await f.readAsBytes();
      final fim = tudo.indexOf(10);
      final cabeca =
          jsonDecode(utf8.decode(Uint8List.sublistView(tudo, 0, fim)));
      if (cabeca['chave'] != chave) return;
      achada = _Guardada(
        status: cabeca['status'],
        corpo: Uint8List.sublistView(tudo, fim + 1),
        cabecalhos: Map<String, String>.from(cabeca['cabecalhos']),
        tabelas: tabelas,
        lidaEm: em,
      );
    });
    // Saíram da conta enquanto o disco respondia.
    if (limpezas != _limpezas) return null;
    // Enquanto o disco respondia, a rede pode ter chegado antes.
    if (_memoria[chave] case final g?) return g;
    if (achada case final g?) _naMemoria(chave, g);
    return achada;
  }

  /// Uma operação por vez, na ordem em que foram pedidas: a resposta velha não
  /// pode ser gravada depois de vencida.
  Future<void> _disco = Future.value();

  @visibleForTesting
  Future<void> get discoEmDia async {
    while (_gravacao != null) {
      await _gravacao;
    }
    await _disco;
  }

  Future<void> _emDisco(Future<void> Function(Directory pasta) fazer) {
    final usuario = _usuario;
    return _disco = _disco.then((_) async {
      if (usuario == null) return;
      try {
        final pasta = Directory('${(await _raiz()).path}/leituras/$usuario');
        await pasta.create(recursive: true);
        await fazer(pasta);
      } catch (e) {
        debugPrint('CacheDeLeitura: disco — $e');
      }
    });
  }

  static File _arquivo(Directory pasta, String chave, Set<String> tabelas) {
    final de = tabelas.contains(_todas) ? 'todas' : tabelas.join('+');
    return File(
        '${pasta.path}/$de~${const Uuid().v5(Namespace.url.value, chave)}');
  }

  static Set<String> _tabelasDoArquivo(FileSystemEntity f) {
    final de = f.uri.pathSegments.last.split('~').first;
    return de == 'todas' ? const {_todas} : de.split('+').toSet();
  }

  /// Ao sair da conta: nada do que o cliente leu fica no aparelho.
  Future<void> limpar() {
    _limpezas++;
    _memoria.clear();
    _bytes = 0;
    _noAr.clear();
    _aGravar.clear();
    return _disco = _disco.then((_) async {
      try {
        final pasta = Directory('${(await _raiz()).path}/leituras');
        if (await pasta.exists()) await pasta.delete(recursive: true);
      } catch (e) {
        debugPrint('CacheDeLeitura: não apagou o disco — $e');
      }
    });
  }

  /// O que ninguém abre há [dias] sai do disco.
  Future<void> arrumar({int dias = 30}) => _emDisco((pasta) async {
        final limite = DateTime.now().subtract(Duration(days: dias));
        await for (final f in pasta.list()) {
          if ((await f.stat()).modified.isBefore(limite)) await f.delete();
        }
      });

  /// A internet voltou: as telas que ficaram sem resposta tentam de novo.
  void aRedeVoltou() {
    for (final l in LeituraDeTela._vivas) {
      if (l._atual?.faltou ?? false) l._refazerDaquiAPouco(coberta: false);
    }
  }

  /// Lê agora o que a próxima tela vai pedir. O que já está guardado fica como
  /// está: quem confere é a tela, quando abrir.
  static Future<void> adiantar(Future<void> Function() ler) async {
    final leitura = LeituraDeTela(ler);
    try {
      await RegistroDeRede.adiantando(
          () => leitura._rodar(_Rodada(leitura, adiantada: true)));
    } catch (_) {
      // Ninguém está esperando por isto.
    } finally {
      leitura.encerrar();
    }
  }

  @override
  void close() => _rede.close();
}

/// Uma execução de uma [LeituraDeTela].
class _Rodada {
  _Rodada(
    this.dona, {
    this.daRede = false,
    this.silenciosa = false,
    this.adiantada = false,
  });

  final LeituraDeTela dona;
  final bool daRede;
  final bool silenciosa;
  final bool adiantada;
  final tabelas = <String>{};

  /// As lidas sem [datado]: esta tela não sabe das mudanças do cliente nelas.
  final semMudancas = <String>{};

  /// Quantas gravações ela mostrou sem precisar reler.
  var cobertas = 0;
  final usos = <_Uso>[];

  /// Alguma consulta ficou sem resposta.
  var faltou = false;

  /// Alguma cruzou com uma gravação: não dá para saber se já a trazia.
  var cruzou = false;

  var terminou = false;

  /// Pediram para refazer enquanto ela corria.
  var refazer = false;
}

/// O que uma tela lê para se montar.
///
/// [rodar] termina com o que já se sabia, e a tela aparece. Se a conferência
/// trouxer algo diferente, ou se alguém gravar no que ela leu, a leitura roda de
/// novo sozinha, em silêncio.
class LeituraDeTela {
  LeituraDeTela(this._ler);

  static final _vivas = <LeituraDeTela>{};

  final Future<void> Function() _ler;
  _Rodada? _atual;
  Timer? _agendada;
  var _comPressa = false;

  static _Rodada? get _aqui => Zone.current[_Rodada] as _Rodada?;

  /// O cliente do Supabase para o que corre dentro de uma leitura; nulo fora
  /// dela.
  static SupabaseClient? get cliente =>
      _aqui == null ? null : CacheDeLeitura.atual?._cliente;

  /// A tela já tem o que mostrar: nada de esqueleto, nem de aviso se falhar.
  static bool get silenciosa => _aqui?.silenciosa ?? false;

  /// Pediram outra leitura depois desta, ou a tela fechou: o que ela trouxer
  /// não serve mais a ninguém.
  static bool get superada {
    final r = _aqui;
    return r != null && !identical(r.dona._atual, r);
  }

  /// A leitura não deu, mesmo que a consulta nem tenha saído do aparelho. Ela se
  /// repete sozinha, e na hora se a internet voltar.
  static void falhou() => _aqui?.faltou = true;

  /// Alguma consulta desta leitura ficou sem resposta.
  static bool get faltou => _aqui?.faltou ?? false;

  /// Para o que decide uma escrita no meio de uma leitura: vai ao banco.
  static Future<T> direto<T>(Future<T> Function() ler) =>
      runZoned(ler, zoneValues: {_Rodada: null});

  /// [daRede] é para quem puxou a lista para atualizar: espera o banco.
  Future<void> rodar({bool daRede = false}) =>
      _rodar(_Rodada(this, daRede: daRede));

  /// A tela voltou a aparecer. Quem grava já a refaz; só falta saber se algo
  /// mudou fora daqui. Sem novidade, nada é redesenhado.
  void conferir() {
    final (r, cache) = (_atual, CacheDeLeitura.atual);
    if (r?.terminou == false) return;
    if (cache == null || r == null || r.faltou) {
      unawaited(r == null ? rodar() : _refazer());
      return;
    }
    for (final uso in r.usos) {
      if (cache._velha(uso.guardada)) cache._conferir(uso, r);
    }
  }

  Future<void> _rodar(_Rodada r) async {
    _agendada?.cancel();
    _comPressa = false;
    _vivas.add(this);
    _atual = r;
    try {
      await runZoned(_ler, zoneValues: {_Rodada: r, IdadeDaLeitura: null});
    } finally {
      r.terminou = true;
      if (identical(_atual, r)) _aoTerminar(r);
    }
  }

  void _aoTerminar(_Rodada r) {
    final cache = CacheDeLeitura.atual;
    // Se a gravação ainda está no ar, o fim dela é que manda refazer.
    final gravou = r.cruzou && !(cache?._gravandoEm(r.tabelas) ?? false);
    if (r.refazer || gravou) {
      _refazerDaquiAPouco(coberta: false);
    } else if (r.faltou && cache != null) {
      _agendada = Timer(const Duration(seconds: 15), _refazer);
    }
  }

  /// Por trás, com a tela já montada: se falhar, fica o que está nela.
  Future<void> _refazer() async {
    // A leitura que alguém está esperando termina primeiro.
    if (_atual case final r? when !r.terminou) {
      r.refazer = true;
      return;
    }
    try {
      await _rodar(_Rodada(this, silenciosa: true));
    } catch (e) {
      debugPrint('LeituraDeTela: não refez — $e');
    }
  }

  /// Vários toques seguidos viram uma releitura só. O que a tela já mostra pode
  /// esperar o cliente parar; o que ela ainda não sabe, não.
  void _refazerDaquiAPouco({required bool coberta}) {
    if (coberta && _comPressa) return;
    _comPressa = !coberta;
    _agendada?.cancel();
    _agendada = Timer(Duration(milliseconds: coberta ? 2000 : 150), _refazer);
  }

  void encerrar() {
    _agendada?.cancel();
    _atual = null;
    _vivas.remove(this);
  }
}

/// O mesmo banco e a mesma sessão, sem esperar a senha antes de cada pedido: quem
/// a renova é o cache, e só quando precisa mesmo ir ao banco.
class ClienteDeLeitura extends SupabaseClient {
  ClienteDeLeitura(CacheDeLeitura cache)
      : super(
          _endereco,
          '${_conta.headers['apikey']}',
          httpClient: cache,
          accessToken: () async => _conta.currentSession?.accessToken,
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        );

  static GoTrueClient get _conta => Supabase.instance.client.auth;

  static String get _endereco =>
      Supabase.instance.client.rest.url.replaceFirst('/rest/v1', '');

  @override
  GoTrueClient get auth => _conta;
}

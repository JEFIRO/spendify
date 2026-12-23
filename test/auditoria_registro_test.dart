// A fila, o consentimento e o envio, com um servidor de mentira que deduplica
// pelo id, como o de verdade (0039).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/aparelho.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/auditoria/consentimento.dart';
import 'package:spendify/auditoria/evento.dart';
import 'package:spendify/auditoria/fila.dart';
import 'package:spendify/auditoria/remetente.dart';
import 'package:spendify/auditoria/telas.dart';
import 'package:spendify/services/registro_de_rede.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Servidor implements ServidorDaAuditoria {
  bool semRede = false;

  /// Segura a resposta, como uma rede lenta.
  Completer<void>? lenta;

  /// Grava, mas a resposta se perde no caminho.
  bool respostaPerdida = false;
  String? versao;
  final eventos = <String, Map<String, Object?>>{};
  final contextos = <Map<String, Object?>>[];
  int recebidos = 0;

  void _rede() {
    if (semRede) throw const SocketException('sem rede');
  }

  @override
  Future<void> enviarEventos(Map<String, Object?> contexto,
      List<Map<String, Object?>> lote) async {
    _rede();
    if (versao == null) {
      throw const PostgrestException(message: 'recusado', code: '42501');
    }
    await lenta?.future;
    contextos.add(contexto);
    for (final e in lote) {
      recebidos++;
      eventos[e['id']! as String] = e;
    }
    if (respostaPerdida) throw TimeoutException('resposta');
  }

  @override
  Future<String?> versaoAceita() async {
    _rede();
    return versao;
  }

  @override
  Future<void> aceitar(String v, DateTime em) async {
    _rede();
    versao = v;
  }

  @override
  Future<void> revogar(DateTime em) async {
    _rede();
    versao = null;
  }

  Iterable<Map<String, Object?>> tipo(String t) =>
      eventos.values.where((e) => e['tipo'] == t);
}

/// O Windows recusa apagar um arquivo que uma leitura ainda não soltou.
Future<void> _apagar(Directory pasta) async {
  for (var i = 0; i < 50; i++) {
    try {
      return pasta.deleteSync(recursive: true);
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
  pasta.deleteSync(recursive: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory raiz;
  late _Servidor servidor;
  late List<Map<String, Object?>> relatos;

  Future<void> abrirApp({String? uid = 'conta-1'}) => AuditLogger.iniciar(
        raiz: raiz,
        servidor: servidor,
        enviarRelato: (r) async {
          if (servidor.semRede) throw const SocketException('sem rede');
          relatos.add(r);
        },
        emQualAparelho: const Aparelho(
            versao: '1.0.0',
            build: '7',
            modelo: 'SM-A115M',
            sistema: 'Android 12'),
        uid: uid,
      );

  String noDisco() => [
        for (final f in raiz.listSync(recursive: true))
          if (f is File) f.readAsStringSync(),
      ].join('\n');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    raiz = Directory.systemTemp.createTempSync('auditoria');
    servidor = _Servidor();
    relatos = [];
  });
  tearDown(() async {
    await AuditLogger.morrer();
    await _apagar(raiz);
  });

  test('erro sem rede fica no disco, sobrevive ao reinício e chega uma vez',
      () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    await AuditLogger.enviar(jaTemRede: true);
    servidor.semRede = true;

    AuditLogger.erro(StateError('quebrou'), StackTrace.current);
    // Já está no disco antes de qualquer envio, sem esperar nada.
    expect(noDisco(), contains('StateError'));
    await AuditLogger.enviar(jaTemRede: true);
    expect(servidor.tipo('erro'), isEmpty);

    await AuditLogger.morrer();
    await abrirApp();
    expect(AuditLogger.consentimento!.estado, Participacao.aceita);

    // A primeira resposta se perde: o lote vai de novo.
    servidor
      ..semRede = false
      ..respostaPerdida = true;
    await AuditLogger.enviar(jaTemRede: true);
    servidor.respostaPerdida = false;
    await AuditLogger.enviar(jaTemRede: true);

    expect(servidor.tipo('erro'), hasLength(1));
    expect(servidor.recebidos, greaterThan(servidor.eventos.length));
    expect(servidor.tipo('erro').single['sev'], 'error');
    await AuditLogger.enviar(jaTemRede: true);
    expect(await AuditLogger.bytesNaFila(), lessThan(2000));
  });

  test('o app que caiu na mão do cliente conta a queda na abertura seguinte',
      () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    final sessao = AuditLogger.sessao;
    AuditLogger.telaAtual = 'NewEntryScreen';
    await pumpEventQueue();
    await AuditLogger.morrer();
    AuditLogger.telaAtual = 'splash';
    await abrirApp();
    await AuditLogger.enviar(jaTemRede: true);
    final queda = servidor.tipo('encerramento_anormal').single;
    expect(queda['sev'], 'fatal');
    expect(queda['sessao'], sessao);
    expect(queda['tela'], 'NewEntryScreen');
  });

  test('sem resposta ao termo, só o log do aparelho', () async {
    await abrirApp();
    AuditLogger.erro(StateError('quebrou'), StackTrace.current);
    await audited('efetivar', () async {});
    await AuditLogger.enviar(jaTemRede: true);
    expect(servidor.recebidos, 0);
    expect(await AuditLogger.bytesNaFila(), 0);
    expect(await AuditLogger.logLocal(), contains('efetivar'));

    // Aceitar depois não manda o que ficou para trás.
    await AuditLogger.aceitarTermo();
    await AuditLogger.enviar(jaTemRede: true);
    expect(servidor.tipo('sessao_inicio'), isNotEmpty);
    expect(servidor.tipo('acao'), isEmpty);
    expect(servidor.tipo('erro'), isEmpty);
  });

  test('sem conta aberta, nada sai', () async {
    await abrirApp(uid: null);
    AuditLogger.erro(StateError('quebrou'), StackTrace.current);
    await AuditLogger.enviar(jaTemRede: true);
    expect(servidor.recebidos, 0);
  });

  test('revogar para a coleta, apaga a fila e vale mesmo sem rede', () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    await AuditLogger.enviar(jaTemRede: true);
    servidor.semRede = true;
    await audited('efetivar', () async {});
    await AuditLogger.gravarAgora();
    expect(await AuditLogger.bytesNaFila(), greaterThan(0));

    final antes = servidor.recebidos;
    await AuditLogger.recusarTermo();
    expect(await AuditLogger.bytesNaFila(), 0);
    expect(noDisco(), isEmpty);
    expect(AuditLogger.trilha, isEmpty);

    // O app continua igual.
    expect(await audited('efetivar', () async => 42), 42);
    await AuditLogger.gravarAgora();
    expect(noDisco(), isEmpty);
    expect(servidor.versao, versaoDoTermo, reason: 'ainda sem rede');

    servidor.semRede = false;
    await AuditLogger.enviar(jaTemRede: true);
    expect(servidor.versao, isNull);
    expect(servidor.recebidos, antes);

    await AuditLogger.morrer();
    await abrirApp();
    expect(AuditLogger.consentimento!.estado, Participacao.recusada);
  });

  test('gravar enquanto um lote é fechado e enviado não perde evento',
      () async {
    final fila = FilaEmDisco(Directory('${raiz.path}/fila'));
    final chegaram = <Object?>[];
    Future<void> enviarTudo() async {
      await fila.fechar();
      for (final arquivo in await fila.prontos()) {
        final lote = await fila.ler(arquivo);
        chegaram.addAll([...?lote?.eventos.map((e) => e['id'])]);
        await fila.apagar(arquivo);
      }
    }

    var gravando = true;
    final gravacao = () async {
      for (var i = 0; i < 200; i++) {
        await fila.gravar({'sessao': 's'}, [jsonEncode({'id': i})]);
      }
      gravando = false;
    }();
    while (gravando) {
      await enviarTudo();
    }
    await gravacao;
    await enviarTudo();
    expect(chegaram, [for (var i = 0; i < 200; i++) i]);
  });

  test('enviar com outro envio no ar manda também o que chegou depois',
      () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    await AuditLogger.enviar(jaTemRede: true);
    final lenta = servidor.lenta = Completer<void>();
    await audited('efetivar', () async {});
    final primeiro = AuditLogger.enviar(jaTemRede: true);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await audited('pagar_fatura', () async {});
    final segundo = AuditLogger.enviar(jaTemRede: true);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    lenta.complete();
    await Future.wait([primeiro, segundo]);
    expect(servidor.tipo('acao').map((a) => a['acao']),
        containsAll(['efetivar', 'pagar_fatura']));
  });

  test('revogado em outro aparelho, este também para', () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    await AuditLogger.enviar(jaTemRede: true);
    servidor.versao = null;
    await audited('efetivar', () async {});
    await AuditLogger.enviar(jaTemRede: true);
    expect(AuditLogger.consentimento!.estado, Participacao.recusada);
    expect(await AuditLogger.bytesNaFila(), 0);

    // Mudou de ideia: volta a enviar.
    await AuditLogger.aceitarTermo();
    await audited('pagar_fatura', () async {});
    await AuditLogger.enviar(jaTemRede: true);
    expect(servidor.tipo('acao').map((a) => a['acao']), contains('pagar_fatura'));
  });

  test('cada conta tem a sua resposta e a sua fila', () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    await AuditLogger.trocarConta('conta-2');
    expect(AuditLogger.consentimento!.estado, Participacao.semResposta);
    await AuditLogger.trocarConta('conta-1');
    expect(AuditLogger.consentimento!.estado, Participacao.aceita);
    expect(noDisco(), isNot(contains('conta-1')));
  });

  test('a ação leva resultado, desfazer, volta atrás e correlação', () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    await audited('efetivar', () async {}, desfazer: true);
    await audited('alterar_aviso', otimista: true, () async {
      AuditLogger.marcarRollback();
      AuditLogger.marcarFalha(const SocketException('x'));
    });
    await expectLater(
        audited('pagar_fatura', () async => throw TimeoutException('x')),
        throwsA(isA<TimeoutException>()));
    // Dentro de outra, não abre uma segunda.
    await audited('salvar_despesa',
        () => audited('salvar_lancamento', () async {}));
    await AuditLogger.enviar(jaTemRede: true);

    final acoes = {for (final a in servidor.tipo('acao')) a['acao']: a};
    expect(acoes.keys, isNot(contains('salvar_lancamento')));
    expect(acoes['salvar_despesa']!['ok'], true);
    expect((acoes['efetivar']!['p']! as Map)['desfazer'], true);
    expect(acoes['alterar_aviso']!['ok'], false);
    expect(acoes['alterar_aviso']!['erro'], 'sem_rede');
    expect((acoes['alterar_aviso']!['p']! as Map)['rollback'], true);
    expect(acoes['pagar_fatura']!['erro'], 'timeout');
    expect(acoes.values.map((a) => a['cor']).toSet(), hasLength(acoes.length));
  });

  test('o que é do cliente não chega ao disco nem ao servidor', () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    const segredos = [
      'Mercado do Zé', '1234.56', 'maria@exemplo.com', 'eyJhbGciOi', //
      'NUBANK', 'COMPRA APROVADA', '11987654321', 'SenhaForte1',
    ];
    final tudo = segredos.join(' ');
    AuditLogger.registrar('importacao',
        tela: tudo, erro: tudo, dados: {for (final s in segredos) s: s, 'motivo': tudo});
    AuditLogger.erro(FormatException('$tudo "$tudo" ($tudo)'),
        StackTrace.fromString('$tudo\n#0 main (package:spendify/main.dart:1:1)'));
    await expectLater(
        audited('salvar_despesa', () async => throw Exception(tudo),
            dados: {'descricao': tudo, 'valor': 1234.56}),
        throwsException);
    await AuditLogger.enviar(jaTemRede: true);

    final saiu = jsonEncode([...servidor.eventos.values, ...servidor.contextos]);
    expect(servidor.tipo('erro'), hasLength(2));
    for (final s in segredos) {
      expect(saiu, isNot(contains(s)));
      expect(noDisco(), isNot(contains(s)));
    }
  });

  test('o relato espera a rede e não depende do termo', () async {
    await abrirApp();
    await AuditLogger.recusarTermo();
    servidor.semRede = true;
    await AuditLogger.relatos!.guardar({'id': novoId(), 'descricao': 'x'});
    expect(await AuditLogger.relatos!.enviarPendentes(jaTemRede: true), 1);
    servidor.semRede = false;
    await AuditLogger.enviar(jaTemRede: true);
    expect(relatos, hasLength(1));
    expect(await AuditLogger.relatos!.enviarPendentes(jaTemRede: true), 0);
    expect(relatos, hasLength(1));
  });

  test('a espera entre tentativas cresce e tem teto', () {
    final s = [for (var i = 1; i <= 12; i++) Remetente.espera(i).inSeconds];
    expect(s.take(4), [5, 10, 20, 40]);
    expect(s.last, 15 * 60);
  });

  test('a fila cheia perde o mais antigo, nunca um erro', () async {
    final fila = FilaEmDisco(Directory('${raiz.path}/cheia'),
        eventosPorLote: 10, limiteDeBytes: 20000);
    const contexto = {'sessao': 's'};
    fila.gravarJa(contexto, jsonEncode({'id': 'erro'}));
    for (var i = 0; i < 100; i++) {
      await fila.gravar(contexto,
          [for (var j = 0; j < 10; j++) jsonEncode({'id': '$i-$j', 'x': 'x' * 50})]);
    }
    await fila.fechar();
    final ids = <Object?>[
      for (final f in await fila.prontos())
        ...(await fila.ler(f))!.eventos.map((e) => e['id']),
    ];
    expect(ids.first, 'erro');
    expect(ids, contains('99-9'));
    expect(ids, isNot(contains('0-0')));
    expect(await fila.bytes(), lessThan(23000));
  });

  test('uma linha cortada pela queda não perde as outras', () async {
    final pasta = Directory('${raiz.path}/cortada')..createSync();
    final f = File('${pasta.path}/n-1-0000.jsonl')
      ..writeAsStringSync('{"sessao":"s"}\n{"id":"a"}\n{"id":"b');
    final lote = await FilaEmDisco(pasta).ler(f);
    expect(lote!.eventos.map((e) => e['id']), ['a']);
  });

  test('a resposta que não muda a tela não atrasa o tempo do conteúdo',
      () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    observadorDeTelas.ligar();
    Route<void> tela(String nome) => MaterialPageRoute(
        settings: RouteSettings(name: nome), builder: (_) => const SizedBox());
    void quadro() => WidgetsBinding.instance
      ..handleBeginFrame(null)
      ..handleDrawFrame();

    observadorDeTelas.didPush(tela('/NewEntryScreen'), null);
    quadro();
    final rede = RegistroDeRede(
        MockClient((r) async => http.Response('[]', 200, request: r)));
    await rede.get(Uri.parse('http://x/rest/v1/accounts'));
    // O próximo quadro só vem quando o cliente digita.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    quadro();
    observadorDeTelas.didPush(tela('/login'), null);

    await AuditLogger.enviar(jaTemRede: true);
    final evento =
        servidor.tipo('tela').firstWhere((e) => e['tela'] == 'NewEntryScreen');
    final dados = evento['p']! as Map;
    expect(dados['requisicoes'], 1);
    // Os 700 ms de espera ficam de fora, por mais lenta que a máquina esteja.
    final semEspera = lessThanOrEqualTo((evento['ms']! as num) - 650);
    expect(dados['conteudo_ms'], semEspera);
    expect(dados['completo_ms'], semEspera);
  });

  test('auditar uma ação custa bem menos que 5 ms', () async {
    await abrirApp();
    await AuditLogger.aceitarTermo();
    Future<int> medir(Future<void> Function() acao) async {
      final tempos = <int>[];
      for (var i = 0; i < 300; i++) {
        final r = Stopwatch()..start();
        await acao();
        tempos.add(r.elapsedMicroseconds);
      }
      tempos.sort();
      return tempos[tempos.length * 95 ~/ 100];
    }

    Future<void> corpo() async {}
    await medir(() => audited('efetivar', corpo)); // aquece
    final sem = await medir(corpo);
    // A melhor de três: outro programa ocupando a máquina atrasa uma rodada, e
    // uma auditoria lenta atrasa todas.
    final rodadas = [
      for (var i = 0; i < 3; i++) await medir(() => audited('efetivar', corpo)),
    ]..sort();
    final com = rodadas.first;
    debugPrint('p95 por ação, neste computador: sem $sem µs, com $com µs');
    expect(com - sem, lessThan(5000));
  });
}

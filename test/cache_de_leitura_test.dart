// A tela abre com o que já se sabia, e nunca mente por causa disso.
//
// Corre sobre o cliente de verdade do Supabase, com um banco em memória no lugar
// do servidor e uma pasta de verdade no lugar do disco do aparelho.

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/data/repositories/livro_do_mes.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:spendify/services/mudancas.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/supabase_de_mentira.dart';

final _novembro = DateTime(2026, 11);
final _dezembro = DateTime(2026, 12);

LinhaDoBanco _lancamento(String id, String dia, {num valor = 10}) => {
      'id': id,
      'user_id': usuarioDeTeste,
      'date': dia,
      'type': 'expense',
      'amount': valor,
      'account_id': 'c1',
      'confirmation_status': 'confirmed',
      'created_at': '${dia}T10:00:00Z',
    };

void main() {
  late BancoDeMentira banco;
  late http.Client servidor;
  late Directory pasta;

  /// Segura a próxima resposta do banco até o teste soltar.
  Completer<void>? porta;

  setUpAll(() => iniciarSupabase(
        (r) async {
          final segura = porta;
          porta = null;
          final resposta = await banco.responder(r);
          await segura?.future;
          return resposta;
        },
        porCima: (c) {
          servidor = c;
          return CacheDaVez();
        },
      ));

  Future<void> abrirOApp(
      {Duration descanso = const Duration(minutes: 1)}) async {
    await CacheDeLeitura.atual?.discoEmDia;
    CacheDeLeitura(servidor, pasta: () async => pasta, descanso: descanso);
  }

  setUp(() async {
    Mudancas.instancia.limpar();
    pasta = await Directory.systemTemp.createTemp('cache_teste');
    banco = BancoDeMentira()
      ..tabelas['transactions'] = [
        _lancamento('nov', '2026-11-10'),
        _lancamento('dez', '2026-12-10'),
      ];
    await abrirOApp();
  });

  final telas = <LeituraDeTela>[];
  tearDown(() async {
    for (final t in telas) {
      t.encerrar();
    }
    telas.clear();
    await CacheDeLeitura.atual!.limpar();
    await pasta.delete(recursive: true);
  });

  /// Uma tela que mostra os ids do mês, e quantas vezes ela se montou.
  ({LeituraDeTela leitura, List<List<String>> mostrou}) tela(DateTime mes,
      {bool porCima = false}) {
    final mostrou = <List<String>>[];
    final leitura = LeituraDeTela(() async {
      final linhas = porCima
          ? (await datado(() => LivroDoMes.linhasDe(mes))).$1
          : await LivroDoMes.linhasDe(mes);
      mostrou.add([for (final l in linhas) '${l['id']}']);
    });
    telas.add(leitura);
    return (leitura: leitura, mostrou: mostrou);
  }

  Future<void> assentar([int ms = 250]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  /// Espera até acontecer, e não um tempo certo: com a máquina ocupada, o disco
  /// demora mais do que qualquer palpite. Quem reprova é o `expect` seguinte.
  Future<void> ate(bool Function() aconteceu) async {
    final relogio = Stopwatch()..start();
    while (!aconteceu() && relogio.elapsed < const Duration(seconds: 10)) {
      await assentar(10);
    }
  }

  Future<void> gravar(LinhaDoBanco l) =>
      supabaseC.from('transactions').insert(l);

  test('voltar à tela não vai à rede; passado o descanso, confere por trás',
      () async {
    await tela(_dezembro).leitura.rodar();
    await tela(_dezembro).leitura.rodar();
    expect(banco.pedidos, hasLength(1));

    await abrirOApp(descanso: Duration.zero);
    final t = tela(_dezembro);
    await t.leitura.rodar();
    expect(t.mostrou, [
      ['dez']
    ]);
    await ate(() => banco.pedidos.length == 2);
    expect(banco.pedidos, hasLength(2));
    await assentar();
    expect(t.mostrou, hasLength(1), reason: 'igual ao que já se via');
  });

  test('o que mudou fora do app aparece sozinho', () async {
    await tela(_dezembro).leitura.rodar();
    banco.tabelas['transactions']!.add(_lancamento('outra', '2026-12-20'));

    await abrirOApp();
    final t = tela(_dezembro);
    await t.leitura.rodar();
    expect(
        t.mostrou,
        [
          ['dez']
        ],
        reason: 'abre com o que estava no disco');
    await ate(() => t.mostrou.last.length == 2);
    expect(t.mostrou.last, ['outra', 'dez']);
  });

  test('gravar vence a leitura, e a tela aberta se refaz', () async {
    final t = tela(_dezembro);
    await t.leitura.rodar();
    await gravar(_lancamento('nova', '2026-12-15'));
    await ate(() => t.mostrou.length == 2);
    expect(t.mostrou, [
      ['dez'],
      ['nova', 'dez'],
    ]);

    final outra = tela(_dezembro);
    await outra.leitura.rodar();
    expect(outra.mostrou.single, ['nova', 'dez']);
  });

  test('o disco também vence: reabrir o app depois de gravar não volta atrás',
      () async {
    await tela(_dezembro).leitura.rodar();
    telas.single.encerrar();
    await gravar(_lancamento('nova', '2026-12-15'));

    await abrirOApp();
    final t = tela(_dezembro);
    await t.leitura.rodar();
    expect(t.mostrou, [
      ['nova', 'dez']
    ]);
  });

  test('gravar numa tabela não vence o que saiu de outra', () async {
    banco.tabelas['goals'] = [];
    await tela(_dezembro).leitura.rodar();
    await supabaseC.from('goals').insert({'name': 'viagem'});
    await tela(_dezembro).leitura.rodar();
    expect(banco.resumo.where((p) => p == 'GET transactions'), hasLength(1));
  });

  test('mandar o diagnóstico do piloto não vence nada', () async {
    await tela(_dezembro).leitura.rodar();
    for (final funcao in ['registrar_eventos', 'export_my_data']) {
      try {
        await supabaseC.rpc(funcao);
      } catch (_) {
        // O banco de mentira pode não conhecer a função.
      }
    }
    await tela(_dezembro).leitura.rodar();
    expect(banco.resumo.where((p) => p == 'GET transactions'), hasLength(1));
  });

  test('a view vence quando a tabela de onde ela sai é gravada', () async {
    banco.tabelas['user_balances'] = [
      {'user_id': usuarioDeTeste, 'balance': 100},
    ];
    final saldos = <Object?>[];
    final leitura = LeituraDeTela(() async {
      final l = await supabaseC.from('user_balances').select('balance');
      saldos.add(l.single['balance']);
    });
    telas.add(leitura);
    await leitura.rodar();
    banco.tabelas['user_balances']!.single['balance'] = 90;
    await gravar(_lancamento('nova', '2026-12-15'));
    await ate(() => saldos.length == 2);
    expect(saldos, [100, 90]);
  });

  test('um mês não responde por outro', () async {
    final nov = tela(_novembro), dez = tela(_dezembro);
    await nov.leitura.rodar();
    await dez.leitura.rodar();
    expect(nov.mostrou.single, ['nov']);
    expect(dez.mostrou.single, ['dez']);

    await abrirOApp();
    final deNovo = tela(_novembro);
    await deNovo.leitura.rodar();
    expect(deNovo.mostrou.single, ['nov']);
  });

  test('sem internet, a tela abre com o que se sabia e se acerta na volta',
      () async {
    await tela(_dezembro).leitura.rodar();
    telas.single.encerrar();
    await abrirOApp();
    banco.rede = Rede.semRede;

    final t = tela(_dezembro), nunca = tela(_novembro);
    await t.leitura.rodar();
    expect(t.mostrou.single, ['dez']);
    await expectLater(nunca.leitura.rodar(), throwsA(anything));
    expect(nunca.mostrou, isEmpty);
    await assentar();

    banco.rede = Rede.boa;
    banco.tabelas['transactions']!.add(_lancamento('outra', '2026-12-20'));
    CacheDeLeitura.atual!.aRedeVoltou();
    await ate(() => nunca.mostrou.isNotEmpty && t.mostrou.last.length == 2);
    expect(nunca.mostrou.single, ['nov']);
    expect(t.mostrou.last, ['outra', 'dez']);
  });

  test('a leitura que cruza com uma gravação é refeita no fim dela', () async {
    final segura = porta = Completer<void>();
    final t = tela(_dezembro);
    final rodando = t.leitura.rodar(); // o banco já respondeu, sem a nova
    await ate(() => porta == null); // o pedido chegou ao banco
    await gravar(_lancamento('nova', '2026-12-15'));
    segura.complete();
    await rodando;
    expect(t.mostrou, [
      ['dez']
    ]);
    await ate(() => t.mostrou.last.length == 2);
    expect(t.mostrou.last, ['nova', 'dez']);
  });

  test('abrir uma tela não espera o que ainda vai para o disco', () async {
    CacheDeLeitura(servidor, pasta: () async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return pasta;
    });
    // Na abertura do app chegam muitas respostas de uma vez.
    await Future.wait([
      for (var m = 1; m <= 11; m++) tela(DateTime(2026, m)).leitura.rodar(),
    ]);

    final relogio = Stopwatch()..start();
    final t = tela(_dezembro);
    await t.leitura.rodar();
    expect(t.mostrou.single, ['dez']);
    expect(relogio.elapsedMilliseconds, lessThan(1500),
        reason: 'as 11 gravações levam mais de 2 s');

    // E nada do que esperava se perde.
    await abrirOApp();
    banco.rede = Rede.semRede;
    final julho = tela(DateTime(2026, 7));
    await julho.leitura.rodar();
    expect(julho.mostrou, hasLength(1));
  });

  test('puxar para atualizar espera o banco', () async {
    final t = tela(_dezembro);
    await t.leitura.rodar();
    banco.tabelas['transactions']!.add(_lancamento('outra', '2026-12-20'));
    await t.leitura.rodar(daRede: true);
    expect(t.mostrou.last, ['outra', 'dez']);
  });

  test(
      'duas telas com a mesma consulta fazem um pedido só, e se refazem juntas',
      () async {
    final a = tela(_dezembro), b = tela(_dezembro);
    await Future.wait([a.leitura.rodar(), b.leitura.rodar()]);
    expect(banco.pedidos, hasLength(1));

    banco.tabelas['transactions']!.add(_lancamento('outra', '2026-12-20'));
    await a.leitura.rodar(daRede: true);
    await ate(() => b.mostrou.last.length == 2);
    expect(b.mostrou.last, ['outra', 'dez']);
  });

  test('o que a tela já mostra não é relido com pressa', () async {
    final t = tela(_dezembro, porCima: true);
    await t.leitura.rodar();
    final nova = _lancamento('nova', '2026-12-15');
    FilaDeOperacoes.instancia.enfileirar(Operacao(
      'salvar',
      linhas: [LinhaMudada(depois: nova)],
      gravar: () async {
        await gravar(nova);
        return null;
      },
    ));
    await FilaDeOperacoes.instancia.esvaziar();
    await assentar(400);
    expect(banco.resumo.where((p) => p == 'GET transactions'), hasLength(1));

    // Quem abre depois recebe o guardado e sabe de quando ele é.
    late int em;
    final outra = LeituraDeTela(() async {
      em = (await datado(() => LivroDoMes.linhasDe(_dezembro))).$2;
    });
    telas.add(outra);
    await outra.rodar();
    expect(Mudancas.instancia.depoisDe(em).single.linhas.single.depois, nova);

    // Quem não sabe somar as mudanças vai ao banco.
    final semSomar = tela(_dezembro);
    await semSomar.leitura.rodar();
    expect(semSomar.mostrou.single, ['nova', 'dez']);
  });

  test('leitura fora de uma tela vai sempre ao banco', () async {
    await tela(_dezembro).leitura.rodar();
    await LivroDoMes.linhasDe(_dezembro);
    await LivroDoMes.linhasDe(_dezembro);
    expect(banco.pedidos, hasLength(3));
  });

  test('sair da conta apaga tudo, e o que estava no ar não volta', () async {
    await tela(_dezembro).leitura.rodar();
    final segura = porta = Completer<void>();
    final rodando = tela(_novembro).leitura.rodar();
    await ate(() => porta == null); // o pedido chegou ao banco
    await CacheDeLeitura.atual!.limpar();
    segura.complete();
    await rodando;
    await CacheDeLeitura.atual!.discoEmDia;
    expect(pasta.listSync(recursive: true).whereType<File>(), isEmpty);

    banco.rede = Rede.semRede;
    for (final mes in [_novembro, _dezembro]) {
      await expectLater(tela(mes).leitura.rodar(), throwsA(anything));
    }
  });

  test('quem ainda procurava no disco ao sair da conta também não grava',
      () async {
    // O disco só responde quando o teste deixar.
    final disco = Completer<void>();
    final cache = CacheDeLeitura(servidor, pasta: () async {
      await disco.future;
      return pasta;
    });
    final rodando = tela(_dezembro).leitura.rodar();
    await assentar(10);
    expect(banco.pedidos, isEmpty, reason: 'ainda está no disco');

    final limpou = cache.limpar();
    disco.complete();
    await limpou;
    await rodando;
    await cache.discoEmDia;
    expect(pasta.listSync(recursive: true).whereType<File>(), isEmpty);

    banco.rede = Rede.semRede;
    await expectLater(tela(_dezembro).leitura.rodar(), throwsA(anything),
        reason: 'nem em memória');
  });

  test('o que estava no disco não volta à memória depois de sair', () async {
    await tela(_dezembro).leitura.rodar();
    await CacheDeLeitura.atual!.discoEmDia;
    final disco = Completer<void>();
    final cache = CacheDeLeitura(servidor, pasta: () async {
      await disco.future;
      return pasta;
    });
    final rodando = tela(_dezembro).leitura.rodar();
    await assentar(10);
    final limpou = cache.limpar();
    disco.complete();
    await limpou;
    await rodando;

    banco.rede = Rede.semRede;
    await expectLater(tela(_dezembro).leitura.rodar(), throwsA(anything));
  });
}

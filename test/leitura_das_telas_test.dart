// As telas de verdade sobre o cache: o mês certo, com os números certos, e nada
// de uma resposta atrasada por cima da mais nova.
//
// Os controladores são os do app. Do outro lado há um banco em memória que conta
// os saldos como as views contam.

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/finance/closure_controller.dart';
import 'package:spendify/controller/finance/commitments_controller.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/permanentes.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/data/repositories/monthly_ledger_repository.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/leitura_adiantada.dart';
import 'package:spendify/services/mudancas.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/supabase_de_mentira.dart';

final _agora = DateTime.now();
DateTime _mes(int passo) => DateTime(_agora.year, _agora.month + passo);

var _ids = 0;

LinhaDoBanco _linha(
  DateTime dia,
  String tipo,
  num valor, {
  String? conta = 'c1',
  String? flow,
  bool efetivada = true,
  String? id,
}) =>
    {
      'id': id ?? 't${++_ids}',
      'user_id': usuarioDeTeste,
      'date': diaNoBanco(dia),
      'type': tipo,
      'amount': valor,
      'flow': flow,
      'category': 'Outros',
      'description': 'Lançamento $_ids',
      'account_id': conta,
      'confirmation_status': efetivada ? 'confirmed' : 'pending',
      'created_at': '${diaNoBanco(dia)}T10:00:00Z',
    };

LinhaDoBanco _conta(String id, num inicial, {int ordem = 0}) => {
      'id': id,
      'user_id': usuarioDeTeste,
      'name': 'Conta $id',
      'kind': 'checking',
      'initial_balance': inicial,
      'archived': false,
      'sort_order': ordem,
    };

void main() {
  late BancoDeMentira banco;
  late http.Client servidor;
  late Directory pasta;

  /// As respostas que o teste segura, pelo que a consulta tem no endereço.
  final portas = <String, Completer<void>>{};

  setUpAll(() => iniciarSupabase(
        (r) async {
          final resposta = await banco.responder(r);
          for (final MapEntry(key: trecho, value: porta) in portas.entries) {
            if ('${r.url}'.contains(trecho)) await porta.future;
          }
          return resposta;
        },
        porCima: (c) {
          servidor = c;
          return CacheDaVez();
        },
      ));

  Future<void> abrirOApp({Duration descanso = Duration.zero}) async {
    await CacheDeLeitura.atual?.discoEmDia;
    CacheDeLeitura(servidor, pasta: () async => pasta, descanso: descanso);
  }

  setUp(() async {
    Mudancas.instancia.limpar();
    pasta = await Directory.systemTemp.createTemp('telas_teste');
    banco = BancoDeMentira()..comSaldos();
    await abrirOApp();
  });

  tearDown(() async {
    for (final c in permanentes) {
      c.limpar();
    }
    await Get.deleteAll(force: true);
    portas.clear();
    await CacheDeLeitura.atual!.limpar();
    await pasta.delete(recursive: true);
  });

  Future<void> assentar([int ms = 350]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  /// O que a consulta de um mês leva no endereço.
  String doMes(DateTime mes) => 'date=gte.${diaNoBanco(mes)}&date=lt.';

  group('os saldos de cada mês', () {
    /// A conta feita do jeito longo: a abertura mais tudo que foi efetivado
    /// antes do dia.
    double ate(DateTime dia, {String? conta}) {
      final contas = banco.tabelas['accounts']!
          .where((c) => conta == null || c['id'] == conta);
      return contas.fold<double>(
          0,
          (soma, c) =>
              soma +
              (c['initial_balance'] as num) +
              banco.tabelas['transactions']!
                  .where((l) =>
                      l['account_id'] == c['id'] &&
                      '${l['date']}'.compareTo(diaNoBanco(dia)) < 0)
                  .fold<double>(0, (s, l) => s + efeitoEmConta(l)));
    }

    test('são os da soma do histórico inteiro, com mais de mil lançamentos',
        () async {
      final sorte = Random(7);
      banco.tabelas['accounts'] = [
        _conta('c1', 1000),
        _conta('c2', -250.55, ordem: 1),
        _conta('c3', 0, ordem: 2),
      ];
      banco.tabelas['transactions'] = [
        for (var i = 0; i < 1300; i++)
          _linha(
            DateTime(_agora.year, _agora.month - 8, 1 + sorte.nextInt(330)),
            const ['income', 'expense', 'transfer'][sorte.nextInt(3)],
            sorte.nextInt(90000) / 100,
            conta: const ['c1', 'c2', 'c3', null][sorte.nextInt(4)],
            flow: sorte.nextBool() ? 'in' : 'out',
            efetivada: sorte.nextInt(5) > 0,
          ),
      ];

      final cabecalho = MonthlyLedgerRepository();
      final contas = Get.put(AccountsMonthController());
      await contas.carregar();
      for (var passo = -8; passo <= 3; passo++) {
        final mes = _mes(passo);
        final lido = await cabecalho.carregar(mes);
        expect(lido.saldoInicial, closeTo(ate(mes), 0.005), reason: '$mes');

        contas.mes.irPara(mes);
        await contas.carregar();
        for (final c in contas.contas) {
          final resumo = contas.resumoDe(c);
          expect(resumo.saldoInicial, closeTo(ate(mes, conta: c.id), 0.005),
              reason: '${c.id} em $mes');
          expect(resumo.saldoFinal,
              closeTo(ate(_mes(passo + 1), conta: c.id), 0.005),
              reason: '${c.id} no fim de $mes');
        }
      }
    });
  });

  group('trocar de mês', () {
    setUp(() {
      banco.tabelas['accounts'] = [_conta('c1', 0)];
      banco.tabelas['transactions'] = [
        for (var passo = -5; passo <= 1; passo++)
          _linha(_mes(passo).add(const Duration(days: 4)), 'expense', 10,
              id: 'mes$passo'),
      ];
    });

    void andar(SelectedMonthController c, int passo) {
      final de = c.mesSelecionado.value;
      c.irPara(DateTime(de.year, de.month + passo));
    }

    List<String> naTela(SelectedMonthController c) =>
        [for (final t in c.transacoes) t.id];

    test('várias vezes seguidas: a resposta atrasada não cobre o mês atual',
        () async {
      final c = Get.put(SelectedMonthController());
      await c.carregar();
      portas[doMes(_mes(-1))] = Completer();
      portas[doMes(_mes(-3))] = Completer();

      andar(c, -1); // fica presa
      andar(c, -1);
      andar(c, -1); // esta também
      andar(c, 1);
      await assentar();
      expect(c.mesSelecionado.value, _mes(-2));
      expect(naTela(c), ['mes-2']);

      for (final p in portas.values) {
        p.complete();
      }
      await assentar();
      expect(naTela(c), ['mes-2'], reason: 'as atrasadas chegaram agora');
      expect(c.carregando.value, isFalse);
    });

    test('os vizinhos já lidos aparecem no mesmo quadro do toque', () async {
      final c = Get.put(SelectedMonthController());
      final contas = Get.put(AccountsMonthController());
      await c.carregar();
      await contas.carregar();
      final fonte = MonthlyLedgerRepository();
      await LeituraAdiantada.vizinhosDe(
        c.mesSelecionado.value,
        ler: fonte.carregar,
        cabe: (_) => true,
        aindaVale: () => true,
      );
      final antes = banco.pedidos.length;

      andar(c, -1);
      expect(contas.geracao.value, greaterThan(0));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(naTela(c), ['mes-1']);
      expect(c.esperando, isFalse);
      expect(contas.historico.map((t) => t.id), contains('mes-1'));
      // O mês, o que veio depois dele, as contas e os dois saldos: só a
      // conferência por trás, que não segura nada.
      expect(banco.pedidos.length, lessThanOrEqualTo(antes + 5));
    });

    test('adiantar não vai à rede pelo que já está guardado', () async {
      final fonte = MonthlyLedgerRepository();
      Future<void> adiantar() => LeituraAdiantada.vizinhosDe(
            _mes(0),
            ler: fonte.carregar,
            cabe: (_) => true,
            aindaVale: () => true,
          );
      await adiantar();
      final antes = banco.pedidos.length;
      await abrirOApp();
      await adiantar();
      await assentar();
      expect(banco.pedidos, hasLength(antes));
    });

    test('adiantar para se a pessoa já foi para outro mês', () async {
      await LeituraAdiantada.vizinhosDe(
        _mes(0),
        ler: MonthlyLedgerRepository().carregar,
        cabe: (_) => true,
        aindaVale: () => false,
      );
      expect(banco.pedidos, isEmpty);
    });

    test('sem internet o mês espera, e chega sozinho quando ela volta',
        () async {
      final c = Get.put(SelectedMonthController());
      await c.carregar();
      banco.rede = Rede.semRede;
      andar(c, -1);
      await assentar();
      expect(c.esperando, isTrue, reason: 'nem zero, nem o mês de antes');

      banco.rede = Rede.boa;
      CacheDeLeitura.atual!.aRedeVoltou();
      await assentar();
      expect(c.esperando, isFalse);
      expect(naTela(c), ['mes-1']);
    });

    test('quem sai da conta não deixa nada para quem entra', () async {
      final c = Get.put(SelectedMonthController(), permanent: true);
      final contas = Get.put(AccountsMonthController(), permanent: true);
      await c.carregar();
      await contas.carregar();
      expect(naTela(c), isNotEmpty);
      expect(contas.contas, isNotEmpty);

      for (final p in permanentes) {
        p.limpar();
      }
      await CacheDeLeitura.atual!.limpar();
      expect(naTela(c), isEmpty);
      expect(contas.contas, isEmpty);
      expect(c.saldoFinal.value, 0);

      banco.tabelas['transactions'] = [_linha(_agora, 'income', 5, id: 'dele')];
      for (final p in permanentes) {
        p.conferir();
      }
      await assentar();
      expect(naTela(c), ['dele']);
    });
  });

  group('a lista que muda no toque', () {
    LinhaDoBanco limite(String id, String categoria) => {
          'id': id,
          'user_id': usuarioDeTeste,
          'category': categoria,
          'limit_amount': 100,
          'period': 'monthly',
          'created_at': '2026-12-01T00:00:00Z',
        };

    late GoalsController metas;
    List<String> naTela() => [for (final g in metas.goals) g.category];

    setUp(() async {
      banco.tabelas['spending_goals'] = [limite('a', 'Mercado')];
      metas = Get.put(GoalsController());
      await metas.carregar();
    });

    Future<void> criar(String categoria) =>
        metas.addGoal(category: categoria, limitAmount: 50, period: 'monthly');

    test('mostra antes de o banco responder, e não relê por cima', () async {
      portas['spending_goals'] = Completer();
      final gravando = criar('Lazer');
      expect(naTela(), ['Lazer', 'Mercado']);
      await metas
          .carregar()
          .timeout(const Duration(milliseconds: 50), onTimeout: () {});
      expect(naTela(), ['Lazer', 'Mercado']);
      portas.remove('spending_goals')!.complete();
      await gravando;
      await assentar();
      expect(naTela(), unorderedEquals(['Lazer', 'Mercado']));
      expect(banco.tabelas['spending_goals'], hasLength(2));
    });

    test('uma falha desfaz só o toque que falhou', () async {
      banco.rede = Rede.semRede;
      final falha = criar('Lazer');
      final exclui = metas.deleteGoal('a');
      expect(naTela(), ['Lazer']);
      await falha;
      banco.rede = Rede.boa;
      await exclui;
      expect(naTela(), isEmpty, reason: 'a exclusão ficou, a criação não');
      expect(banco.tabelas['spending_goals'], isEmpty);
    });
  });

  group('a resposta se perdeu depois de gravar', () {
    test('guardar na meta de novo não guarda duas vezes', () async {
      banco.tabelas['accounts'] = [_conta('c1', 500)];
      banco.tabelas['savings_goals'] = [
        {
          'id': 'm1',
          'user_id': usuarioDeTeste,
          'name': 'Viagem',
          'target_amount': 1000,
          'saved_amount': 100,
          'emoji': '🎯',
          'created_at': '2026-12-01T00:00:00Z',
        },
      ];
      final metas = Get.put(SavingsController());
      await metas.carregar();
      await metas.addSavings('m1', 50, fromAccountId: 'c1');
      expect(metas.goals.single.savedAmount, 150);
      expect(banco.tabelas['savings_goals']!.single['saved_amount'], 150);
      expect(banco.tabelas['transactions'], hasLength(1));
    });
  });

  test('encerrar o mês que nunca foi encerrado', () async {
    banco.tabelas['month_closures'] = [];
    final c = Get.put(ClosureController());
    await c.carregar();
    expect(c.status, ClosureStatus.open);
    expect(c.podeEncerrar, isTrue);
    await c.encerrar();
    await assentar();
    expect(banco.tabelas['month_closures']!.single['status'], 'submitted');
    expect(c.status, ClosureStatus.submitted);
    expect(c.podeEncerrar, isFalse);
  });

  test('pagar a parcela muda a dívida na hora', () async {
    banco.tabelas['accounts'] = [_conta('c1', 500)];
    banco.tabelas['debts'] = [
      {
        'id': 'd1',
        'user_id': usuarioDeTeste,
        'name': 'Carro',
        'total_amount': 1000,
        'remaining_amount': 300,
        'installments': 10,
        'installments_paid': 7,
        'installment_amount': 100,
        'status': 'active',
        'created_at': '2026-12-01T00:00:00Z',
      },
    ];
    final c = Get.put(CommitmentsController());
    await c.carregar();
    final pagando =
        c.pagarParcela(divida: c.dividas.single, contaId: 'c1', valor: 100);
    expect(c.dividas.single.installmentsPaid, 8);
    expect(c.dividas.single.remainingAmount, 200);
    await pagando;
    expect(banco.tabelas['debts']!.single['installments_paid'], 8);
    expect(banco.tabelas['transactions'], hasLength(1));
  });
}

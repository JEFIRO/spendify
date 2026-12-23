// O que a tela mostra enquanto não sabe, e o que acontece quando a gravação que
// ela já mostrou não chega: nada de zero no lugar de "ainda não sei", nada em
// dobro por causa de um segundo toque ou de uma resposta perdida.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/commitments_controller.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/controller/splash/splash_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/finance/debts_screen.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/home/components/accounts_card.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/monthly/monthly_summary_header.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late BancoDeMentira banco;

  /// Enquanto existir, a tabela `users` não responde.
  Completer<void>? segura;

  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase((r) async {
      final resposta = await banco.responder(r);
      if (r.url.path.endsWith('/users')) await segura?.future;
      return resposta;
    });
  });

  setUp(() {
    segura = null;
    Mudancas.instancia.limpar();
    esquecerFalhas();
    banco = BancoDeMentira();
  });

  tearDown(() async => Get.deleteAll(force: true));

  Future<void> abrir(WidgetTester tester, Widget tela,
      {List<GetPage<dynamic>>? rotas}) async {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: tela,
      getPages: rotas,
    ));
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> tentarDeNovo(WidgetTester tester) async {
    banco.rede = Rede.boa;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
  }

  group('enquanto não sabe', () {
    testWidgets('o mês não diz que o saldo é zero', (tester) async {
      banco
        ..rede = Rede.semRede
        ..tabelas['user_balances'] = [
          {'user_id': usuarioDeTeste, 'balance': 321.45},
        ];
      final mes = Get.put(SelectedMonthController());
      await abrir(tester, Scaffold(body: MonthlySummaryBody(ctrl: mes)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('0,00'), findsNothing);

      banco.rede = Rede.boa;
      unawaited(mes.carregar());
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('321,45'), findsWidgets);
      await fechar(tester);
    });

    testWidgets(
        'os cards do Início se refazem um por quadro, de cima para baixo',
        (tester) async {
      final mes = 'dez'.obs;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [
          for (final card in ['Resumo', 'Contas', 'Cartões'])
            ObxNaVez(() => Text('$card ${mes.value}')),
        ]),
      ));
      List<String> naTela() =>
          [for (final t in tester.widgetList<Text>(find.byType(Text))) t.data!];

      mes.value = 'nov';
      await tester.pump(); // o quadro de quem foi tocado
      expect(naTela(), ['Resumo dez', 'Contas dez', 'Cartões dez']);
      await tester.pump();
      expect(naTela(), ['Resumo nov', 'Contas dez', 'Cartões dez']);
      // Outra troca no meio do caminho: quem espera já sai com a mais nova.
      mes.value = 'out';
      await tester.pumpAndSettle();
      expect(naTela(), ['Resumo out', 'Contas out', 'Cartões out']);
    });

    testWidgets(
        'a seta muda o nome do mês no toque, e três toques são uma troca',
        (tester) async {
      final mes = Get.put(SelectedMonthController());
      await abrir(tester, Scaffold(body: MonthlyTopBar(ctrl: mes)));
      await tester.pumpAndSettle();
      final de = mes.mesSelecionado.value;
      final trocas = <DateTime>[];
      ever(mes.mesSelecionado, trocas.add);

      final seta = tester.getCenter(find.byIcon(Icons.chevron_left));
      for (var i = 0; i < 3; i++) {
        await tester.tapAt(seta);
      }
      final alvo = DateTime(de.year, de.month - 3);
      expect(trocas, isEmpty);
      await tester.pump();
      expect(find.textContaining(MonthlyFmt.nomeDoMes(alvo)), findsOneWidget);
      await tester.pump();
      expect(trocas, [alvo]);
      await fechar(tester);
    });

    testWidgets('a tela de dívidas não diz que não há dívida', (tester) async {
      banco.rede = Rede.semRede;
      await abrir(tester, const DebtsScreen());
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(Esqueleto), findsOneWidget);
      expect(find.textContaining('Nenhuma'), findsNothing);
      await fechar(tester);
    });
  });

  group('a resposta se perdeu', () {
    LinhaDoBanco meta() => {
          'id': 'm1',
          'user_id': usuarioDeTeste,
          'name': 'Viagem',
          'target_amount': 1000,
          'saved_amount': 100,
          'emoji': '🎯',
          'created_at': '2026-12-01T00:00:00Z',
        };

    for (final (onde, jaGuardou) in [
      ('transactions', 100),
      ('savings_goals', 150),
    ]) {
      testWidgets('ao gravar em $onde: guardar de novo não guarda duas vezes',
          (tester) async {
        banco.tabelas['savings_goals'] = [meta()];
        await abrir(tester, const Scaffold());
        final metas = Get.put(SavingsController());
        await tester.pumpAndSettle();

        banco
          ..rede = Rede.perdeAResposta
          ..perdeDe = onde;
        unawaited(metas.addSavings('m1', 50, fromAccountId: 'c1'));
        expect(metas.goals.single.savedAmount, 150, reason: 'no toque');
        await tester.pumpAndSettle();
        expect(metas.goals.single.savedAmount, 100, reason: 'voltou');
        expect(
            banco.tabelas['savings_goals']!.single['saved_amount'], jaGuardou);
        expect(find.text('Não foi possível guardar na meta.'), findsOneWidget);

        await tentarDeNovo(tester);
        expect(metas.goals.single.savedAmount, 150);
        expect(banco.tabelas['savings_goals']!.single['saved_amount'], 150);
        expect(banco.tabelas['transactions'], hasLength(1));
        await fechar(tester);
      });
    }

    for (final onde in ['transactions', 'debts']) {
      testWidgets('ao gravar em $onde: pagar de novo não paga duas parcelas',
          (tester) async {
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
        await abrir(tester, const Scaffold());
        final c = Get.put(CommitmentsController());
        await tester.pumpAndSettle();

        banco
          ..rede = Rede.perdeAResposta
          ..perdeDe = onde;
        unawaited(c.pagarParcela(
            divida: c.dividas.single, contaId: 'c1', valor: 100));
        await tester.pumpAndSettle();
        await tentarDeNovo(tester);
        expect(c.dividas.single.installmentsPaid, 8);
        expect(banco.tabelas['debts']!.single['installments_paid'], 8);
        expect(banco.tabelas['debts']!.single['remaining_amount'], 200);
        expect(banco.tabelas['transactions'], hasLength(1));
        await fechar(tester);
      });
    }

    testWidgets('criar um limite de novo não cria outro', (tester) async {
      await abrir(tester, const Scaffold());
      final metas = Get.put(GoalsController());
      await tester.pumpAndSettle();
      banco
        ..rede = Rede.perdeAResposta
        ..perdeDe = 'spending_goals';
      unawaited(metas.addGoal(
          category: 'Lazer', limitAmount: 300, period: 'monthly'));
      await tester.pumpAndSettle();
      expect(metas.goals, isEmpty);
      await tentarDeNovo(tester);
      expect(metas.goals, hasLength(1));
      expect(banco.tabelas['spending_goals'], hasLength(1));
      await fechar(tester);
    });
  });

  testWidgets('dois toques no botão da folha confirmam uma vez',
      (tester) async {
    await abrir(tester, const Scaffold());
    final contexto = tester.element(find.byType(Scaffold));
    var vezes = 0;
    unawaited(abrirFolha(
      contexto,
      titulo: 'Folha',
      cores: const FinCores(true),
      campos: const [],
      rotuloBotao: 'Confirmar',
      onConfirmar: () {
        vezes++;
        Navigator.of(contexto).pop();
      },
    ));
    await tester.pumpAndSettle();
    final botao = tester.getCenter(find.text('Confirmar'));
    await tester.tapAt(botao);
    await tester.tapAt(botao);
    await tester.pumpAndSettle();
    expect(vezes, 1);
    await fechar(tester);
  });

  testWidgets('excluir pela lista antiga e desfazer devolve a linha inteira',
      (tester) async {
    final inteira = {
      'id': 't1',
      'user_id': usuarioDeTeste,
      'date': '2026-11-10',
      'due_date': '2026-11-08',
      'type': 'expense',
      'amount': 42.5,
      'category': 'Mercado',
      'description': 'Feira',
      'notes': 'com recibo',
      'tags': ['casa'],
      'account_id': 'c1',
      'confirmation_status': 'confirmed',
      'created_at': '2026-11-10T10:00:00.000Z',
    };
    banco.tabelas['transactions'] = [
      {...inteira}
    ];
    await abrir(tester, const Scaffold());
    Get.put(HomeController());
    final c = Get.put(TransactionController());
    await tester.pumpAndSettle();

    unawaited(c.deleteTransaction(c.linhaInteira('t1')));
    await tester.pumpAndSettle();
    expect(banco.tabelas['transactions'], isEmpty);

    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    final voltou = banco.tabelas['transactions']!.single;
    for (final MapEntry(:key, :value) in inteira.entries) {
      expect(voltou[key], value, reason: key);
    }
    await fechar(tester);
  });

  // O controlador já sabia o saldo novo e a tela não se redesenhava: por isso
  // estes olham o que está escrito nela.
  for (final (onde, tela) in [
    (
      'o card da Início',
      const Material(
        child:
            SingleChildScrollView(child: CardDeContas(valoresVisiveis: true)),
      ),
    ),
    ('a tela Contas', const ContasScreen()),
  ]) {
    testWidgets('$onde mostra a despesa no toque, antes de gravar',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      banco.tabelas['accounts'] = [
        {
          'id': 'nu',
          'user_id': usuarioDeTeste,
          'name': 'Nubank',
          'kind': 'checking',
          'initial_balance': 543,
          'archived': false,
          'sort_order': 0,
        },
      ];
      banco.comSaldos();
      AccountsRepository.esquecer();
      await abrir(tester, tela);
      await tester.pumpAndSettle();
      expect(find.textContaining('543,00'), findsWidgets);

      final despesa = Mudanca([
        LinhaMudada(depois: {
          'id': 'café',
          'user_id': usuarioDeTeste,
          'date': diaNoBanco(DateTime.now()),
          'type': 'expense',
          'amount': 1.23,
          'category': 'Outros',
          'account_id': 'nu',
          'confirmation_status': 'confirmed',
        }),
      ]);
      Mudancas.instancia.aplicar(despesa);
      await tester.pumpAndSettle();
      expect(find.textContaining('541,77'), findsWidgets);
      expect(find.textContaining('543,00'), findsNothing);

      Mudancas.instancia.descartar(despesa);
      await tester.pumpAndSettle();
      expect(find.textContaining('543,00'), findsWidgets);
      await fechar(tester);
    });
  }

  test('as contas vêm na ordem que o cliente arrastou', () async {
    banco.tabelas['accounts'] = [
      for (final (i, nome) in ['Primeira', 'Segunda', 'Terceira'].indexed)
        {
          'id': 'c$i',
          'user_id': usuarioDeTeste,
          'name': nome,
          'kind': 'checking',
          'initial_balance': 0,
          'archived': false,
          'sort_order': i,
        },
    ];
    expect([for (final c in await AccountsRepository().contas()) c.nome],
        ['Primeira', 'Segunda', 'Terceira']);
  });

  group('a abertura', () {
    Future<void> abrirOApp(WidgetTester tester) async {
      await abrir(tester, const Text('vinheta'), rotas: [
        for (final r in [
          Routes.ONBOARDING,
          Routes.DIAGNOSIS,
          Routes.GETSTARTED,
        ])
          GetPage(name: r, page: () => Text(r)),
      ]);
      Get.put(SplashController());
    }

    testWidgets('pergunta quem é e onde parou ao mesmo tempo', (tester) async {
      segura = Completer();
      banco.tabelas['user_profiles'] = [
        {
          'user_id': usuarioDeTeste,
          'onboarding_complete': true,
          'diagnosis_complete': false,
        },
      ];
      await abrirOApp(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(banco.resumo, containsAll(['GET users', 'GET user_profiles']));
      segura!.complete();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('vinheta'), findsOneWidget, reason: 'a vinheta toca');
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.text(Routes.DIAGNOSIS), findsOneWidget);
      await fechar(tester);
    });

    testWidgets('quem nunca entrou vai para os primeiros passos',
        (tester) async {
      await abrirOApp(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(Routes.ONBOARDING), findsOneWidget);
      await fechar(tester);
    });
  });
}

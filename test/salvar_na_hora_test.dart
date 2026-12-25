// Salvar sem esperar a rede não pode custar um lançamento.
//
// O formulário fecha no toque. Se a gravação falhar, a pessoa precisa ficar
// sabendo, o que ela digitou não pode sumir e tentar de novo não pode duplicar.
// É o formulário de verdade, sobre um banco que guarda o que recebe.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/wallet/dictation.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/wallet/transacoes_screen.dart';
import 'package:spendify/widgets/app_navigation.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late BancoDeMentira banco;
  List<LinhaDoBanco> gravadas() => banco.tabelas['transactions']!;

  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase((r) => banco.responder(r));
  });

  setUp(() {
    Mudancas.instancia.limpar();
    esquecerFalhas();
    banco = BancoDeMentira()
      ..tabelas.addAll({
        'transactions': [],
        'categories': [
          {
            'id': 'cat-1',
            'user_id': usuarioDeTeste,
            'name': 'Mercado',
            'type': TipoDeCategoria.despesa.noBanco,
            'sort_order': 0,
          },
        ],
        'account_balances': [
          {
            'account_id': 'c1',
            'user_id': usuarioDeTeste,
            'name': 'Conta de teste',
            'balance': 500,
          },
        ],
        'cards': [
          {
            'id': 'k1',
            'user_id': usuarioDeTeste,
            'name': 'Cartão de teste',
            'closing_day': 5,
            'due_day': 12,
            'archived': false,
          },
        ],
      });
  });

  tearDown(() async => Get.deleteAll(force: true));

  Future<void> abrirDespesas(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
    Get.put(SelectedMonthController());
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: const TransacoesScreen(aba: DestinoApp.despesas),
    ));
    await tester.pumpAndSettle();
  }

  /// Preenche o formulário, cai na [rede] e toca em Salvar.
  Future<void> salvar(
    WidgetTester tester,
    String descricao, {
    required Rede rede,
    int parcelas = 1,
    Ditado? ditado,
  }) async {
    banco.rede = Rede.boa;
    Get.to(() => NewEntryScreen(tipo: TransactionType.expense, ditado: ditado));
    await tester.pumpAndSettle();
    final f = Get.find<EntryFormController>(tag: TransactionType.expense.name);
    if (ditado == null) {
      f.descricao.text = descricao;
      f.centavos.value = 9000;
    }
    if (parcelas > 1) {
      f.escolherCartaoId('k1');
      f.repeticao.value = Repeticao.parcelada;
      f.vezes.value = parcelas;
    }
    await tester.pump();
    banco.rede = rede;
    await tester.tap(find.bySemanticsLabel('Salvar despesa'));
    await tester.pumpAndSettle();
    expect(find.byType(NewEntryScreen), findsNothing, reason: 'fecha no toque');
  }

  Future<void> tentarDeNovo(WidgetTester tester) async {
    banco.rede = Rede.boa;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  const naoDeu = 'Não deu para salvar. Confira a conexão.';

  testWidgets('sem rede, o aviso fica até a pessoa decidir e grava uma vez só',
      (tester) async {
    await abrirDespesas(tester);
    await salvar(tester, 'Feira', rede: Rede.semRede);

    expect(gravadas(), isEmpty);
    expect(find.text('Feira'), findsNothing, reason: 'a lista voltou');
    expect(find.text(naoDeu), findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    expect(find.text(naoDeu), findsOneWidget, reason: 'não some sozinho');

    await tentarDeNovo(tester);
    expect(find.text('Feira'), findsOneWidget);
    expect(gravadas().map((l) => l['description']), ['Feira']);
    await fechar(tester);
  });

  testWidgets('a resposta se perdeu: tentar de novo não duplica',
      (tester) async {
    await abrirDespesas(tester);
    await salvar(tester, 'Feira', rede: Rede.perdeAResposta);
    expect(gravadas(), hasLength(1));
    expect(find.text(naoDeu), findsOneWidget);

    await tentarDeNovo(tester);
    expect(gravadas(), hasLength(1));
    expect(find.text('Feira'), findsOneWidget);
    expect(find.text(naoDeu), findsNothing);
    await fechar(tester);
  });

  for (final rede in [Rede.semRede, Rede.perdeAResposta]) {
    testWidgets('parcelada no cartão (${rede.name}): nem falta nem sobra',
        (tester) async {
      await abrirDespesas(tester);
      await salvar(tester, 'Geladeira', rede: rede, parcelas: 3);
      expect(find.text(naoDeu), findsOneWidget);

      await tentarDeNovo(tester);
      expect(find.text(naoDeu), findsNothing);
      expect(gravadas().map((l) => l['installment_number']), [1, 2, 3]);
      expect(gravadas().map((l) => l['amount']), everyElement(30));
      expect(gravadas().map((l) => l['card_invoice_id']).toSet(), hasLength(3),
          reason: 'uma fatura por parcela');
      expect(banco.tabelas['card_invoices'], hasLength(3));
      await fechar(tester);
    });
  }

  testWidgets('o que veio da voz chega ao banco como voz', (tester) async {
    await abrirDespesas(tester);
    await salvar(tester, '',
        rede: Rede.semRede, ditado: Ditado('gastei 50 reais no mercado'));
    await tentarDeNovo(tester);

    expect(gravadas().single, containsPair('source', 'audio'));
    expect(gravadas().single, containsPair('amount', 50));
    await fechar(tester);
  });

  testWidgets('duas falhas, um aviso: um toque repete as duas', (tester) async {
    await abrirDespesas(tester);
    await salvar(tester, 'Feira', rede: Rede.semRede);
    await salvar(tester, 'Farmácia', rede: Rede.semRede);
    expect(find.text('2 mudanças não foram gravadas. Confira a conexão.'),
        findsOneWidget);

    await tentarDeNovo(tester);
    expect(gravadas().map((l) => l['description']),
        unorderedEquals(['Feira', 'Farmácia']));
    await fechar(tester);
  });

  testWidgets('outro aviso passa na frente, e o da falha volta',
      (tester) async {
    await abrirDespesas(tester);
    await salvar(tester, 'Feira', rede: Rede.semRede);
    await salvar(tester, 'Farmácia', rede: Rede.boa);
    expect(find.text('Despesa salva'), findsOneWidget);
    expect(find.text(naoDeu), findsNothing);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text(naoDeu), findsOneWidget);

    await tentarDeNovo(tester);
    expect(gravadas(), hasLength(2));
    await fechar(tester);
  });

  testWidgets('fechar o aviso é desistir', (tester) async {
    await abrirDespesas(tester);
    await salvar(tester, 'Feira', rede: Rede.semRede);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text(naoDeu), findsNothing);

    await salvar(tester, 'Farmácia', rede: Rede.boa);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text(naoDeu), findsNothing);
    expect(gravadas().map((l) => l['description']), ['Farmácia']);
    await fechar(tester);
  });
}

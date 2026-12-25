// A renda e a despesa fixas saem da própria tela de cadastro.
//
// Antes só existiam em "Contas fixas": quem procurava na Receita achava
// "Mensal", que cria lançamentos soltos com data para acabar.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/services/recurrence_runner.dart';
import 'package:spendify/view/finance/recurrences_screen.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/view/wallet/transacoes_screen.dart';
import 'package:spendify/widgets/app_navigation.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late BancoDeMentira banco;
  List<LinhaDoBanco> tabela(String nome) => banco.tabelas[nome] ?? [];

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
        'recurrences': [],
        'categories': [
          for (final t in TipoDeCategoria.values)
            {
              'id': 'cat-${t.noBanco}',
              'user_id': usuarioDeTeste,
              'name': 'Categoria de teste',
              'type': t.noBanco,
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
      });
  });

  tearDown(() async => Get.deleteAll(force: true));

  void telaDoA11(WidgetTester tester) {
    tester.view.devicePixelRatio = 1.6;
    tester.view.physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
  }

  Future<void> fechar(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  /// Abre o cadastro e escolhe "Fixa (todo mês)" tocando na tela.
  Future<EntryFormController> abrirFixa(
      WidgetTester tester, TransactionType tipo) async {
    telaDoA11(tester);
    Get.put(SelectedMonthController());
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: TransacoesScreen(
          aba: tipo.ehReceita ? DestinoApp.receitas : DestinoApp.despesas),
    ));
    await tester.pumpAndSettle();
    Get.to(() => NewEntryScreen(tipo: tipo));
    await tester.pumpAndSettle();
    final f = Get.find<EntryFormController>(tag: tipo.name);
    f.descricao.text = 'Fixa de teste';
    f.centavos.value = 9000;
    await tester.tap(find.text('Não recorrente'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'a lista cabe na tela');
    await tester.tap(find.text('Fixa (todo mês)').last);
    await tester.pumpAndSettle();
    return f;
  }

  for (final tipo in [TransactionType.income, TransactionType.expense]) {
    final salvar = 'Salvar ${tipo.substantivo.toLowerCase()}';

    testWidgets('${tipo.name}: um molde e uma ocorrência ligada a ele',
        (tester) async {
      final f = await abrirFixa(tester, tipo);
      expect(find.text('Repetições'), findsNothing);
      expect(find.textContaining('Todo mês, no dia ${f.diaDaFixa}'),
          findsOneWidget);

      await tester.tap(find.bySemanticsLabel(salvar));
      await tester.pumpAndSettle();

      final molde = tabela('recurrences').single;
      expect(molde, containsPair('type', tipo.valorNoBanco));
      expect(molde, containsPair('amount', 90));
      expect(molde, containsPair('description', 'Fixa de teste'));
      expect(molde['end_date'], isNull);
      expect(tabela('transactions').single['recurrence_id'], molde['id']);
      expect(find.text('Desfazer'), findsNothing);

      // O gerador do mês não repete a que o cadastro já criou.
      expect(
        RecurrenceRunner.aGerar(
          [RecurrenceModel.fromJson(molde)],
          {molde['id'] as String},
          DateTime.now(),
        ),
        isEmpty,
      );
      await fechar(tester);
    });
  }

  testWidgets('a rede caiu: tentar de novo não duplica a fixa',
      (tester) async {
    await abrirFixa(tester, TransactionType.income);
    banco
      ..perdeDe = 'recurrences'
      ..rede = Rede.perdeAResposta;
    await tester.tap(find.bySemanticsLabel('Salvar receita'));
    await tester.pumpAndSettle();
    expect(tabela('transactions'), isEmpty);

    banco.rede = Rede.boa;
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(tabela('recurrences'), hasLength(1));
    expect(tabela('transactions'), hasLength(1));
    await fechar(tester);
  });

  testWidgets('com a divisão ligada, avisa e não grava', (tester) async {
    final f = await abrirFixa(tester, TransactionType.expense);
    f.alternarDivisao(true);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Salvar despesa'));
    await tester.pump();
    expect(find.byType(NewEntryScreen), findsOneWidget);
    expect(tabela('recurrences'), isEmpty);
    expect(tabela('transactions'), isEmpty);
    await fechar(tester);
  });

  testWidgets('em Contas fixas, sem o nome a folha avisa e fica aberta',
      (tester) async {
    telaDoA11(tester);
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: const RecurrencesScreen(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    Future<void> cadastrar() async {
      await tester.ensureVisible(find.text('Cadastrar'));
      await tester.tap(find.text('Cadastrar'));
      await tester.pumpAndSettle();
    }

    await cadastrar();
    expect(find.text('Escreva o que é.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Fixa de teste');
    await cadastrar();
    expect(find.text('Informe o valor.'), findsOneWidget);
    expect(tabela('recurrences'), isEmpty);

    await tester.enterText(find.byType(TextField).at(1), '90');
    await cadastrar();
    expect(find.text('Cadastrar'), findsNothing);
    expect(tabela('recurrences'), hasLength(1));
    await fechar(tester);
  });

  test('a fixa que começa no mês que vem não nasce neste', () {
    RecurrenceModel fixa(DateTime comeco) => RecurrenceModel(
          id: 'a',
          userId: 'u1',
          description: 'Fixa de teste',
          amount: 90,
          type: 'income',
          dayOfMonth: 5,
          startDate: comeco,
        );
    final hoje = DateTime(2026, 12, 23);
    expect(
        RecurrenceRunner.aGerar([fixa(DateTime(2027, 1, 5))], {}, hoje), isEmpty);
    expect(RecurrenceRunner.aGerar([fixa(DateTime(2026, 12, 23))], {}, hoje),
        hasLength(1));
  });
}

// BUG-15: uma conta fixa sem conta nem cartão podia ser efetivada pelo menu
// do lançamento. Ela virava despesa do mês sem sair de saldo nenhum, e a
// lista ainda dizia "no cartão".

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/home/components/latest_expenses_card.dart';
import 'package:spendify/view/monthly/monthly_transaction_list.dart';
import 'package:spendify/view/wallet/settle_action.dart';

TransactionModel _pendente({String? conta, String? cartao}) => TransactionModel(
      id: 't1',
      userId: 'u1',
      amount: 100,
      description: 'Internet',
      type: 'expense',
      category: 'Moradia',
      date: DateTime.now(),
      accountId: conta,
      cardId: cartao,
      confirmationStatus: 'pending',
    );

Transaction _doMes({required bool noCartao}) => Transaction(
      id: 't1',
      data: DateTime(2026, 12, 22),
      valor: -100,
      descricao: 'Internet',
      categoria: 'Moradia',
      afetaSaldoDeConta: false,
      noCartao: noCartao,
    );

Future<void> _lista(WidgetTester tester, Transaction t) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GrupoDoDia(
            dia: t.data,
            itens: [t],
            destacado: false,
            onTocar: (_) {},
          ),
        ),
      ),
    );

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR', null));

  test('só tem destino quem tem conta ou cartão', () {
    expect(_pendente().temDestino, isFalse);
    expect(_pendente(conta: 'c1').temDestino, isTrue);
    expect(_pendente(cartao: 'k1').temDestino, isTrue);
  });

  testWidgets('efetivar sem conta nem cartão avisa e não grava',
      (tester) async {
    TransactionModel? resultado;
    var terminou = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              resultado = await efetivar(context,
                  t: _pendente(), tipo: TransactionType.expense);
              terminou = true;
            },
            child: const Text('efetivar'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('efetivar'));
    await tester.pump();

    expect(terminou, isTrue);
    expect(resultado, isNull);
    // O aviso certo, e não o "Não deu para efetivar" de quem tentou gravar.
    expect(find.textContaining('Falta a conta'), findsOneWidget);
  });

  testWidgets('sem conta não é "no cartão"', (tester) async {
    await _lista(tester, _doMes(noCartao: false));
    expect(find.text('sem conta'), findsOneWidget);
    expect(find.text('no cartão'), findsNothing);
  });

  testWidgets('compra no cartão continua com o selo dela', (tester) async {
    await _lista(tester, _doMes(noCartao: true));
    expect(find.text('no cartão'), findsOneWidget);
    expect(find.text('sem conta'), findsNothing);
  });

  test('"Últimas despesas" só diz Cartão para compra no cartão', () {
    expect(rotuloDeOrigem(_doMes(noCartao: false), null), 'Sem conta');
    expect(rotuloDeOrigem(_doMes(noCartao: true), null), 'Cartão');
    expect(rotuloDeOrigem(_doMes(noCartao: false), 'Nubank'), 'Nubank');
  });
}

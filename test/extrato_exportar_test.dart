// O extrato em CSV e em PDF: os números têm de ser os da tela.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/controller/finance/extrato_export_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/services/pdf_report_service.dart';

TransactionModel _t(String id, String type, double v, int dia,
        {String conta = 'c1', bool pendente = false, String? nome}) =>
    TransactionModel(
      id: id,
      userId: 'u',
      amount: v,
      description: nome ?? id,
      type: type,
      category: 'Outros',
      date: DateTime(2026, 12, dia),
      accountId: conta,
      confirmationStatus: pendente ? 'pending' : 'confirmed',
    );

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  ExtratoParaExportar exportar(List<TransactionModel> ts) {
    final e = montarExtrato(EntradaDoExtrato(
      mes: DateTime(2026, 12),
      hoje: DateTime(2026, 12, 20),
      contas: const [Account(id: 'c1', userId: 'u', nome: 'Nubank')],
      contaId: 'c1',
      historico: [
        for (final t in ts)
          Transaction(
            id: t.id!,
            data: t.date,
            contaId: t.accountId,
            valor: t.signedAmount,
            descricao: t.description,
            categoria: t.category,
            pendente: t.isPending,
          ),
      ],
      lancamentos: ts,
    ));
    return ExtratoParaExportar(
        mes: DateTime(2026, 12), conta: 'Nubank', extrato: e, contaDe: (_) => 'Nubank');
  }

  final x = exportar([
    _t('Salário', 'income', 1800, 5),
    _t('=HYPERLINK("x")', 'expense', 13.5, 8),
    _t('Luz; atrasada', 'expense', 90, 8, pendente: true),
    _t('segredo da outra conta', 'expense', 7, 9, conta: 'c2'),
  ]);

  test('CSV: os mesmos totais da tela, no fim de cada dia', () {
    final linhas = csvDoExtrato(x).split('\n');
    expect(linhas.first, startsWith('\uFEFFData;Situação;'));
    expect(linhas[1], endsWith(';;0,00'));
    expect(linhas[2], endsWith(';1800,00;1800,00'));
    // Dois no dia 8: o saldo vem só no segundo.
    expect(linhas[3], endsWith(';-13,50;'));
    expect(linhas[4], endsWith(';-90,00;1696,50'));
    expect(linhas[5], endsWith(';1786,50'), reason: 'o atual');
    expect(linhas[6], endsWith(';1696,50'), reason: 'o previsto');
    expect(x.extrato.atual, 1786.5);
    expect(x.extrato.previsto, 1696.5);
  });

  test('CSV: descrição não vira fórmula nem quebra a coluna', () {
    final csv = csvDoExtrato(x);
    expect(csv, contains("'=HYPERLINK"));
    expect(csv, contains('"Luz; atrasada"'));
    expect(csv, isNot(contains('segredo')));
  });

  test('os totais somam só o que está no extrato', () {
    expect(x.totais.receitas, 1800);
    expect(x.totais.despesas, 103.5);
    expect(x.totais.quantos, 3);
  });

  test('PDF: sai com dados, sem dados e com mil linhas', () async {
    final gerado = DateTime(2026, 12, 25);
    for (final y in [
      x,
      exportar(const []),
      exportar([
        for (var i = 0; i < 1000; i++)
          _t('Lançamento $i', 'expense', 1, 1 + i % 31),
      ]),
    ]) {
      final bytes = await PdfReportService.extrato(y, geradoEm: gerado);
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(latin1.decode(bytes), isNot(contains('segredo')));
    }
  });
}

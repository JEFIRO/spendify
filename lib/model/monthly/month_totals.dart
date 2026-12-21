// Os números do bloco "Visão geral" da home.
//
// Função pura, fora do build: o mesmo mês entra, os mesmos totais saem, e o
// teste consegue afirmar a regra sem subir widget nenhum.
//
// Transferência fica fora de receita e de despesa — é a regra nº 2 do
// PRODUCT.md: guardar dinheiro ou pagar fatura só move o dinheiro de lugar.
// Compra no cartão, ao contrário, é despesa no dia da compra mesmo sem tocar
// no saldo da conta, e por isso entra aqui.

import 'package:spendify/model/monthly/monthly_transaction.dart';

class MonthTotals {
  /// Saldo somado das contas ao fim do mês. No mês corrente, o saldo de hoje.
  final double saldoContas;

  /// O mesmo saldo contando o que ainda está prometido para o mês.
  final double saldoContasPrevisto;

  final double receitas;
  final double receitasPrevistas;

  /// Positivas: o sinal vira rótulo, não número.
  final double despesas;
  final double despesasPrevistas;

  const MonthTotals({
    required this.saldoContas,
    required this.saldoContasPrevisto,
    required this.receitas,
    required this.receitasPrevistas,
    required this.despesas,
    required this.despesasPrevistas,
  });

  static const vazio = MonthTotals(
    saldoContas: 0,
    saldoContasPrevisto: 0,
    receitas: 0,
    receitasPrevistas: 0,
    despesas: 0,
    despesasPrevistas: 0,
  );

  /// O que sobrou do mês. "Balanço" e "Economia mensal" mostram este mesmo
  /// número: um no card curto, outro no card largo com o previsto ao lado.
  double get balanco => receitas - despesas;
  double get balancoPrevisto => receitasPrevistas - despesasPrevistas;
}

/// Totais do mês `mes`. O saldo das contas vem pronto do ledger — é ele que
/// deriva `user_balances`, e refazer a soma aqui só criaria um segundo número
/// para discordar do primeiro.
MonthTotals computeTotals(
  List<Transaction> txs,
  DateTime mes, {
  required double saldoDasContas,
  required double saldoPrevistoDasContas,
}) {
  var receitas = 0.0;
  var receitasPrevistas = 0.0;
  var despesas = 0.0;
  var despesasPrevistas = 0.0;

  for (final t in txs) {
    if (t.ehTransferencia) continue;
    if (t.data.year != mes.year || t.data.month != mes.month) continue;

    if (t.valor > 0) {
      // O previsto do mês é o total que se espera dele: o que já entrou mais
      // o que ainda está prometido.
      receitasPrevistas += t.valor;
      if (!t.pendente) receitas += t.valor;
    } else if (t.valor < 0) {
      despesasPrevistas += t.valor.abs();
      if (!t.pendente) despesas += t.valor.abs();
    }
  }

  return MonthTotals(
    saldoContas: saldoDasContas,
    saldoContasPrevisto: saldoPrevistoDasContas,
    receitas: receitas,
    receitasPrevistas: receitasPrevistas,
    despesas: despesas,
    despesasPrevistas: despesasPrevistas,
  );
}

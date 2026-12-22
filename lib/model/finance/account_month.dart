// O mês de uma conta, calculado num lugar só.
//
// Esta função é a fonte dos números de TODAS as telas de conta — lista,
// detalhes, detalhamento — e do card "Contas" da tela inicial. É de propósito:
// enquanto cada tela somava do seu jeito, a lista dizia um saldo e o
// detalhamento dizia outro, e não havia como saber qual estava certo.
//
// Função pura, fora do build: o mesmo mês entra, os mesmos números saem, e o
// teste afirma a regra sem subir widget nenhum
// (test/account_month_test.dart).
//
// Regras herdadas do ledger (ver MonthlyLedgerRepository):
//   - `valor` é assinado: positivo entra na conta, negativo sai.
//   - `afetaSaldoDeConta` é falso para compra no cartão: ela é despesa no dia
//     da compra, mas o dinheiro só sai da conta quando a fatura é paga.
//   - transferência não é receita nem despesa; cada perna é uma linha, com a
//     sua conta e o seu sinal.

import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

class AccountMonthSummary {
  /// Saldo acumulado até o fim do mês anterior: o saldo inicial cadastrado
  /// mais tudo que foi efetivado antes do mês. É o "Saldo Inicial" das telas.
  final double saldoInicial;

  final double receitasEfetivadas;
  final double receitasPendentes;

  /// Positivas: o sinal vira rótulo, não número.
  final double despesasEfetivadas;
  final double despesasPendentes;

  final double transfCreditadasEfetivadas;
  final double transfCreditadasPendentes;

  /// Positivas, como as despesas.
  final double transfDebitadasEfetivadas;
  final double transfDebitadasPendentes;

  const AccountMonthSummary({
    required this.saldoInicial,
    required this.receitasEfetivadas,
    required this.receitasPendentes,
    required this.despesasEfetivadas,
    required this.despesasPendentes,
    required this.transfCreditadasEfetivadas,
    required this.transfCreditadasPendentes,
    required this.transfDebitadasEfetivadas,
    required this.transfDebitadasPendentes,
  });

  static const vazio = AccountMonthSummary(
    saldoInicial: 0,
    receitasEfetivadas: 0,
    receitasPendentes: 0,
    despesasEfetivadas: 0,
    despesasPendentes: 0,
    transfCreditadasEfetivadas: 0,
    transfCreditadasPendentes: 0,
    transfDebitadasEfetivadas: 0,
    transfDebitadasPendentes: 0,
  );

  /// O que de fato aconteceu: só o efetivado.
  double get saldoFinal =>
      saldoInicial +
      receitasEfetivadas +
      transfCreditadasEfetivadas -
      despesasEfetivadas -
      transfDebitadasEfetivadas;

  /// O saldo final mais tudo que ainda está prometido para o mês.
  double get saldoPrevisto =>
      saldoFinal +
      receitasPendentes +
      transfCreditadasPendentes -
      despesasPendentes -
      transfDebitadasPendentes;

  /// Quanto o mês mexeu, sem a herança do mês anterior.
  double get saldoSemInicial => saldoFinal - saldoInicial;

  /// Verdadeiro quando ainda há algo prometido — é o que decide se o card
  /// mostra a linha "Previsto".
  bool get temPendencias =>
      receitasPendentes != 0 ||
      despesasPendentes != 0 ||
      transfCreditadasPendentes != 0 ||
      transfDebitadasPendentes != 0;

  AccountMonthSummary operator +(AccountMonthSummary o) => AccountMonthSummary(
        saldoInicial: saldoInicial + o.saldoInicial,
        receitasEfetivadas: receitasEfetivadas + o.receitasEfetivadas,
        receitasPendentes: receitasPendentes + o.receitasPendentes,
        despesasEfetivadas: despesasEfetivadas + o.despesasEfetivadas,
        despesasPendentes: despesasPendentes + o.despesasPendentes,
        transfCreditadasEfetivadas:
            transfCreditadasEfetivadas + o.transfCreditadasEfetivadas,
        transfCreditadasPendentes:
            transfCreditadasPendentes + o.transfCreditadasPendentes,
        transfDebitadasEfetivadas:
            transfDebitadasEfetivadas + o.transfDebitadasEfetivadas,
        transfDebitadasPendentes:
            transfDebitadasPendentes + o.transfDebitadasPendentes,
      );
}

/// O mês de `conta` dentro de `mes`.
///
/// `txs` precisa conter o histórico da conta até o fim de `mes` — a função
/// separa sozinha o que ficou para trás (vira saldo inicial) do que aconteceu
/// dentro do mês. Linhas de outras contas, compras no cartão e linhas sem
/// conta são descartadas aqui, não na tela.
AccountMonthSummary computeAccountMonth(
  Account conta,
  List<Transaction> txs,
  DateTime mes,
) {
  final inicioDoMes = DateTime(mes.year, mes.month);
  final inicioDoProximo = DateTime(mes.year, mes.month + 1);

  var anteriores = 0.0;
  var receitasEf = 0.0;
  var receitasPend = 0.0;
  var despesasEf = 0.0;
  var despesasPend = 0.0;
  var credEf = 0.0;
  var credPend = 0.0;
  var debEf = 0.0;
  var debPend = 0.0;

  for (final t in txs) {
    if (!t.afetaSaldoDeConta) continue;
    if (t.contaId == null || t.contaId != conta.id) continue;
    if (!t.data.isBefore(inicioDoProximo)) continue;

    // Antes do mês: só o que foi efetivado vira saldo de abertura. Promessa
    // de mês passado que ninguém confirmou não virou dinheiro.
    if (t.data.isBefore(inicioDoMes)) {
      if (!t.pendente) anteriores += t.valor;
      continue;
    }

    final valor = t.valor;
    if (t.ehTransferencia) {
      if (valor >= 0) {
        if (t.pendente) {
          credPend += valor;
        } else {
          credEf += valor;
        }
      } else {
        if (t.pendente) {
          debPend += -valor;
        } else {
          debEf += -valor;
        }
      }
    } else if (valor >= 0) {
      if (t.pendente) {
        receitasPend += valor;
      } else {
        receitasEf += valor;
      }
    } else {
      if (t.pendente) {
        despesasPend += -valor;
      } else {
        despesasEf += -valor;
      }
    }
  }

  return AccountMonthSummary(
    saldoInicial: conta.saldoInicial + anteriores,
    receitasEfetivadas: receitasEf,
    receitasPendentes: receitasPend,
    despesasEfetivadas: despesasEf,
    despesasPendentes: despesasPend,
    transfCreditadasEfetivadas: credEf,
    transfCreditadasPendentes: credPend,
    transfDebitadasEfetivadas: debEf,
    transfDebitadasPendentes: debPend,
  );
}

/// O consolidado de várias contas, como o bottom sheet "Detalhamento das
/// contas" e o card "Contas" da tela inicial mostram.
class AccountsMonthTotals {
  /// Soma das contas que entram no consolidado.
  final AccountMonthSummary somadas;

  /// Soma das contas com "Ignorar nos totais" ligado.
  final AccountMonthSummary naoSomadas;

  /// Quantas contas entraram na conta (somadas + não somadas).
  final int registros;

  const AccountsMonthTotals({
    required this.somadas,
    required this.naoSomadas,
    required this.registros,
  });

  static const vazio = AccountsMonthTotals(
    somadas: AccountMonthSummary.vazio,
    naoSomadas: AccountMonthSummary.vazio,
    registros: 0,
  );

  double get saldoAtual => somadas.saldoFinal;
  double get saldoPrevisto => somadas.saldoPrevisto;
  double get saldoNaoSomado => naoSomadas.saldoFinal;
  double get totalComNaoSomadas => saldoAtual + saldoNaoSomado;
}

/// Soma o mês de cada conta. `ignorarNosTotais` separa, não exclui: o total
/// das ignoradas continua visível como "Não somadas".
AccountsMonthTotals computeAccountsMonth(
  List<Account> contas,
  List<Transaction> txs,
  DateTime mes,
) {
  var somadas = AccountMonthSummary.vazio;
  var naoSomadas = AccountMonthSummary.vazio;

  for (final c in contas) {
    final resumo = computeAccountMonth(c, txs, mes);
    if (c.ignorarNosTotais) {
      naoSomadas = naoSomadas + resumo;
    } else {
      somadas = somadas + resumo;
    }
  }

  return AccountsMonthTotals(
    somadas: somadas,
    naoSomadas: naoSomadas,
    registros: contas.length,
  );
}

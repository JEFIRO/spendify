import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/monthly/month_totals.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

final dezembro = DateTime(2026, 12);

Transaction tx(
  String id,
  int dia,
  double valor, {
  bool pendente = false,
  bool transferencia = false,
  bool afetaSaldo = true,
}) =>
    Transaction(
      id: id,
      data: DateTime(2026, 12, dia, 10),
      valor: valor,
      descricao: id,
      categoria: 'Mercado',
      pendente: pendente,
      ehTransferencia: transferencia,
      afetaSaldoDeConta: afetaSaldo,
    );

MonthTotals totais(List<Transaction> txs,
        {double saldo = 0, double previsto = 0}) =>
    computeTotals(txs, dezembro,
        saldoDasContas: saldo, saldoPrevistoDasContas: previsto);

void main() {
  group('computeTotals', () {
    test('mês sem lançamento zera tudo e não quebra', () {
      final t = totais(const []);
      expect(t.receitas, 0);
      expect(t.despesas, 0);
      expect(t.balanco, 0);
      expect(t.balancoPrevisto, 0);
    });

    test('separa realizado de previsto', () {
      final t = totais([
        tx('r1', 5, 1600),
        tx('d1', 6, -169),
        tx('r2', 28, 900, pendente: true),
        tx('d2', 29, -300, pendente: true),
      ]);

      expect(t.receitas, 1600);
      expect(t.despesas, 169);
      expect(t.receitasPrevistas, 2500); // o que entrou mais o prometido
      expect(t.despesasPrevistas, 469);
      expect(t.balanco, 1431);
      expect(t.balancoPrevisto, 2031);
    });

    test('mês só com previsto mostra zero no realizado', () {
      final t = totais([
        tx('r1', 28, 1600, pendente: true),
        tx('d1', 29, -169, pendente: true),
      ]);

      expect(t.receitas, 0);
      expect(t.despesas, 0);
      expect(t.balanco, 0);
      expect(t.receitasPrevistas, 1600);
      expect(t.despesasPrevistas, 169);
      expect(t.balancoPrevisto, 1431);
    });

    test('transferência não é receita nem despesa', () {
      final t = totais([
        tx('saida', 5, -500, transferencia: true),
        tx('entrada', 5, 500, transferencia: true),
        tx('d1', 6, -40),
      ]);

      expect(t.receitas, 0);
      expect(t.despesas, 40);
    });

    test('compra no cartão é despesa mesmo sem tocar na conta', () {
      final t = totais([tx('cartao', 7, -250, afetaSaldo: false)]);

      expect(t.despesas, 250);
      expect(t.despesasPrevistas, 250);
    });

    test('lançamento de outro mês fica de fora', () {
      final fora = Transaction(
        id: 'nov',
        data: DateTime(2026, 11, 30),
        valor: -800,
        descricao: 'novembro',
        categoria: 'Mercado',
      );
      final t = totais([fora, tx('d1', 3, -20)]);

      expect(t.despesas, 20);
    });

    test('saldo das contas vem do ledger, não da soma daqui', () {
      final t = totais(
        [tx('d1', 3, -100)],
        saldo: -2499.20,
        previsto: -1068.20,
      );

      expect(t.saldoContas, -2499.20);
      expect(t.saldoContasPrevisto, -1068.20);
    });
  });
}

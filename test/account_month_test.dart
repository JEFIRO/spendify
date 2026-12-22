// O mês de uma conta.
//
// O caso central é o da tela de detalhes do Nubank: saldo inicial negativo,
// uma receita já efetivada, outra prometida e uma despesa pendente. Os três
// saldos que as telas mostram saem daí — e é esse trio que precisa bater em
// toda tela do módulo.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/account_month.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

const _conta = Account(
  id: 'c1',
  userId: 'u1',
  nome: 'Nubank',
  saldoInicial: -1699.20,
);

final _novembro = DateTime(2026, 11);

Transaction _t({
  required String id,
  required DateTime data,
  required double valor,
  bool pendente = false,
  bool transferencia = false,
  bool afetaConta = true,
  String? conta = 'c1',
}) =>
    Transaction(
      id: id,
      data: data,
      valor: valor,
      descricao: id,
      categoria: 'Outros',
      pendente: pendente,
      afetaSaldoDeConta: afetaConta,
      ehTransferencia: transferencia,
      contaId: conta,
    );

void main() {
  group('computeAccountMonth', () {
    test('reproduz os números da tela de detalhes', () {
      final resumo = computeAccountMonth(
        _conta,
        [
          _t(id: 'salário', data: DateTime(2026, 11, 5), valor: 800),
          _t(
            id: 'salário 2',
            data: DateTime(2026, 11, 20),
            valor: 800,
            pendente: true,
          ),
          _t(
            id: 'luz',
            data: DateTime(2026, 11, 25),
            valor: -169,
            pendente: true,
          ),
        ],
        _novembro,
      );

      expect(resumo.saldoInicial, closeTo(-1699.20, 0.001));
      expect(resumo.receitasEfetivadas, closeTo(800, 0.001));
      expect(resumo.receitasPendentes, closeTo(800, 0.001));
      expect(resumo.despesasPendentes, closeTo(169, 0.001));
      expect(resumo.despesasEfetivadas, 0);

      expect(resumo.saldoFinal, closeTo(-899.20, 0.001));
      expect(resumo.saldoPrevisto, closeTo(-268.20, 0.001));
      expect(resumo.saldoSemInicial, closeTo(800, 0.001));
      expect(resumo.temPendencias, isTrue);
    });

    test('saldo inicial acumula o que foi efetivado antes do mês', () {
      final resumo = computeAccountMonth(
        const Account(id: 'c1', userId: 'u1', nome: 'Nubank', saldoInicial: 100),
        [
          _t(id: 'outubro', data: DateTime(2026, 10, 10), valor: -50),
          // Promessa de outubro que ninguém confirmou: não virou dinheiro.
          _t(
            id: 'outubro pendente',
            data: DateTime(2026, 10, 12),
            valor: -300,
            pendente: true,
          ),
          _t(id: 'novembro', data: DateTime(2026, 11, 3), valor: 25),
        ],
        _novembro,
      );

      expect(resumo.saldoInicial, closeTo(50, 0.001));
      expect(resumo.saldoFinal, closeTo(75, 0.001));
    });

    test('separa transferência creditada de debitada, e de receita/despesa', () {
      final resumo = computeAccountMonth(
        const Account(id: 'c1', userId: 'u1', nome: 'Nubank'),
        [
          _t(
            id: 'veio do Itaú',
            data: DateTime(2026, 11, 2),
            valor: 300,
            transferencia: true,
          ),
          _t(
            id: 'foi para a poupança',
            data: DateTime(2026, 11, 4),
            valor: -120,
            transferencia: true,
          ),
          _t(
            id: 'vai para a poupança',
            data: DateTime(2026, 11, 28),
            valor: -80,
            transferencia: true,
            pendente: true,
          ),
        ],
        _novembro,
      );

      expect(resumo.transfCreditadasEfetivadas, closeTo(300, 0.001));
      expect(resumo.transfDebitadasEfetivadas, closeTo(120, 0.001));
      expect(resumo.transfDebitadasPendentes, closeTo(80, 0.001));
      expect(resumo.receitasEfetivadas, 0);
      expect(resumo.despesasEfetivadas, 0);
      expect(resumo.saldoFinal, closeTo(180, 0.001));
      expect(resumo.saldoPrevisto, closeTo(100, 0.001));
    });

    test('ignora outra conta, compra no cartão e mês seguinte', () {
      final resumo = computeAccountMonth(
        const Account(id: 'c1', userId: 'u1', nome: 'Nubank'),
        [
          _t(id: 'outra conta', data: DateTime(2026, 11, 5), valor: -500, conta: 'c2'),
          _t(
            id: 'compra no cartão',
            data: DateTime(2026, 11, 6),
            valor: -90,
            afetaConta: false,
            conta: null,
          ),
          _t(id: 'dezembro', data: DateTime(2026, 12, 1), valor: -40),
          _t(id: 'novembro', data: DateTime(2026, 11, 7), valor: -10),
        ],
        _novembro,
      );

      expect(resumo.despesasEfetivadas, closeTo(10, 0.001));
      expect(resumo.saldoFinal, closeTo(-10, 0.001));
    });

    test('mês sem movimentação fecha com o que abriu', () {
      final resumo = computeAccountMonth(
        const Account(id: 'c1', userId: 'u1', nome: 'Nubank', saldoInicial: -1699.20),
        const [],
        _novembro,
      );

      expect(resumo.saldoFinal, closeTo(-1699.20, 0.001));
      expect(resumo.saldoPrevisto, closeTo(-1699.20, 0.001));
      expect(resumo.saldoSemInicial, 0);
      expect(resumo.temPendencias, isFalse);
    });
  });

  group('computeAccountsMonth', () {
    test('separa as contas ignoradas em vez de descartá-las', () {
      const somada = Account(id: 'c1', userId: 'u1', nome: 'Nubank', saldoInicial: 200);
      const ignorada = Account(
        id: 'c2',
        userId: 'u1',
        nome: 'Reserva',
        saldoInicial: 1000,
        ignorarNosTotais: true,
      );

      final totais = computeAccountsMonth(
        [somada, ignorada],
        [
          _t(id: 'gasto', data: DateTime(2026, 11, 5), valor: -50),
          _t(id: 'aporte', data: DateTime(2026, 11, 6), valor: 500, conta: 'c2'),
        ],
        _novembro,
      );

      expect(totais.registros, 2);
      expect(totais.saldoAtual, closeTo(150, 0.001));
      expect(totais.saldoNaoSomado, closeTo(1500, 0.001));
      expect(totais.totalComNaoSomadas, closeTo(1650, 0.001));
    });

    test('o consolidado soma os pendentes de todas as contas', () {
      const a = Account(id: 'c1', userId: 'u1', nome: 'A');
      const b = Account(id: 'c2', userId: 'u1', nome: 'B');

      final totais = computeAccountsMonth(
        [a, b],
        [
          _t(id: 'a1', data: DateTime(2026, 11, 5), valor: 800),
          _t(id: 'a2', data: DateTime(2026, 11, 20), valor: 800, pendente: true),
          _t(
            id: 'b1',
            data: DateTime(2026, 11, 25),
            valor: -169,
            pendente: true,
            conta: 'c2',
          ),
        ],
        _novembro,
      );

      expect(totais.saldoAtual, closeTo(800, 0.001));
      expect(totais.saldoPrevisto, closeTo(1431, 0.001));
      expect(totais.somadas.receitasPendentes, closeTo(800, 0.001));
      expect(totais.somadas.despesasPendentes, closeTo(169, 0.001));
    });
  });
}

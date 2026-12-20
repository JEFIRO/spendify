// Rateio de parcelas — critério 7 do PRD.
//
// A regra: a soma das N parcelas fecha exatamente com o total da compra.
// O resto dos centavos vai na primeira. Isso importa porque o cliente
// confere a fatura contra a compra: se as parcelas somam R$ 99,99 numa
// compra de R$ 100,00, o centavo sumido vira uma dúvida que ninguém
// consegue responder depois.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance_models.dart';

InstallmentPurchaseModel compra(double total, int parcelas) =>
    InstallmentPurchaseModel(
      userId: 'u',
      description: 'teste',
      totalAmount: total,
      installments: parcelas,
      firstDueDate: DateTime(2026, 1, 10),
      purchasedOn: DateTime(2026, 1, 5),
    );

/// Soma em centavos, para não comparar double com double.
int somaEmCentavos(InstallmentPurchaseModel c) {
  var total = 0;
  for (var n = 1; n <= c.installments; n++) {
    total += (c.installmentAmount(n) * 100).round();
  }
  return total;
}

void main() {
  group('rateio fecha com o total', () {
    test('100,00 em 3x deixa o centavo extra na primeira', () {
      final c = compra(100.00, 3);
      expect(c.installmentAmount(1), closeTo(33.34, 0.0001));
      expect(c.installmentAmount(2), closeTo(33.33, 0.0001));
      expect(c.installmentAmount(3), closeTo(33.33, 0.0001));
      expect(somaEmCentavos(c), 10000);
    });

    test('divisão exata não mexe na primeira parcela', () {
      final c = compra(1200.00, 12);
      for (var n = 1; n <= 12; n++) {
        expect(c.installmentAmount(n), closeTo(100.00, 0.0001));
      }
      expect(somaEmCentavos(c), 120000);
    });

    test('1x devolve o total inteiro', () {
      final c = compra(249.90, 1);
      expect(c.installmentAmount(1), closeTo(249.90, 0.0001));
      expect(somaEmCentavos(c), 24990);
    });

    test('valor menor que o número de parcelas ainda fecha', () {
      // 5 centavos em 3x: 0,03 + 0,01 + 0,01.
      final c = compra(0.05, 3);
      expect(c.installmentAmount(1), closeTo(0.03, 0.0001));
      expect(c.installmentAmount(2), closeTo(0.01, 0.0001));
      expect(c.installmentAmount(3), closeTo(0.01, 0.0001));
      expect(somaEmCentavos(c), 5);
    });

    test('valores quebrados típicos de cartão fecham sempre', () {
      const totais = [
        99.99, 1.00, 10.00, 33.33, 149.90, 1999.99, 0.03, 7.77, 2500.00, 89.90,
      ];
      const parcelamentos = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 18, 24];

      for (final total in totais) {
        for (final n in parcelamentos) {
          final c = compra(total, n);
          expect(
            somaEmCentavos(c),
            (total * 100).round(),
            reason: 'R\$ $total em ${n}x não fechou',
          );
        }
      }
    });
  });

  group('invariantes do rateio', () {
    test('nenhuma parcela é negativa ou zero quando o total é positivo', () {
      for (final n in [2, 3, 7, 12, 24]) {
        final c = compra(50.00, n);
        for (var i = 1; i <= n; i++) {
          expect(c.installmentAmount(i), greaterThan(0),
              reason: 'parcela $i de ${n}x ficou <= 0');
        }
      }
    });

    test('a primeira nunca é menor que as outras', () {
      for (final total in [100.00, 99.99, 0.07, 1234.56]) {
        for (final n in [2, 3, 6, 11]) {
          final c = compra(total, n);
          for (var i = 2; i <= n; i++) {
            expect(
              c.installmentAmount(1),
              greaterThanOrEqualTo(c.installmentAmount(i)),
              reason: 'R\$ $total em ${n}x: parcela $i passou a primeira',
            );
          }
        }
      }
    });

    test('a diferença entre a primeira e as demais nunca passa de 1 centavo '
        'por parcela restante', () {
      final c = compra(100.00, 3);
      final difCentavos =
          ((c.installmentAmount(1) - c.installmentAmount(2)) * 100).round();
      expect(difCentavos, lessThan(3));
    });
  });
}

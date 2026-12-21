// Testes da regra "ponto só nas datas marcadas no eixo".
//
// É a regra que decide onde a curva toca, então ela é testada aqui — sem
// tela, sem Supabase, sem relógio: `hoje` entra por parâmetro.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/monthly/daily_spots.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

/// Dezembro de 2026: 31 dias.
final dezembro = DateTime(2026, 12);

/// Um dia bem depois do fim do mês, para os testes de mês fechado.
final depoisDoMes = DateTime(2027, 1, 15);

Transaction tx(
  String id,
  int dia,
  double valor, {
  int hora = 10,
  bool pendente = false,
  bool noCartao = false,
}) =>
    Transaction(
      id: id,
      data: DateTime(2026, 12, dia, hora),
      valor: valor,
      descricao: id,
      categoria: 'Teste',
      pendente: pendente,
      afetaSaldoDeConta: !noCartao,
    );

void main() {
  group('buildAxisDates', () {
    test('marca o dia 1 e depois de sete em sete', () {
      expect(buildAxisDates(dezembro).map((d) => d.day).toList(),
          [1, 8, 15, 22, 29]);
    });

    test('nunca passa do fim do mês', () {
      // Fevereiro de 2026: 28 dias.
      expect(buildAxisDates(DateTime(2026, 2)).map((d) => d.day).toList(),
          [1, 8, 15, 22]);
    });
  });

  group('buildPoints', () {
    test('mês sem transações gera linha plana no saldo inicial', () {
      final pontos = buildPoints([], 1500, dezembro, depoisDoMes);

      expect(pontos.map((p) => p.data.day).toList(), [1, 8, 15, 22, 29]);
      expect(pontos.every((p) => p.saldo == 1500), isTrue);
      expect(pontos.every((p) => p.movimentadoNoPeriodo == 0), isTrue);
    });

    test('transação no dia 20 aparece no ponto de hoje e no de 22/12', () {
      // Hoje é 20/12: 20 não é data marcada, então ganha o ponto extra.
      final em20 = buildPoints(
        [tx('a', 20, 3000)],
        1500,
        dezembro,
        DateTime(2026, 12, 20, 14),
      );

      expect(em20.map((p) => p.data.day).toList(), [1, 8, 15, 20]);
      expect(em20.last.ehHoje, isTrue);
      expect(em20.last.saldo, 4500);
      expect(em20.last.movimentadoNoPeriodo, 3000);
      expect(em20.last.desde!.day, 15);

      // Quando o 22 chegar, o saldo está lá — e sem ponto extra, porque 22 é
      // data marcada.
      final em22 = buildPoints(
        [tx('a', 20, 3000)],
        1500,
        dezembro,
        DateTime(2026, 12, 22, 9),
      );

      expect(em22.map((p) => p.data.day).toList(), [1, 8, 15, 22]);
      expect(em22.every((p) => !p.ehHoje), isTrue);
      expect(em22.last.saldo, 4500);
    });

    test('transações entre 08/12 e 15/12 somam no ponto de 15/12', () {
      final pontos = buildPoints([
        tx('a', 9, -100),
        tx('b', 12, -250),
        tx('c', 15, 50),
      ], 1000, dezembro, depoisDoMes);

      expect(pontos.firstWhere((p) => p.data.day == 8).saldo, 1000);

      final em15 = pontos.firstWhere((p) => p.data.day == 15);
      expect(em15.saldo, 700, reason: '1000 - 100 - 250 + 50');
      expect(em15.movimentadoNoPeriodo, -300);
      expect(em15.desde!.day, 8);

      expect(pontos.last.saldo, 700, reason: 'nada mais se moveu');
    });

    test('mês passado mostra todas as datas marcadas, 29/12 inclusive', () {
      final pontos = buildPoints([
        tx('a', 3, 4000),
        tx('b', 10, -1200),
        tx('c', 18, -800),
        tx('d', 30, -500),
      ], 1000, dezembro, depoisDoMes);

      expect(pontos.map((p) => p.data.day).toList(), [1, 8, 15, 22, 29]);
      expect(pontos.map((p) => p.saldo).toList(),
          [1000, 5000, 3800, 3000, 3000]);
      expect(pontos.every((p) => !p.ehHoje), isTrue,
          reason: 'mês fechado não tem ponto de hoje');
    });

    test('data marcada no futuro não tem ponto', () {
      final pontos = buildPoints(
        [],
        1000,
        dezembro,
        DateTime(2026, 12, 9),
      );

      expect(pontos.map((p) => p.data.day).toList(), [1, 8, 9],
          reason: '15, 22 e 29 ainda não aconteceram');
    });

    test('mês inteiro no futuro não desenha nada', () {
      final pontos =
          buildPoints([], 1000, DateTime(2027, 3), DateTime(2026, 12, 20));

      expect(pontos, isEmpty);
    });

    test('previsto e compra no cartão não mexem na linha', () {
      final pontos = buildPoints([
        tx('conta', 10, -100),
        tx('previsto', 10, -999, pendente: true),
        tx('cartao', 10, -999, noCartao: true),
      ], 1000, dezembro, depoisDoMes);

      expect(pontos.last.saldo, 900);
    });

    test('saldo negativo é respeitado', () {
      final pontos =
          buildPoints([tx('a', 2, -1500)], 1000, dezembro, depoisDoMes);

      expect(pontos.last.saldo, -500);
    });
  });

  group('buildSpots', () {
    test('devolve um spot por data marcada', () {
      final spots = buildSpots(
        [tx('a', 20, 3000)],
        1500,
        dezembro,
        DateTime(2026, 12, 20, 14),
      );

      expect(spots.map((s) => s.x).toList(), [1, 8, 15, 20]);
      expect(spots.last.y, 4500);
    });
  });

  group('buildPrevistoSpots', () {
    test('sem lançamento previsto, não há tracejado', () {
      expect(
        buildPrevistoSpots(
          [tx('a', 20, 3000)],
          1500,
          dezembro,
          DateTime(2026, 12, 20),
        ),
        isEmpty,
      );
    });

    test('parte do último ponto real e acumula o previsto', () {
      final spots = buildPrevistoSpots([
        tx('a', 20, 3000),
        tx('p1', 25, -500, pendente: true),
        tx('p2', 30, -300, pendente: true),
      ], 1500, dezembro, DateTime(2026, 12, 20));

      expect(spots.first, isA<dynamic>());
      expect(spots.map((s) => s.x).toList(), [20, 22, 29, 31]);
      expect(spots.map((s) => s.y).toList(), [4500, 4500, 4000, 3700]);
    });
  });
}

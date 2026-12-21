// A geração mensal não pode duplicar nada.
//
// Uma duplicata aqui vira despesa dobrada no mês do cliente, e ele só
// descobre conferindo. Como a regra decide sozinha, sem ninguém mandar,
// precisa estar certa antes de rodar.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/services/recurrence_runner.dart';

RecurrenceModel _r({
  required String id,
  required int dia,
  bool ativa = true,
}) =>
    RecurrenceModel(
      id: id,
      userId: 'u1',
      description: 'Aluguel $id',
      amount: 1000,
      type: 'expense',
      dayOfMonth: dia,
      startDate: DateTime(2026, 1, 1),
      active: ativa,
    );

void main() {
  group('geração mensal das contas fixas', () {
    test('gera o que ainda não existe neste mês', () {
      final saida = RecurrenceRunner.aGerar(
        [_r(id: 'a', dia: 5)],
        <String>{},
        DateTime(2026, 10, 10),
      );
      expect(saida.map((r) => r.id), ['a']);
    });

    test('não repete o que o mês já tem', () {
      final saida = RecurrenceRunner.aGerar(
        [_r(id: 'a', dia: 5)],
        {'a'},
        DateTime(2026, 10, 10),
      );
      expect(saida, isEmpty);
    });

    test('abrir o app três vezes no mesmo dia gera uma vez só', () {
      final ativas = [_r(id: 'a', dia: 1), _r(id: 'b', dia: 1)];
      final jaFeitas = <String>{};
      final hoje = DateTime(2026, 10, 1);

      var total = 0;
      for (var i = 0; i < 3; i++) {
        final rodada = RecurrenceRunner.aGerar(ativas, jaFeitas, hoje);
        total += rodada.length;
        // O que foi gerado passa a existir — é o que o banco devolveria na
        // abertura seguinte.
        jaFeitas.addAll(rodada.map((r) => r.id!));
      }

      expect(total, 2, reason: 'duas recorrências, uma ocorrência cada');
    });

    test('espera o dia chegar', () {
      final saida = RecurrenceRunner.aGerar(
        [_r(id: 'a', dia: 20)],
        <String>{},
        DateTime(2026, 10, 5),
      );
      expect(saida, isEmpty, reason: 'dia 20 ainda não chegou no dia 5');
    });

    test('gera no próprio dia do vencimento', () {
      final saida = RecurrenceRunner.aGerar(
        [_r(id: 'a', dia: 20)],
        <String>{},
        DateTime(2026, 10, 20),
      );
      expect(saida.map((r) => r.id), ['a']);
    });

    test('recorrência sem id é ignorada', () {
      final semId = RecurrenceModel(
        userId: 'u1',
        description: 'Nova',
        amount: 10,
        type: 'expense',
        dayOfMonth: 1,
        startDate: DateTime(2026, 1, 1),
      );
      final saida = RecurrenceRunner.aGerar(
        [semId],
        <String>{},
        DateTime(2026, 10, 10),
      );
      expect(saida, isEmpty);
    });

    test('mês novo gera de novo, porque a consulta é por mês', () {
      // Em novembro o banco devolve vazio para novembro, mesmo tendo a
      // ocorrência de outubro: a consulta filtra pelo mês corrente.
      final saida = RecurrenceRunner.aGerar(
        [_r(id: 'a', dia: 5)],
        <String>{},
        DateTime(2026, 11, 7),
      );
      expect(saida.map((r) => r.id), ['a']);
    });
  });
}

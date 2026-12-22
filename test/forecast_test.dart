import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/forecast.dart';

RecurrenceModel fixa({
  String id = 'r1',
  String descricao = 'Salario',
  double valor = 1743,
  String tipo = 'income',
  int dia = 5,
  DateTime? comeco,
  DateTime? fim,
  bool ativa = true,
}) =>
    RecurrenceModel(
      id: id,
      userId: 'u1',
      description: descricao,
      amount: valor,
      type: tipo,
      category: 'Salario',
      dayOfMonth: dia,
      startDate: comeco ?? DateTime(2026, 1, 1),
      endDate: fim,
      active: ativa,
    );

TransactionModel ocorrencia(String recorrenciaId) => TransactionModel(
      userId: 'u1',
      amount: 1743,
      description: 'Salario',
      type: 'income',
      category: 'Salario',
      date: DateTime(2026, 12, 5),
      recurrenceId: recorrenciaId,
    );

void main() {
  final hoje = DateTime(2026, 12, 21);

  group('previsão das fixas', () {
    test('mês à frente mostra a fixa que ainda não existe', () {
      final p = previstosDoMes(
        ativas: [fixa()],
        jaNoMes: const [],
        mes: DateTime(2027, 1),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, hasLength(1));
      expect(p.single.descricao, 'Salario');
      expect(p.single.data, DateTime(2027, 1, 5));
    });

    test('mês passado não inventa nada', () {
      final p = previstosDoMes(
        ativas: [fixa()],
        jaNoMes: const [],
        mes: DateTime(2026, 11),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, isEmpty);
    });

    test('não repete o que o mês já tem', () {
      final p = previstosDoMes(
        ativas: [fixa()],
        jaNoMes: [ocorrencia('r1')],
        mes: DateTime(2026, 12),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, isEmpty);
    });

    test('no mês corrente, só o dia que ainda não chegou', () {
      final p = previstosDoMes(
        ativas: [
          fixa(id: 'r2', descricao: 'Internet', tipo: 'expense', dia: 28)
        ],
        jaNoMes: const [],
        mes: DateTime(2026, 12),
        hoje: hoje,
        tipo: 'expense',
      );
      expect(p, hasLength(1));
      expect(p.single.data, DateTime(2026, 12, 28));
    });

    test('no mês corrente, o dia que já passou não vira previsão', () {
      final p = previstosDoMes(
        ativas: [fixa(dia: 5)],
        jaNoMes: const [],
        mes: DateTime(2026, 12),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, isEmpty);
    });

    test('filtra pelo tipo pedido', () {
      final p = previstosDoMes(
        ativas: [fixa(), fixa(id: 'r3', tipo: 'expense', descricao: 'Aluguel')],
        jaNoMes: const [],
        mes: DateTime(2027, 2),
        hoje: hoje,
        tipo: 'expense',
      );
      expect(p.single.descricao, 'Aluguel');
    });

    test('pausada não aparece', () {
      final p = previstosDoMes(
        ativas: [fixa(ativa: false)],
        jaNoMes: const [],
        mes: DateTime(2027, 1),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, isEmpty);
    });

    test('respeita o fim da série', () {
      final p = previstosDoMes(
        ativas: [fixa(fim: DateTime(2026, 12, 31))],
        jaNoMes: const [],
        mes: DateTime(2027, 1),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, isEmpty);
    });

    test('respeita o começo da série', () {
      final p = previstosDoMes(
        ativas: [fixa(comeco: DateTime(2027, 3, 1))],
        jaNoMes: const [],
        mes: DateTime(2027, 1),
        hoje: hoje,
        tipo: 'income',
      );
      expect(p, isEmpty);
    });

    test('dia 31 cai no último dia de fevereiro', () {
      expect(diaNoMes(DateTime(2027, 2), 31), DateTime(2027, 2, 28));
      expect(diaNoMes(DateTime(2028, 2), 31), DateTime(2028, 2, 29));
    });
  });
}

// As análises saíam metade em inglês, com valores grandes em "L" (lakh, 100
// mil na Índia): R$ 150.000 aparecia como "1.5L".

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/services/insights_service.dart';

final _hoje = DateTime.now();

Map<String, dynamic> _t(double valor, String tipo, DateTime dia) => {
      'amount': valor,
      'type': tipo,
      'date': dia.toIso8601String(),
      'category': 'Moradia',
      'description': 'Teste',
    };

SavingsGoal _meta(DateTime? prazo) => SavingsGoal(
      id: 'm1',
      userId: 'u1',
      name: 'Viagem',
      targetAmount: 10000,
      savedAmount: 2500,
      emoji: '✈️',
      targetDate: prazo,
      createdAt: _hoje,
    );

List<String> _textos(
  List<Map<String, dynamic>> lancamentos, {
  double orcamento = 0,
  List<SavingsGoal> metas = const [],
}) =>
    [
      for (final i in InsightsService.compute(
        allTransactions: lancamentos,
        monthlyBudget: orcamento,
        sym: r'R$',
        savingsGoals: metas,
      )) ...[i.title, i.body, if (i.stat != null) i.stat!],
    ];

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR', null));

  final mesPassado = DateTime(_hoje.year, _hoje.month - 1, 1, 12);
  final ingles = RegExp(
    r"\b(the|your|you|you've|spent|budget|month|days?|less|over|used|saved|"
    r'funded|spend|spending|left|needed|streak|weekends|was|this|of)\b',
    caseSensitive: false,
  );

  final cenarios = <String, List<String>>{
    'gastando mais que o mês passado e acima da renda': _textos([
      _t(1000, 'income', _hoje),
      _t(3000, 'expense', _hoje),
      _t(100, 'expense', mesPassado),
    ], orcamento: 500, metas: [
      _meta(DateTime(_hoje.year, _hoje.month + 6, 1)),
      _meta(null),
    ]),
    'gastando menos e guardando bem': _textos([
      _t(5000, 'income', _hoje),
      _t(100, 'expense', _hoje),
      _t(3000, 'expense', mesPassado),
    ], orcamento: 50000),
    'guardando pouco': _textos([
      _t(1000, 'income', _hoje),
      _t(900, 'expense', _hoje),
    ]),
    'três dias seguidos': _textos([
      for (var i = 0; i < 3; i++)
        _t(10, 'expense', _hoje.subtract(Duration(days: i))),
    ]),
    'faz tempo que não registra': _textos([
      _t(10, 'income', _hoje.subtract(const Duration(days: 40))),
    ]),
    'sem nada': _textos(const []),
  };

  for (final c in cenarios.entries) {
    test('análises em português: ${c.key}', () {
      expect(c.value, isNotEmpty);
      expect(c.value.where(ingles.hasMatch).toList(), isEmpty);
    });
  }

  test('valores grandes abreviam em mil e mi, com vírgula', () {
    String maior(double v) => _textos([
          _t(v, 'expense', _hoje),
          for (var i = 0; i < 4; i++) _t(1, 'expense', _hoje),
        ]).firstWhere((s) => s.startsWith(r'Maior gasto: R$'));

    expect(maior(1500), r'Maior gasto: R$1,5 mil');
    expect(maior(150000), r'Maior gasto: R$150 mil');
    expect(maior(2000000), r'Maior gasto: R$2 mi');
  });
}

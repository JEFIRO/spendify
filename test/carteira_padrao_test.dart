import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance_models.dart';

void main() {
  AccountModel conta(String nome, AccountKind kind) =>
      AccountModel(id: nome, userId: 'u', name: nome, kind: kind);

  test('a carteira padrão não toma o lugar do banco na conta pré-escolhida', () {
    final contas = carteiraPorUltimo([
      conta('Minha Carteira', AccountKind.cash),
      conta('Nubank', AccountKind.checking),
      conta('Poupança', AccountKind.savings),
    ]);
    expect(contas.map((c) => c.name), ['Nubank', 'Poupança', 'Minha Carteira']);
  });

  test('quem só tem a carteira continua com ela', () {
    final contas = carteiraPorUltimo([conta('Minha Carteira', AccountKind.cash)]);
    expect(contas.single.name, 'Minha Carteira');
  });
}

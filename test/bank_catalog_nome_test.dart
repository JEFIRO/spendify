import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';

void main() {
  String? id(String nome) => BankCatalog.porNome(nome)?.id;

  test('reconhece a instituição pelo nome da conta', () {
    expect(id('Nubank'), 'nubank');
    expect(id('caixa'), BankCatalog.buscar('Caixa Econômica').single.id);
    expect(id('Conta Itaú'), 'itau');
    expect(id('Minha Carteira'), 'carteira');
    expect(id('  BANCO DO BRASIL '), 'banco-do-brasil');
    expect(id('Inter'), BankCatalog.buscar('Banco Inter').single.id);
  });

  test('não adivinha quando o nome só contém o de um banco', () {
    expect(id('Internacional'), isNull);
    expect(id('Reserva do Nubank para viagem'), isNull);
    expect(id('Caixa de Natal'), isNull);
    expect(id('Conta corrente'), isNull);
    expect(id('Banco'), isNull);
    expect(id(''), isNull);
  });

  test('todo banco do catálogo se reconhece pelo próprio nome', () {
    for (final b in BankCatalog.todas) {
      expect(id(b.nome), b.id, reason: b.nome);
    }
  });

  test('todo banco tem logo, e o flutter_svg consegue desenhar a cor dela', () {
    for (final b in BankCatalog.todas) {
      final caminho = b.tileAssetPath ?? b.whiteAssetPath ?? b.assetPath;
      expect(caminho, isNotNull, reason: b.nome);
      final svg = File(caminho!).readAsStringSync();
      // Cor em <style> é ignorada no aparelho e a marca sai preta.
      expect(svg, isNot(contains('<style')), reason: b.nome);
      expect(svg.length, lessThan(100000), reason: b.nome);
    }
  });

  test('quem não tem logo saiu da lista', () {
    expect(BankCatalog.porId('alterbank'), isNull);
    expect(id('Ame Digital'), isNull);
  });
}

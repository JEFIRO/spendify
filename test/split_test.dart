// A divisão de um lançamento em várias categorias.
//
// O que está sendo protegido aqui é uma regra de dinheiro: a soma das partes
// tem de ser o total, nem mais nem menos. Sobrar esconde valor do relatório
// por categoria; passar conta o mesmo dinheiro duas vezes.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/wallet/split.dart';

Categoria _cat(String nome) => Categoria(
      id: nome,
      nome: nome,
      corValor: 0xFF90A4AE,
      tipo: TipoDeCategoria.despesa,
    );

ParteDaDivisao _parte(String nome, int centavos) =>
    ParteDaDivisao(categoria: _cat(nome), centavos: centavos);

void main() {
  group('o quanto falta', () {
    test('sem partes, falta o total inteiro', () {
      expect(restante(30000, []), 30000);
    });

    test('com partes, falta o que sobra', () {
      final partes = [_parte('Mercado', 20000), _parte('Pet', 5000)];
      expect(distribuido(partes), 25000);
      expect(restante(30000, partes), 5000);
    });

    test('passar do total dá restante negativo', () {
      expect(restante(10000, [_parte('Mercado', 12000)]), -2000);
    });
  });

  group('quando a divisão fecha', () {
    test('fecha quando a soma bate exatamente', () {
      final partes = [_parte('Mercado', 20000), _parte('Pet', 10000)];
      expect(divisaoFechada(30000, partes), isTrue);
      expect(oQueFaltaNaDivisao(30000, partes), isNull);
    });

    test('um centavo de diferença não fecha', () {
      final partes = [_parte('Mercado', 20000), _parte('Pet', 9999)];
      expect(divisaoFechada(30000, partes), isFalse);
      expect(oQueFaltaNaDivisao(30000, partes), contains('R\$ 0,01'));
    });

    test('valor zero nunca fecha, mesmo com partes zeradas', () {
      expect(divisaoFechada(0, [_parte('Mercado', 0)]), isFalse);
      expect(oQueFaltaNaDivisao(0, [_parte('Mercado', 0)]),
          'Informe o valor antes de dividir.');
    });

    test('sem nenhuma categoria, não fecha', () {
      expect(divisaoFechada(10000, []), isFalse);
      expect(oQueFaltaNaDivisao(10000, []), 'Adicione ao menos uma categoria.');
    });

    test('o aviso diz quanto falta, em reais', () {
      expect(oQueFaltaNaDivisao(30000, [_parte('Mercado', 25000)]),
          'Faltam R\$ 50,00 para fechar.');
    });

    test('o aviso diz quanto passou', () {
      expect(oQueFaltaNaDivisao(10000, [_parte('Mercado', 13250)]),
          'Passou R\$ 32,50 do valor.');
    });
  });

  group('jogar o resto numa parte', () {
    test('a parte escolhida absorve o que falta', () {
      final partes = [_parte('Mercado', 20000), _parte('Pet', 0)];
      final fechado = fecharNaParte(30000, partes, 1);
      expect(fechado[1].centavos, 10000);
      expect(divisaoFechada(30000, fechado), isTrue);
    });

    test('se as outras já passaram do total, a parte vai a zero', () {
      final partes = [_parte('Mercado', 40000), _parte('Pet', 5000)];
      final fechado = fecharNaParte(30000, partes, 1);
      expect(fechado[1].centavos, 0);
    });

    test('um índice que não existe não mexe em nada', () {
      final partes = [_parte('Mercado', 20000)];
      expect(fecharNaParte(30000, partes, 7), same(partes));
    });

    test('fechar numa parte não mexe no valor das outras', () {
      final partes = [
        _parte('Mercado', 20000),
        _parte('Pet', 3000),
        _parte('Limpeza', 0),
      ];
      final fechado = fecharNaParte(30000, partes, 2);
      expect(fechado[0].centavos, 20000);
      expect(fechado[1].centavos, 3000);
      expect(fechado[2].centavos, 7000);
    });
  });

  group('desligar a divisão', () {
    test('volta para a primeira parte, não para a maior', () {
      final partes = [_parte('Mercado', 5000), _parte('Pet', 25000)];
      expect(aoDesligarDivisao(partes)!.categoria.nome, 'Mercado');
    });

    test('sem partes, não há para onde voltar', () {
      expect(aoDesligarDivisao([]), isNull);
    });
  });
}

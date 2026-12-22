// As categorias do cliente: o catálogo de ícones, a busca e os nomes.

import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance/category_seed.dart';
import 'package:spendify/view/shared/icon_catalog.dart';

void main() {
  group('o ícone é guardado pelo nome', () {
    test('um nome do catálogo devolve o desenho dele', () {
      expect(iconePeloNome('fork_knife'), PhosphorIconsLight.forkKnife);
    });

    test('um nome que não existe cai no padrão, sem quebrar', () {
      // Uma categoria antiga, com um ícone que saiu do catálogo, tem de
      // continuar aparecendo — com o desenho genérico, não com um erro.
      expect(iconePeloNome('icone_que_nunca_existiu'),
          PhosphorIconsLight.shapes);
      expect(iconePeloNome(null), PhosphorIconsLight.shapes);
    });

    test('nenhum nome do catálogo se repete', () {
      final nomes = todosOsIcones.map((i) => i.nome).toList();
      expect(nomes.toSet().length, nomes.length);
    });
  });

  group('busca de ícones', () {
    test('acha pelo apelido em português', () {
      final achados = buscarIcones('gasolina');
      final nomes = [
        for (final s in achados)
          for (final i in s.icones) i.nome,
      ];
      expect(nomes, contains('gas_pump'));
    });

    test('ignora acento', () {
      expect(buscarIcones('educacao'), isNotEmpty);
      expect(buscarIcones('EDUCAÇÃO'), isNotEmpty);
    });

    test('acha "carro" e traz o carro', () {
      final nomes = [
        for (final s in buscarIcones('carro'))
          for (final i in s.icones) i.nome,
      ];
      expect(nomes, contains('car'));
    });

    test('busca vazia devolve o catálogo inteiro', () {
      expect(buscarIcones('   ').length, catalogoDeIcones.length);
    });

    test('busca sem resultado devolve lista vazia, não o catálogo', () {
      expect(buscarIcones('zzzzqqq'), isEmpty);
    });

    test('as seções que sobram só trazem os ícones que casaram', () {
      for (final s in buscarIcones('carro')) {
        expect(s.icones, isNotEmpty);
      }
    });
  });

  group('nome repetido', () {
    test('mesmo nome, caixa diferente, é repetido', () {
      expect(nomeRepetido('mercado', ['Mercado', 'Lazer']), isTrue);
    });

    test('acento não disfarça a repetição', () {
      expect(nomeRepetido('Alimentacao', ['Alimentação']), isTrue);
    });

    test('nome novo não é repetido', () {
      expect(nomeRepetido('Pilates', ['Mercado', 'Lazer']), isFalse);
    });

    test('nome vazio não acusa repetição', () {
      expect(nomeRepetido('   ', ['Mercado']), isFalse);
    });
  });

  group('a semente', () {
    test('"Outros" vem primeiro nos dois tipos', () {
      // É o destino de quem não quer escolher: deixá-lo no fim obrigaria a
      // rolar a lista inteira para não categorizar nada.
      expect(categoriasIniciais(TipoDeCategoria.despesa).first.ehOutros,
          isTrue);
      expect(categoriasIniciais(TipoDeCategoria.receita).first.ehOutros,
          isTrue);
    });

    test('toda categoria nasce com ao menos uma subcategoria', () {
      for (final t in TipoDeCategoria.values) {
        for (final c in categoriasIniciais(t)) {
          expect(c.subcategorias, isNotEmpty, reason: c.nome);
        }
      }
    });

    test('todo ícone da semente existe no catálogo', () {
      final doCatalogo = todosOsIcones.map((i) => i.nome).toSet();
      for (final t in TipoDeCategoria.values) {
        for (final c in categoriasIniciais(t)) {
          expect(doCatalogo, contains(c.iconeNome), reason: c.nome);
        }
      }
    });

    test('nenhum nome se repete dentro do mesmo tipo', () {
      for (final t in TipoDeCategoria.values) {
        final nomes = categoriasIniciais(t).map((c) => c.nome).toList();
        expect(nomes.toSet().length, nomes.length);
      }
    });

    test('toda categoria nasce contando no Resumo', () {
      for (final c in categoriasIniciais(TipoDeCategoria.despesa)) {
        expect(c.mostrarNoResumo, isTrue);
      }
    });
  });

  group('subcategoria', () {
    test('sem cor própria, herda a da mãe', () {
      final mae = Categoria(
          nome: 'Mercado', corValor: 0xFF4DD0E1, tipo: TipoDeCategoria.despesa);
      const filha = Subcategoria(categoriaId: 'x', nome: 'Açougue');
      expect(filha.corCom(mae).toARGB32(), 0xFF4DD0E1);
    });

    test('com cor própria, usa a dela', () {
      final mae = Categoria(
          nome: 'Mercado', corValor: 0xFF4DD0E1, tipo: TipoDeCategoria.despesa);
      const filha = Subcategoria(
          categoriaId: 'x', nome: 'Açougue', corValor: 0xFFE57373);
      expect(filha.corCom(mae).toARGB32(), 0xFFE57373);
    });
  });

  group('o rótulo do Resumo acompanha o tipo', () {
    test('despesa fala de despesas', () {
      expect(TipoDeCategoria.despesa.rotuloDoResumo,
          'Considerar em Despesas por Categoria');
    });

    test('receita fala de receitas', () {
      expect(TipoDeCategoria.receita.rotuloDoResumo,
          'Considerar em Receitas por Categoria');
    });
  });

  group('ida e volta do banco', () {
    test('o que sai é o que volta', () {
      final c = Categoria(
        nome: 'Pilates',
        corValor: 0xFF81C995,
        iconeNome: 'barbell',
        tipo: TipoDeCategoria.despesa,
        mostrarNoResumo: false,
        ordem: 3,
      );
      final volta = Categoria.fromJson({...c.toJson(), 'id': 'abc'});
      expect(volta.nome, 'Pilates');
      expect(volta.corValor, 0xFF81C995);
      expect(volta.iconeNome, 'barbell');
      expect(volta.tipo, TipoDeCategoria.despesa);
      expect(volta.mostrarNoResumo, isFalse);
      expect(volta.ordem, 3);
    });

    test('uma linha sem ícone nem cor não quebra', () {
      final c = Categoria.fromJson({'name': 'Antiga', 'type': 'expense'});
      expect(c.iconeNome, iconePadrao);
      expect(c.cor, isNotNull);
    });

    test('o nome vai para o banco sem espaço sobrando', () {
      final c = Categoria(
          nome: '  Pet  ', corValor: 0, tipo: TipoDeCategoria.despesa);
      expect(c.toJson()['name'], 'Pet');
    });
  });
}

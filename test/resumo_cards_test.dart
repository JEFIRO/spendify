// As regras dos cards do Resumo, afirmadas sem subir widget nenhum.
//
// Os casos vêm do enunciado: mês sem dados, mês só com pendentes, mês com uma
// categoria e mês com várias; economia de 0%, de 60% e no vermelho; e a rosca
// que precisa somar exatamente 100%.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/monthly/resumo_cards.dart';
import 'package:spendify/view/home/components/category_trend_sheet.dart';

final _mes = DateTime(2026, 9);

Transaction _t(
  String id,
  double valor, {
  int dia = 10,
  int hora = 9,
  int minuto = 0,
  String categoria = 'Mercado',
  bool pendente = false,
  bool economia = true,
  bool transferencia = false,
  List<String> marcadores = const [],
  int mes = 9,
  int ano = 2026,
}) =>
    Transaction(
      id: id,
      data: DateTime(ano, mes, dia, hora, minuto),
      valor: valor,
      descricao: 'Lançamento $id',
      categoria: categoria,
      pendente: pendente,
      ehTransferencia: transferencia,
      consideraNaEconomia: economia,
      marcadores: marcadores,
    );

Categoria _c(String nome, {bool noResumo = true, int cor = 0xFF8552FF}) =>
    Categoria(
      id: nome,
      nome: nome,
      corValor: cor,
      tipo: TipoDeCategoria.despesa,
      mostrarNoResumo: noResumo,
    );

void main() {
  // ───────────────────────────────────────────────────────────────────────────
  group('Economia mensal', () {
    test('mês sem dados fica em 0% e R\$ 0,00', () {
      final e = computeEconomia(const [], _mes);
      expect(e.vazio, isTrue);
      expect(e.receitas, 0);
      expect(e.despesas, 0);
      expect(e.economizado, 0);
      expect(e.percentual, 0);
    });

    test('receitas 1000 e despesas 400 dão 60% e R\$ 600,00', () {
      final e = computeEconomia([
        _t('r', 1000, categoria: 'Salário'),
        _t('d', -400),
      ], _mes);

      expect(e.receitas, 1000);
      expect(e.despesas, 400);
      expect(e.economizado, 600);
      expect(e.percentual, 60);
      expect(e.fracao, closeTo(0.6, 1e-9));
    });

    test('sem receita o percentual é 0, mesmo com despesa', () {
      final e = computeEconomia([_t('d', -250)], _mes);
      expect(e.receitas, 0);
      expect(e.percentual, 0);
      expect(e.economizado, -250);
    });

    test('despesas acima das receitas: 0% e economizado negativo', () {
      final e = computeEconomia([
        _t('r', 500, categoria: 'Salário'),
        _t('d', -900),
      ], _mes);

      expect(e.percentual, 0, reason: 'o arco é limitado a 0–100%');
      expect(e.economizado, -400, reason: 'o valor continua dizendo a verdade');
    });

    test('só as marcadas com "Considerar na economia" entram', () {
      final e = computeEconomia([
        _t('r', 1000, categoria: 'Salário'),
        _t('fora', -400, economia: false),
        _t('dentro', -100),
      ], _mes);

      expect(e.despesas, 100);
      expect(e.percentual, 90);
    });

    test('transferência fica de fora', () {
      final e = computeEconomia([
        _t('r', 1000, categoria: 'Salário'),
        _t('transf', -300, transferencia: true),
      ], _mes);
      expect(e.despesas, 0);
      expect(e.percentual, 100);
    });

    test('mês só com pendentes: zerado por padrão, somado com "Incluir '
        'previstas"', () {
      final txs = [
        _t('r', 1000, categoria: 'Salário', pendente: true),
        _t('d', -400, pendente: true),
      ];

      final so = computeEconomia(txs, _mes);
      expect(so.vazio, isTrue);
      expect(so.percentual, 0);

      final com = computeEconomia(txs, _mes, incluirPrevistas: true);
      expect(com.receitas, 1000);
      expect(com.despesas, 400);
      expect(com.percentual, 60);
    });

    test('nada de outro mês entra', () {
      final e = computeEconomia([
        _t('r', 1000, categoria: 'Salário'),
        _t('agosto', -500, mes: 8),
        _t('outubro', -700, mes: 10),
      ], _mes);
      expect(e.despesas, 0);
    });

    test('a lista do chevron traz só o lado pedido, do mais recente ao mais '
        'antigo', () {
      final txs = [
        _t('velha', -10, dia: 2),
        _t('nova', -20, dia: 20),
        _t('receita', 30, categoria: 'Salário'),
        _t('ignorada', -40, economia: false),
      ];

      final despesas = transacoesDaEconomia(txs, _mes, receitas: false);
      expect(despesas.map((t) => t.id), ['nova', 'velha']);

      final receitas = transacoesDaEconomia(txs, _mes, receitas: true);
      expect(receitas.map((t) => t.id), ['receita']);
    });
  });

  // ───────────────────────────────────────────────────────────────────────────
  group('Últimas despesas', () {
    test('mês sem despesas devolve lista vazia', () {
      expect(ultimasDespesas(const [], _mes), isEmpty);
      expect(
        ultimasDespesas([_t('r', 500, categoria: 'Salário')], _mes),
        isEmpty,
      );
    });

    test('só as do mês selecionado, da mais recente para a mais antiga', () {
      final lista = ultimasDespesas([
        _t('a', -10, dia: 3),
        _t('b', -20, dia: 22, hora: 9, minuto: 17),
        _t('c', -30, dia: 22, hora: 18),
        _t('agosto', -40, dia: 28, mes: 8),
        _t('outubro', -50, dia: 1, mes: 10),
      ], _mes);

      expect(lista.map((t) => t.id), ['c', 'b', 'a']);
    });

    test('no máximo cinco', () {
      final lista = ultimasDespesas([
        for (var i = 1; i <= 9; i++) _t('t$i', -i.toDouble(), dia: i),
      ], _mes);

      expect(lista.length, 5);
      expect(lista.first.id, 't9');
      expect(lista.last.id, 't5');
    });

    test('pendente do mês entra; transferência não', () {
      final lista = ultimasDespesas([
        _t('pendente', -10, dia: 20, pendente: true),
        _t('transf', -20, dia: 21, transferencia: true),
      ], _mes);
      expect(lista.map((t) => t.id), ['pendente']);
    });
  });

  // ───────────────────────────────────────────────────────────────────────────
  group('Despesas por categoria', () {
    final categorias = [
      _c('Mercado', cor: 0xFF22C55E),
      _c('Transporte', cor: 0xFF8B5CF6),
      _c('Lazer', cor: 0xFF14B8A6),
      _c('Saúde', noResumo: false),
    ];

    test('mês sem despesas fica vazio', () {
      final d = computeDespesasPorCategoria(const [], _mes, categorias);
      expect(d.vazia, isTrue);
      expect(d.total, 0);
    });

    test('mês com uma categoria: 100% numa fatia só', () {
      final d = computeDespesasPorCategoria(
        [_t('a', -169)],
        _mes,
        categorias,
      );

      expect(d.fatias.length, 1);
      expect(d.total, 169);
      expect(d.fatias.single.nome, 'Mercado');
      expect(d.fatias.single.percentual, 100);
      expect(d.fatias.single.cor.toARGB32(), 0xFF22C55E);
    });

    test('mês com várias: ordenadas do maior para o menor', () {
      final d = computeDespesasPorCategoria([
        _t('a', -30, categoria: 'Lazer'),
        _t('b', -100, categoria: 'Mercado'),
        _t('c', -50, categoria: 'Transporte'),
      ], _mes, categorias);

      expect(d.fatias.map((f) => f.nome), ['Mercado', 'Transporte', 'Lazer']);
      expect(d.total, 180);
    });

    test('os percentuais somam exatamente 100', () {
      // Três partes iguais: o arredondamento ingênuo daria 33+33+33 = 99.
      final d = computeDespesasPorCategoria([
        _t('a', -100, categoria: 'Mercado'),
        _t('b', -100, categoria: 'Transporte'),
        _t('c', -100, categoria: 'Lazer'),
      ], _mes, categorias);

      expect(d.fatias.fold<int>(0, (a, f) => a + f.percentual), 100);
    });

    test('os percentuais somam 100 também numa divisão difícil', () {
      final d = computeDespesasPorCategoria([
        _t('a', -0.01, categoria: 'Mercado'),
        _t('b', -333.33, categoria: 'Transporte'),
        _t('c', -666.66, categoria: 'Lazer'),
      ], _mes, categorias);

      expect(d.fatias.fold<int>(0, (a, f) => a + f.percentual), 100);
    });

    test('categoria com a opção desligada fica de fora', () {
      final d = computeDespesasPorCategoria([
        _t('a', -100, categoria: 'Mercado'),
        _t('fora', -900, categoria: 'Saúde'),
      ], _mes, categorias);

      expect(d.fatias.map((f) => f.nome), ['Mercado']);
      expect(d.total, 100, reason: 'o total é o do gráfico, não o do mês');
    });

    test('categoria sem despesa no mês não vira fatia de zero', () {
      final d = computeDespesasPorCategoria(
        [_t('a', -100, categoria: 'Mercado')],
        _mes,
        categorias,
      );
      expect(d.fatias.length, 1);
    });

    test('fatia abaixo de 5% não ganha pílula', () {
      final d = computeDespesasPorCategoria([
        _t('grande', -970, categoria: 'Mercado'),
        _t('pequena', -30, categoria: 'Lazer'),
      ], _mes, categorias);

      final pequena = d.fatias.firstWhere((f) => f.nome == 'Lazer');
      final grande = d.fatias.firstWhere((f) => f.nome == 'Mercado');

      expect(pequena.fracao, closeTo(0.03, 1e-9));
      expect(pequena.cabePilula, isFalse);
      expect(grande.cabePilula, isTrue);
      expect(grande.percentual, 97);
    });

    test('efetivadas e pendentes entram juntas; transferência não', () {
      final d = computeDespesasPorCategoria([
        _t('ef', -100, categoria: 'Mercado'),
        _t('pend', -50, categoria: 'Mercado', pendente: true),
        _t('transf', -900, categoria: 'Mercado', transferencia: true),
      ], _mes, categorias);

      expect(d.total, 150);
    });

    test('nada de outro mês entra', () {
      final d = computeDespesasPorCategoria([
        _t('setembro', -100, categoria: 'Mercado'),
        _t('agosto', -500, categoria: 'Mercado', mes: 8),
      ], _mes, categorias);
      expect(d.total, 100);
    });

    test('o nome compara sem caixa e sem espaço de sobra', () {
      final d = computeDespesasPorCategoria(
        [_t('a', -100, categoria: ' mercado ')],
        _mes,
        categorias,
      );
      expect(d.fatias.single.nome, 'Mercado',
          reason: 'o rótulo é o da categoria cadastrada, não o do lançamento');
    });

    test('despesa de categoria não cadastrada continua entrando', () {
      // O aparelho mostrou o caso: "Aluguel" não existe como categoria de
      // despesa (só "Aluguéis", de receita), e a despesa de R$ 800 sumia da
      // rosca. O total ficava R$ 1.100 contra R$ 1.900 na Visão geral.
      final d = computeDespesasPorCategoria([
        _t('a', -100, categoria: 'Mercado'),
        _t('solta', -800, categoria: 'Aluguel'),
      ], _mes, categorias);

      expect(d.total, 900);
      expect(d.fatias.map((f) => f.nome), ['Aluguel', 'Mercado']);
    });

    test('duas categorias não cadastradas não ganham a mesma cor', () {
      // Na rosca do aparelho, "Aluguel" e "Internet" saíram no mesmo cinza e
      // viraram duas fatias indistinguíveis.
      final d = computeDespesasPorCategoria([
        _t('a', -800, categoria: 'Aluguel'),
        _t('b', -100, categoria: 'Internet'),
      ], _mes, categorias);

      expect(d.fatias.length, 2);
      expect(d.fatias[0].cor, isNot(d.fatias[1].cor));
    });

    test('a cor de uma categoria não cadastrada não muda entre chamadas', () {
      final um = computeDespesasPorCategoria(
          [_t('a', -100, categoria: 'Internet')], _mes, categorias);
      final dois = computeDespesasPorCategoria(
          [_t('a', -100, categoria: ' internet ')], _mes, categorias);
      expect(um.fatias.single.cor, dois.fatias.single.cor);
    });

    test('sem lista de categorias a rosca ainda desenha o mês', () {
      // É o modo de recuo: a leitura das categorias falhou, e a rosca vazia
      // faria parecer que o mês não teve gasto nenhum.
      final d = computeDespesasPorCategoria(
        [_t('a', -100, categoria: 'Mercado')],
        _mes,
        const [],
      );
      expect(d.fatias.single.nome, 'Mercado');
      expect(d.total, 100);
    });
  });

  // ───────────────────────────────────────────────────────────────────────────
  group('Tendência da categoria', () {
    test('seis meses, inclusive os que não tiveram gasto', () {
      final serie = serieDaCategoria(
        [
          (data: DateTime(2026, 9, 10), valor: -100, categoria: 'Mercado'),
          (data: DateTime(2026, 7, 3), valor: -40, categoria: 'Mercado'),
          (data: DateTime(2026, 7, 9), valor: -60, categoria: 'Mercado'),
          (data: DateTime(2026, 7, 9), valor: -500, categoria: 'Lazer'),
          (data: DateTime(2026, 2, 1), valor: -999, categoria: 'Mercado'),
        ],
        'Mercado',
        DateTime(2026, 9, 22),
      );

      expect(serie.length, 6);
      expect(serie.first.mes, DateTime(2026, 4));
      expect(serie.last.mes, DateTime(2026, 9));
      expect(serie.map((p) => p.total), [0, 0, 0, 100, 0, 100]);
    });
  });
}

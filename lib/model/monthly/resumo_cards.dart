// As contas dos quatro cards do Resumo: Economia mensal, Últimas despesas e
// Despesas por categoria. (O card "Contas" já tinha a sua função pura em
// `account_month.dart` — `computeAccountsMonth` — e esta não a duplica.)
//
// Funções puras, fora do build: o mesmo mês entra, os mesmos números saem, e o
// teste afirma a regra sem subir widget nenhum
// (test/resumo_cards_test.dart).
//
// Duas regras mandam aqui, e valem nas três:
//   * o mês é o do cabeçalho, nunca `DateTime.now()`. Quem chama passa `mes`,
//     e nada que esteja fora dele entra na conta;
//   * transferência não é receita nem despesa (regra nº 2 do PRODUCT.md): ela
//     só move o dinheiro de lugar, e por isso fica de fora das três.

import 'dart:ui' show Color;

import 'package:flutter/painting.dart' show HSLColor;

import 'package:flutter/widgets.dart' show IconData;
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

bool _doMes(Transaction t, DateTime mes) =>
    t.data.year == mes.year && t.data.month == mes.month;

// ─────────────────────────────────────────────────────────────────────────────
// Economia mensal
// ─────────────────────────────────────────────────────────────────────────────

/// O que o mês guardou, pelas movimentações que o cliente marcou com
/// "Considerar na economia mensal".
class EconomiaDoMes {
  /// Receitas consideradas no mês.
  final double receitas;

  /// Despesas consideradas, em módulo.
  final double despesas;

  /// Quantas linhas entraram — é o que distingue "mês sem nada marcado" de
  /// "mês que fechou no zero".
  final int registros;

  const EconomiaDoMes({
    required this.receitas,
    required this.despesas,
    required this.registros,
  });

  static const vazia = EconomiaDoMes(receitas: 0, despesas: 0, registros: 0);

  /// Receitas menos despesas consideradas. Negativo quando o mês gastou mais
  /// do que entrou — e aí o card fala em coral, não em verde.
  double get economizado => receitas - despesas;

  /// A fração do arco, de 0 a 1.
  ///
  /// Sem receita não há de que economizar: o arco fica em 0 em vez de dividir
  /// por zero ou mostrar 100% por um mês que só teve gasto. Despesa maior que
  /// a receita também é 0 — o limite é o próprio enunciado, 0 a 100%.
  double get fracao {
    if (receitas <= 0) return 0;
    final f = economizado / receitas;
    return f.isNaN ? 0 : f.clamp(0.0, 1.0);
  }

  /// "60%" — o número que vai no centro do arco.
  int get percentual => (fracao * 100).round();

  bool get vazio => registros == 0;
}

/// A economia de `mes`.
///
/// `incluirPrevistas` é a opção do menu do card: desligada (o padrão), só o
/// que já foi efetivado conta; ligada, as pendentes do mês entram junto.
EconomiaDoMes computeEconomia(
  List<Transaction> txs,
  DateTime mes, {
  bool incluirPrevistas = false,
}) {
  var receitas = 0.0;
  var despesas = 0.0;
  var registros = 0;

  for (final t in txs) {
    if (t.ehTransferencia) continue;
    if (!t.consideraNaEconomia) continue;
    if (t.pendente && !incluirPrevistas) continue;
    if (!_doMes(t, mes)) continue;

    registros++;
    if (t.valor > 0) {
      receitas += t.valor;
    } else {
      despesas += -t.valor;
    }
  }

  return EconomiaDoMes(
    receitas: receitas,
    despesas: despesas,
    registros: registros,
  );
}

/// As linhas que a economia do mês considerou, da mais recente para a mais
/// antiga — é o que cada chevron do card abre.
List<Transaction> transacoesDaEconomia(
  List<Transaction> txs,
  DateTime mes, {
  required bool receitas,
  bool incluirPrevistas = false,
}) {
  final lista = txs
      .where((t) =>
          !t.ehTransferencia &&
          t.consideraNaEconomia &&
          (incluirPrevistas || !t.pendente) &&
          _doMes(t, mes) &&
          (receitas ? t.valor > 0 : t.valor < 0))
      .toList()
    ..sort((a, b) => b.data.compareTo(a.data));
  return lista;
}

// ─────────────────────────────────────────────────────────────────────────────
// Últimas despesas
// ─────────────────────────────────────────────────────────────────────────────

/// As despesas mais recentes do mês selecionado, da mais nova para a mais
/// velha. Nada de fora do mês entra — nem o começo do mês seguinte, nem o fim
/// do anterior.
///
/// Pendente entra: ela é uma despesa do mês, e esconder a conta de luz que
/// vence amanhã faria a lista mentir sobre o que o mês tem.
List<Transaction> ultimasDespesas(
  List<Transaction> txs,
  DateTime mes, {
  int limite = 5,
}) {
  final lista = txs
      .where((t) => !t.ehTransferencia && t.valor < 0 && _doMes(t, mes))
      .toList()
    ..sort((a, b) => b.data.compareTo(a.data));
  return lista.length <= limite ? lista : lista.sublist(0, limite);
}

// ─────────────────────────────────────────────────────────────────────────────
// Despesas por categoria
// ─────────────────────────────────────────────────────────────────────────────

/// Uma fatia da rosca: a categoria, o quanto ela levou e a fração do total.
class FatiaDeCategoria {
  final String nome;
  final Color cor;
  final IconData icone;

  /// Em módulo.
  final double valor;

  /// De 0 a 1.
  final double fracao;

  /// O percentual já arredondado de forma que as fatias somem exatamente 100
  /// (ver `_distribuirPercentuais`).
  final int percentual;

  const FatiaDeCategoria({
    required this.nome,
    required this.cor,
    required this.icone,
    required this.valor,
    required this.fracao,
    required this.percentual,
  });

  /// A pílula só aparece na fatia que tem onde caber. Abaixo disso o número
  /// ficaria por cima da fatia vizinha.
  bool get cabePilula => fracao >= 0.05;
}

class DespesasPorCategoria {
  /// Do maior para o menor.
  final List<FatiaDeCategoria> fatias;
  final double total;

  const DespesasPorCategoria({required this.fatias, required this.total});

  static const vazio = DespesasPorCategoria(fatias: [], total: 0);

  bool get vazia => fatias.isEmpty;
}

/// Soma as despesas de `mes` por categoria.
///
/// `categorias` é a lista do cliente: ela diz a cor, o ícone e — pelo
/// `mostrarNoResumo` — quem entra na rosca. Categoria desmarcada fica de fora
/// do gráfico sem sair dos totais do mês, que é exatamente o que a opção
/// promete. Categoria sem despesa no mês não vira fatia de valor zero.
///
/// Efetivadas e pendentes entram juntas: a rosca mostra o desenho do mês, e
/// metade dele costuma ainda estar por vencer.
///
/// `corDeFallback` entra quando a lista de categorias não pôde ser carregada
/// (sem sessão, ou a consulta falhou): aí a rosca continua desenhando o mês
/// com todas as categorias em vez de aparecer vazia por um erro de rede.
/// Cor de uma categoria que não está cadastrada, derivada do próprio nome.
///
/// Antes todas caíam num cinza só. No aparelho isso deu duas fatias de cinza
/// idêntico na mesma rosca ("Aluguel" e "Internet"), impossíveis de separar.
/// O matiz vem do nome, então a mesma categoria tem sempre a mesma cor, mês
/// após mês; saturação e claridade são contidas para ler no tema claro e no
/// escuro sem brigar com as cores escolhidas pelo usuário.
Color corDeCategoriaSolta(String nome) {
  var h = 0;
  for (final u in _chave(nome).codeUnits) {
    h = (h * 31 + u) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (h % 360).toDouble(), 0.42, 0.56).toColor();
}

DespesasPorCategoria computeDespesasPorCategoria(
  List<Transaction> txs,
  DateTime mes,
  List<Categoria> categorias, {
  Color Function(String nome)? corDeFallback,
}) {
  final porNome = <String, Categoria>{
    for (final c in categorias) _chave(c.nome): c,
  };
  final somas = <String, double>{};
  final rotulos = <String, String>{};

  for (final t in txs) {
    if (t.ehTransferencia) continue;
    if (t.valor >= 0) continue;
    if (!_doMes(t, mes)) continue;

    final chave = _chave(t.categoria);
    final categoria = porNome[chave];
    // Uma despesa cuja categoria não está cadastrada (apagada, de outro tipo,
    // ou escrita à mão no lançamento) continua entrando. Descartá-la fazia o
    // total da rosca divergir do total de despesas do mês, que a mesma tela
    // mostra poucos centímetros acima: no aparelho, R$ 1.100,00 na rosca
    // contra R$ 1.900,00 na Visão geral, sem nada explicando a diferença.
    // Só sai quem está cadastrado com a opção desligada.
    if (categoria != null && !categoria.mostrarNoResumo) continue;

    somas[chave] = (somas[chave] ?? 0) + -t.valor;
    rotulos[chave] = categoria?.nome ?? t.categoria;
  }

  if (somas.isEmpty) return DespesasPorCategoria.vazio;

  final total = somas.values.fold<double>(0, (a, b) => a + b);
  final chaves = somas.keys.toList()
    ..sort((a, b) {
      final porValor = somas[b]!.compareTo(somas[a]!);
      // Empate resolvido pelo nome: sem isto, duas categorias de mesmo valor
      // trocariam de lugar a cada rebuild.
      return porValor != 0 ? porValor : rotulos[a]!.compareTo(rotulos[b]!);
    });

  final percentuais = _distribuirPercentuais(
    [for (final k in chaves) somas[k]! / total],
  );

  return DespesasPorCategoria(
    total: total,
    fatias: [
      for (var i = 0; i < chaves.length; i++)
        () {
          final k = chaves[i];
          final nome = rotulos[k]!;
          final c = porNome[k];
          return FatiaDeCategoria(
            nome: nome,
            cor: c?.cor ?? corDeFallback?.call(nome) ?? corDeCategoriaSolta(nome),
            icone: c?.icone ?? iconeDaCategoria(nome),
            valor: somas[k]!,
            fracao: somas[k]! / total,
            percentual: percentuais[i],
          );
        }(),
    ],
  );
}

/// Arredonda as frações para inteiros que somam exatamente 100.
///
/// O arredondamento ingênuo não soma: 1/3 três vezes dá 33+33+33 = 99, e a
/// rosca passaria a afirmar que falta 1% do mês. Este é o método do maior
/// resto — as sobras vão para quem tem a maior parte decimal, na ordem.
List<int> _distribuirPercentuais(List<double> fracoes) {
  if (fracoes.isEmpty) return const [];

  final base = [for (final f in fracoes) (f * 100).floor()];
  var falta = 100 - base.fold<int>(0, (a, b) => a + b);

  final indices = List.generate(fracoes.length, (i) => i)
    ..sort((a, b) {
      final resto =
          ((fracoes[b] * 100) - (fracoes[b] * 100).floor()).compareTo(
        (fracoes[a] * 100) - (fracoes[a] * 100).floor(),
      );
      return resto != 0 ? resto : a.compareTo(b);
    });

  for (var i = 0; falta > 0 && i < indices.length; i++, falta--) {
    base[indices[i]]++;
  }
  return base;
}

/// Compara nome de categoria ignorando caixa e espaço de sobra: o lançamento
/// guarda o nome, não um id, e "Alimentação " não é uma categoria nova.
String _chave(String nome) => nome.trim().toLowerCase();

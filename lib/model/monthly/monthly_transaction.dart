// Modelo das transações que alimentam o cabeçalho mensal e o gráfico de saldo.
//
// `valor` é assinado: negativo é gasto, positivo é receita. Guardar o sinal no
// próprio valor (em vez de um enum de tipo) deixa o saldo corrente ser uma
// soma simples, que é exatamente o que o gráfico precisa.

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

@immutable
class Transaction {
  final String id;
  final DateTime data;
  final double valor;
  final String descricao;
  final String categoria;

  /// Lançamento previsto que ainda não aconteceu. Entra no "Previsto", não no
  /// "Saldo final", e fica fora da linha do gráfico. O enunciado do modelo não
  /// previa este campo, mas sem ele não há como calcular o Previsto do mês.
  final bool pendente;

  /// Move saldo de conta. Falso para compra no cartão de crédito: ela é
  /// despesa na data da compra e entra na fatura, mas o dinheiro só sai da
  /// conta quando a fatura é paga. A view `user_balances` usa exatamente esta
  /// regra, então o gráfico precisa usar a mesma — senão o "Saldo final" do
  /// cabeçalho não bate com o saldo que o resto do app mostra.
  final bool afetaSaldoDeConta;

  /// Compra em cartao (`card_id` preenchido). Nao da para deduzir isso da falta
  /// de conta: uma conta fixa confirmada sem conta tambem nao tem
  /// `account_id`, e nem por isso passou no cartao.
  final bool noCartao;

  /// Transferencia entre contas (pagamento de fatura e aporte em meta
  /// incluidos). Nao e receita nem despesa: so move o dinheiro de lugar, e por
  /// isso fica fora dos totais do mes. E a regra n.2 do PRODUCT.md.
  final bool ehTransferencia;

  /// Conta afetada, quando existe. Null em compra no cartão — é o mesmo
  /// `account_id` que `afetaSaldoDeConta` consulta. Sem ele não há como
  /// calcular o mês de UMA conta: `computeAccountMonth` filtra por aqui.
  final String? contaId;

  /// O "Considerar na economia mensal?" da tela de detalhes
  /// (`count_in_savings`, 0022_settlement.sql). Nasce ligado: o normal é a
  /// movimentação contar. Só o card "Economia mensal" olha para ele — os
  /// totais do mês e o saldo das contas seguem contando tudo.
  final bool consideraNaEconomia;

  /// Marcadores do cliente (`tags`, 0021_entry_details.sql), inclusive as
  /// #hashtags que ele escreveu nas observações. Vazio é o caso comum, e é
  /// por isso que o card "Últimas despesas" não inventa hashtag a partir da
  /// descrição: sem marcador, o subtítulo mostra só a conta.
  final List<String> marcadores;

  const Transaction({
    required this.id,
    required this.data,
    required this.valor,
    required this.descricao,
    required this.categoria,
    this.pendente = false,
    this.afetaSaldoDeConta = true,
    this.noCartao = false,
    this.ehTransferencia = false,
    this.contaId,
    this.consideraNaEconomia = true,
    this.marcadores = const [],
  });

  bool get isGasto => valor < 0;

  /// Entra na linha do gráfico: já aconteceu e mexeu em saldo de conta.
  bool get entraNaLinha => !pendente && afetaSaldoDeConta;

  /// Reler o mês e achar tudo igual não pode redesenhar a tela.
  @override
  bool operator ==(Object other) =>
      other is Transaction &&
      other.id == id &&
      other.data == data &&
      other.valor == valor &&
      other.descricao == descricao &&
      other.categoria == categoria &&
      other.pendente == pendente &&
      other.afetaSaldoDeConta == afetaSaldoDeConta &&
      other.noCartao == noCartao &&
      other.ehTransferencia == ehTransferencia &&
      other.contaId == contaId &&
      other.consideraNaEconomia == consideraNaEconomia &&
      listEquals(other.marcadores, marcadores);

  @override
  int get hashCode => Object.hash(id, data, valor, pendente);

  /// A primeira hashtag, quando há. O card mostra uma só: duas já disputam
  /// espaço com a data, e a lista vira um amontoado.
  String? get primeiroMarcador =>
      marcadores.isEmpty ? null : marcadores.first.trim();
}

/// Ícone por categoria. Mapa explícito com recuo, para uma categoria nova não
/// aparecer sem ícone nenhum.
IconData iconeDaCategoria(String categoria) => switch (categoria) {
      'Mercado' => PhosphorIconsLight.shoppingCart,
      'Transporte' => PhosphorIconsLight.bus,
      'Moradia' => PhosphorIconsLight.house,
      'Alimentação' => PhosphorIconsLight.forkKnife,
      'Saúde' => PhosphorIconsLight.heartbeat,
      'Lazer' => PhosphorIconsLight.filmSlate,
      'Educação' => PhosphorIconsLight.graduationCap,
      'Assinaturas' => PhosphorIconsLight.repeat,
      'Salário' => PhosphorIconsLight.briefcase,
      'Freelance' => PhosphorIconsLight.laptop,
      'Investimento' => PhosphorIconsLight.chartLineUp,
      _ => PhosphorIconsLight.receipt,
    };

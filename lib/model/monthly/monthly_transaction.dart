// Modelo das transações que alimentam o cabeçalho mensal e o gráfico de saldo.
//
// `valor` é assinado: negativo é gasto, positivo é receita. Guardar o sinal no
// próprio valor (em vez de um enum de tipo) deixa o saldo corrente ser uma
// soma simples, que é exatamente o que o gráfico precisa.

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

  /// Transferencia entre contas (pagamento de fatura e aporte em meta
  /// incluidos). Nao e receita nem despesa: so move o dinheiro de lugar, e por
  /// isso fica fora dos totais do mes. E a regra n.2 do PRODUCT.md.
  final bool ehTransferencia;

  const Transaction({
    required this.id,
    required this.data,
    required this.valor,
    required this.descricao,
    required this.categoria,
    this.pendente = false,
    this.afetaSaldoDeConta = true,
    this.ehTransferencia = false,
  });

  bool get isGasto => valor < 0;

  /// Entra na linha do gráfico: já aconteceu e mexeu em saldo de conta.
  bool get entraNaLinha => !pendente && afetaSaldoDeConta;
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

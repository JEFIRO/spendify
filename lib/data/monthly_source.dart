// De onde o cabeçalho mensal tira os números.
//
// Duas implementações: o ledger real (Supabase) na tela do app, e o mock na
// entrada de demonstração `lib/main_monthly.dart`. O controlador fala só com
// esta interface, então trocar a fonte não mexe em nenhuma tela.

import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/mudanca.dart';

/// Um mês carregado: com que saldo ele começou e o que aconteceu nele.
class MesCarregado {
  /// Saldo com que o mês começa — igual ao saldo final do mês anterior.
  final double saldoInicial;

  /// Tudo do mês, inclusive previstos e compras no cartão. Quem filtra para o
  /// gráfico é o controlador, por `Transaction.entraNaLinha`.
  final List<Transaction> transacoes;

  const MesCarregado({
    required this.saldoInicial,
    required this.transacoes,
  });

  static const vazio = MesCarregado(saldoInicial: 0, transacoes: []);
}

abstract class MonthlySource {
  /// Primeiro mês navegável. Antes dele não há nada para mostrar.
  DateTime get primeiroMes;

  /// Último mês navegável.
  DateTime get ultimoMes;

  Future<MesCarregado> carregar(DateTime mes);
}

/// A fonte que guarda o mês lido e sabe refazê-lo sem ir à rede, com o que o
/// cliente acabou de mudar por cima.
abstract interface class MesRecalculavel {
  /// Nulo quando ela ainda não leu [mes].
  MesCarregado? recalcular(DateTime mes);

  /// A linha inteira de um lançamento dos meses já lidos, como está agora.
  Linha? linhaDe(String id);

  /// Ao sair da conta.
  void esquecer();
}

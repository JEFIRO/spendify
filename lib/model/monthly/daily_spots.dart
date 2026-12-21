// Os pontos da linha de saldo caem exatamente nas datas marcadas no eixo X.
//
// Uma única lista de datas (`buildAxisDates`) alimenta tanto os rótulos do
// eixo quanto os pontos da curva, para os dois nunca divergirem — foi o que
// deu errado nas versões anteriores, em que o ponto ficava num lugar e a data
// embaixo dele dizia outro.
//
// Funções puras, sem Get, sem widget e sem relógio implícito: `hoje` entra por
// parâmetro, então o corte do mês corrente é testável.

import 'package:fl_chart/fl_chart.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

/// Um ponto da curva: uma data marcada, ou o ponto extra de hoje.
class PontoDoEixo {
  /// A data, sem horário.
  final DateTime data;

  /// Saldo acumulado ao fim desta data.
  final double saldo;

  /// Quanto se moveu desde o ponto anterior da curva. No primeiro ponto é o
  /// que se moveu desde a abertura do mês.
  final double movimentadoNoPeriodo;

  /// A data do ponto anterior, para o balão poder dizer "desde 15/12". Nulo no
  /// primeiro ponto.
  final DateTime? desde;

  /// O ponto extra de hoje, que existe para o saldo do topo sempre aparecer
  /// na curva mesmo quando hoje não é uma data marcada. Não ganha rótulo.
  final bool ehHoje;

  const PontoDoEixo({
    required this.data,
    required this.saldo,
    required this.movimentadoNoPeriodo,
    required this.desde,
    this.ehHoje = false,
  });

  /// Posição no eixo X: o dia do mês.
  double get x => data.day.toDouble();

  FlSpot get spot => FlSpot(x, saldo);

  /// Chave estável do dia, para casar o ponto com o grupo da lista.
  static String chaveDe(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}'
      '-${d.day.toString().padLeft(2, '0')}';

  String get chave => chaveDe(data);
}

/// As datas marcadas no eixo: dia 1 e de sete em sete (1, 8, 15, 22, 29),
/// sempre dentro do mês.
List<DateTime> buildAxisDates(DateTime mes) {
  final ultimoDia = DateTime(mes.year, mes.month + 1, 0).day;
  return [
    for (var dia = 1; dia <= ultimoDia; dia += 7)
      DateTime(mes.year, mes.month, dia),
  ];
}

/// Soma, com sinal, do que mexeu em saldo de conta até o fim de [ate].
///
/// Só contam as movimentações que já aconteceram (`entraNaLinha`): previsto e
/// compra no cartão ficam de fora, porque nenhum dos dois tirou dinheiro da
/// conta ainda.
double _acumuladoAte(List<Transaction> txs, DateTime mes, int ate) {
  var total = 0.0;
  for (final t in txs) {
    if (!t.entraNaLinha) continue;
    if (t.data.year != mes.year || t.data.month != mes.month) continue;
    if (t.data.day > ate) continue;
    total += t.valor;
  }
  return total;
}

/// Os pontos da curva: um por data marcada já acontecida, mais o ponto de
/// hoje quando o mês está em curso e hoje não é uma data marcada.
///
/// Transação entre duas datas marcadas não ganha ponto próprio: ela entra no
/// saldo do próximo ponto, e a curva mostra a variação entre os dois.
List<PontoDoEixo> buildPoints(
  List<Transaction> txs,
  double saldoInicial,
  DateTime mes,
  DateTime hoje,
) {
  // Mês inteiro no futuro: o saldo ainda não aconteceu.
  if (DateTime(mes.year, mes.month).isAfter(DateTime(hoje.year, hoje.month))) {
    return const [];
  }

  final ultimoDia = DateTime(mes.year, mes.month + 1, 0).day;
  final ehMesCorrente = mes.year == hoje.year && mes.month == hoje.month;
  final ultimoDiaVisivel = ehMesCorrente
      ? (hoje.day < ultimoDia ? hoje.day : ultimoDia)
      : ultimoDia;

  // Data marcada no futuro não tem ponto.
  final dias = <int>[
    for (final d in buildAxisDates(mes))
      if (d.day <= ultimoDiaVisivel) d.day,
  ];

  // Ponto de hoje: garante que o "Saldo final" do topo apareça na curva.
  final hojeJaEstaMarcado = dias.contains(ultimoDiaVisivel);
  final diaDeHoje = ehMesCorrente && !hojeJaEstaMarcado ? ultimoDiaVisivel : null;
  if (diaDeHoje != null) dias.add(diaDeHoje);

  final pontos = <PontoDoEixo>[];
  var anterior = saldoInicial;
  DateTime? dataAnterior;

  for (final dia in dias) {
    final saldo = saldoInicial + _acumuladoAte(txs, mes, dia);
    pontos.add(PontoDoEixo(
      data: DateTime(mes.year, mes.month, dia),
      saldo: saldo,
      movimentadoNoPeriodo: saldo - anterior,
      desde: dataAnterior,
      ehHoje: dia == diaDeHoje,
    ));
    anterior = saldo;
    dataAnterior = DateTime(mes.year, mes.month, dia);
  }

  return pontos;
}

/// Os mesmos pontos no formato que o fl_chart consome.
List<FlSpot> buildSpots(
  List<Transaction> txs,
  double saldoInicial,
  DateTime mes,
  DateTime hoje,
) =>
    [for (final p in buildPoints(txs, saldoInicial, mes, hoje)) p.spot];

/// O trecho do futuro, desenhado tracejado e fraco: parte do último ponto real
/// e segue pelas datas marcadas que ainda não chegaram, acumulando o que está
/// previsto.
///
/// Vazia quando não há nada previsto — sem lançamento futuro não há o que
/// prometer, e uma linha reta até o fim do mês seria invenção.
List<FlSpot> buildPrevistoSpots(
  List<Transaction> txs,
  double saldoInicial,
  DateTime mes,
  DateTime hoje,
) {
  final reais = buildPoints(txs, saldoInicial, mes, hoje);
  if (reais.isEmpty) return const [];

  final ultimoReal = reais.last;
  final ultimoDia = DateTime(mes.year, mes.month + 1, 0).day;

  // Só o que ainda vai mexer em conta, depois do último ponto desenhado.
  final previstos = txs
      .where((t) =>
          t.pendente &&
          t.afetaSaldoDeConta &&
          t.data.year == mes.year &&
          t.data.month == mes.month &&
          t.data.day > ultimoReal.data.day)
      .toList();
  if (previstos.isEmpty) return const [];

  final futuros = <int>[
    for (final d in buildAxisDates(mes))
      if (d.day > ultimoReal.data.day) d.day,
  ];
  // Fecha no fim do mês, senão o tracejado para no dia 29 e some.
  if (futuros.isEmpty || futuros.last < ultimoDia) futuros.add(ultimoDia);

  return [
    ultimoReal.spot,
    for (final dia in futuros)
      FlSpot(
        dia.toDouble(),
        ultimoReal.saldo +
            previstos
                .where((t) => t.data.day <= dia)
                .fold<double>(0, (acc, t) => acc + t.valor),
      ),
  ];
}

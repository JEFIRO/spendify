// A evolução do saldo de UMA conta dentro do mês.
//
// Usa `buildPoints` — a mesma função que desenha a curva da tela inicial — só
// que alimentada com o histórico e o saldo inicial desta conta. A forma da
// curva, as datas marcadas e a regra do "ponto de hoje" são as mesmas da home
// de propósito: duas curvas com regras diferentes ensinariam o usuário a não
// confiar em nenhuma.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/daily_spots.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/monthly/monthly_format.dart';

Future<void> abrirGraficoDaConta(BuildContext context, Account conta) {
  return abrirFolhaDoModulo<void>(
    context,
    alturaInicial: 0.6,
    rolavel: false,
    conteudo: (ctx) => _FolhaDoGrafico(conta: conta),
  );
}

class _FolhaDoGrafico extends StatelessWidget {
  final Account conta;
  const _FolhaDoGrafico({required this.conta});

  @override
  Widget build(BuildContext context) {
    final ctrl = AccountsMonthController.instancia;

    return Obx(() {
      ctrl.geracao.value;
      final mes = ctrl.mesSelecionado;
      final resumo = ctrl.resumoDe(conta);
      final pontos = buildPoints(
        ctrl.movimentacoesDe(conta),
        resumo.saldoInicial,
        mes,
        DateTime.now(),
      );

      return SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AlcaDaFolha(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Evolução do saldo',
                            style: ContasTokens.nomeDaConta(ContasTokens.texto)),
                        const SizedBox(height: 2),
                        Text('${conta.nome} · ${MonthlyFmt.nomeDoMes(mes)}',
                            style: ContasTokens.rotuloPequeno(
                                ContasTokens.rotulo)),
                      ],
                    ),
                  ),
                  Text(
                    Fmt.money(resumo.saldoFinal),
                    style: ContasTokens.valor(
                        ContasTokens.corDoValor(resumo.saldoFinal)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 180,
              child: pontos.length < 2
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          pontos.isEmpty
                              ? 'Este mês ainda não aconteceu para esta conta.'
                              : 'Uma movimentação só não desenha uma curva. '
                                  'Volte quando houver mais de um dia com '
                                  'movimento.',
                          textAlign: TextAlign.center,
                          style:
                              ContasTokens.rotuloTexto(ContasTokens.rotulo),
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 20, 0),
                      child: RepaintBoundary(
                          child: LineChart(_dados(pontos, mes))),
                    ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Text(
                'A curva mostra só o que já foi efetivado. O previsto '
                '(${Fmt.money(resumo.saldoPrevisto)}) fica fora dela.',
                style: ContasTokens.rotuloPequeno(ContasTokens.apagado),
              ),
            ),
          ],
        ),
      );
    });
  }

  LineChartData _dados(List<PontoDoEixo> pontos, DateTime mes) {
    final spots = [for (final p in pontos) p.spot];
    final saldos = [for (final p in pontos) p.saldo];
    final minimo = saldos.reduce((a, b) => a < b ? a : b);
    final maximo = saldos.reduce((a, b) => a > b ? a : b);
    // Uma folga de 12% em cada ponta: a curva não encosta na borda.
    final folga = ((maximo - minimo).abs() * 0.12).clamp(1.0, double.infinity);
    final negativa = minimo < 0;
    final cor = negativa ? ContasTokens.negativo : ContasTokens.positivo;
    final ultimoDia = DateTime(mes.year, mes.month + 1, 0).day.toDouble();

    return LineChartData(
      minY: minimo - folga,
      maxY: maximo + folga,
      minX: 1,
      maxX: ultimoDia,
      clipData: const FlClipData.all(),
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 28,
            interval: 7,
            getTitlesWidget: (valor, _) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                MonthlyFmt.diaMes(
                    DateTime(mes.year, mes.month, valor.round())),
                style: ContasTokens.rotuloPequeno(ContasTokens.apagado),
              ),
            ),
          ),
        ),
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => ContasTokens.popup,
          getTooltipItems: (itens) => [
            for (final i in itens)
              LineTooltipItem(
                '${MonthlyFmt.diaMes(DateTime(mes.year, mes.month, i.x.round()))}\n'
                '${Fmt.money(i.y)}',
                ContasTokens.valorPequeno(ContasTokens.texto),
              ),
          ],
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          curveSmoothness: 0.25,
          preventCurveOverShooting: true,
          color: cor.withValues(alpha: 0.9),
          barWidth: 1.5,
          dotData: FlDotData(
            show: true,
            getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
              radius: 3.5,
              color: cor,
              strokeWidth: 0,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            color: cor.withValues(alpha: 0.08),
          ),
        ),
      ],
    );
  }
}

// MonthlySummaryHeader — barra superior, resumo de três colunas e gráfico de
// saldo. Fica fixo no topo da tela; nada aqui rola.
//
// O widget não guarda mês nenhum: lê e escreve em SelectedMonthController, que
// é a fonte única de verdade da tela.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/monthly/daily_spots.dart';
import 'package:spendify/view/monthly/month_picker_sheet.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';
import 'package:spendify/view/shared/valor_contado.dart';

class MonthlySummaryHeader extends StatelessWidget {
  /// Chamado quando o usuário toca num ponto do gráfico: a tela usa para
  /// rolar até a transação correspondente na lista.
  final ValueChanged<String>? onTocarPonto;
  final VoidCallback? onAbrirMenu;

  /// Liga o botao de ocultar valores da home a este cabecalho. Nulo, os
  /// valores ficam sempre visiveis — e o caso da tela de demonstracao, que
  /// nao tem HomeController.
  final RxBool? valoresVisiveis;

  const MonthlySummaryHeader({
    super.key,
    this.onTocarPonto,
    this.onAbrirMenu,
    this.valoresVisiveis,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<SelectedMonthController>();

    // O fundo segue o Scaffold de quem hospeda o cabecalho, e nao um hex fixo:
    // na home mesclada o fundo e #111110, e uma cor propria abriria uma emenda
    // visivel entre o cabecalho e o que rola embaixo.
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MonthlyTopBar(ctrl: ctrl, onAbrirMenu: onAbrirMenu),
            MonthlySummaryBody(
              ctrl: ctrl,
              onTocarPonto: onTocarPonto,
              valoresVisiveis: valoresVisiveis,
            ),
          ],
        ),
      ),
    );
  }
}

/// O corpo do cabecalho: os tres valores e o grafico. Separado da barra do mes
/// porque a barra e a app bar da tela — ela fica — enquanto este corpo encolhe
/// e some conforme o usuario rola.
class MonthlySummaryBody extends StatelessWidget {
  final SelectedMonthController ctrl;
  final ValueChanged<String>? onTocarPonto;
  final RxBool? valoresVisiveis;

  /// Altura natural do corpo. A app bar precisa dela para saber de quanto ate
  /// quanto encolher, e nenhum widget sabe a propria altura antes de medir.
  ///
  /// Era 238 e o conteudo pede 242: no Galaxy A11 (450 px logicos de largura)
  /// isso dava a faixa "BOTTOM OVERFLOWED BY 4.0 PIXELS" sobre o grafico, em
  /// toda abertura do app. Medido com getMaxIntrinsicHeight no proprio
  /// aparelho, nao estimado.
  ///
  /// Um numero fixo aqui sempre vai depender do aparelho e da escala de fonte
  /// do sistema. Por isso o corpo tambem deixou de ser espremido contra este
  /// valor (ver _CabecalhoQueEncolhe): se um dia o conteudo pedir mais, ele e
  /// cortado em silencio em vez de pintar a faixa listrada, e o aviso abaixo
  /// aparece no log de debug para quem estiver olhando.
  static const double altura = 242;

  /// Avisa, so em debug, quando a constante acima ficar defasada.
  ///
  /// Isto existe porque a faixa amarela so aparecia para quem rodasse o app
  /// no aparelho certo: no emulador largo, passava.
  static void conferirAltura(double natural) {
    assert(() {
      if ((natural - altura).abs() > 0.5) {
        debugPrint('MonthlySummaryBody.altura = $altura, mas o conteudo pede '
            '$natural. Ajuste a constante.');
      }
      return true;
    }());
  }

  const MonthlySummaryBody({
    super.key,
    required this.ctrl,
    this.onTocarPonto,
    this.valoresVisiveis,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return _MedeUmaVez(
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
        _LinhaDeResumo(ctrl: ctrl, valoresVisiveis: valoresVisiveis),
        const SizedBox(height: 20),
        _GraficoDeSaldo(ctrl: ctrl, onTocarPonto: onTocarPonto),
        const SizedBox(height: 12),
        Container(height: 1, color: pal.divisor),
      ],
    ));
  }
}

/// Mede o corpo uma vez, depois do primeiro frame, so para conferir a
/// constante. Nao muda layout nenhum.
class _MedeUmaVez extends StatefulWidget {
  final Widget child;
  const _MedeUmaVez({required this.child});
  @override
  State<_MedeUmaVez> createState() => _MedeUmaVezState();
}

class _MedeUmaVezState extends State<_MedeUmaVez> {
  final _k = GlobalKey();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final b = _k.currentContext?.findRenderObject() as RenderBox?;
      if (b == null) return;
      MonthlySummaryBody.conferirAltura(b.getMaxIntrinsicHeight(b.size.width));
    });
  }
  @override
  Widget build(BuildContext context) => KeyedSubtree(key: _k, child: widget.child);
}

// ─────────────────────────────────────────────────────────────────────────────
// 1) Barra superior
// ─────────────────────────────────────────────────────────────────────────────

class MonthlyTopBar extends StatelessWidget {
  final SelectedMonthController ctrl;
  final VoidCallback? onAbrirMenu;

  /// Envolve o botão de menu. A home usa para pendurar o Showcase do tour
  /// nele; a tela de demonstração não passa nada e o botão fica cru.
  final Widget Function(Widget botao)? decorarMenu;

  const MonthlyTopBar({
    super.key,
    required this.ctrl,
    this.onAbrirMenu,
    this.decorarMenu,
  });

  Widget _menu() {
    final botao = _BotaoDeIcone(
      icone: Icons.menu,
      rotulo: 'Abrir menu',
      onTap: onAbrirMenu ?? () {},
    );
    return decorarMenu?.call(botao) ?? botao;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MonthlyTokens.alturaBarra,
      child: Row(
        children: [
          _menu(),
          Expanded(
            child: Obx(() {
              final mes = ctrl.mesSelecionado.value;
              final anoAtual = DateTime.now().year;
              final texto = mes.year == anoAtual
                  ? MonthlyFmt.nomeDoMes(mes)
                  : '${MonthlyFmt.nomeDoMes(mes)} ${mes.year}';

              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _SetaDeMes(
                    icone: Icons.chevron_left,
                    rotulo: 'Mês anterior',
                    ativa: ctrl.podeVoltar,
                    onTap: ctrl.voltarUmMes,
                  ),
                  Flexible(
                    child: _NomeDoMes(
                      texto: texto,
                      onTap: () => abrirSeletorDeMes(context, ctrl),
                    ),
                  ),
                  _SetaDeMes(
                    icone: Icons.chevron_right,
                    rotulo: 'Próximo mês',
                    ativa: ctrl.podeAvancar,
                    onTap: ctrl.avancarUmMes,
                  ),
                ],
              );
            }),
          ),
          _BotaoDeIcone(
            icone: Icons.more_vert,
            rotulo: 'Mais opções',
            onTap: () {},
          ),
        ],
      ),
    );
  }
}

/// Nome do mês sublinhado. O sublinhado é uma borda, não `TextDecoration`:
/// assim dá para afastá-lo do texto e deixá-lo mais apagado que a palavra.
class _NomeDoMes extends StatelessWidget {
  final String texto;
  final VoidCallback onTap;

  const _NomeDoMes({required this.texto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return Semantics(
      button: true,
      label: 'Mês selecionado: $texto. Toque para escolher outro mês.',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Container(
            padding: const EdgeInsets.only(bottom: 3),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: pal.sublinhado, width: 1.2),
              ),
            ),
            child: Text(
              texto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MonthlyTokens.mes(pal.textoPrimario),
            ),
          ),
        ),
      ),
    );
  }
}

/// Seta de mês. Desabilitada ela continua ocupando o lugar — a barra não pode
/// dançar quando o limite é atingido —, mas perde contraste e deixa de receber
/// toque.
class _SetaDeMes extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final bool ativa;
  final VoidCallback onTap;

  const _SetaDeMes({
    required this.icone,
    required this.rotulo,
    required this.ativa,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return Semantics(
      button: true,
      enabled: ativa,
      label: rotulo,
      child: InkWell(
        onTap: ativa ? onTap : null,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: AnimatedOpacity(
            duration: MonthlyTokens.trocaDeMes,
            opacity: ativa ? 1.0 : 0.28,
            child: Icon(
              icone,
              size: 22,
              color: pal.textoSecundario,
            ),
          ),
        ),
      ),
    );
  }
}

class _BotaoDeIcone extends StatelessWidget {
  final IconData icone;
  final String rotulo;
  final VoidCallback onTap;

  const _BotaoDeIcone({
    required this.icone,
    required this.rotulo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return IconButton(
      onPressed: onTap,
      tooltip: rotulo,
      splashRadius: 22,
      icon: Icon(icone, size: 24, color: pal.textoSecundario),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2) Linha de resumo
// ─────────────────────────────────────────────────────────────────────────────

class _LinhaDeResumo extends StatelessWidget {
  final SelectedMonthController ctrl;
  final RxBool? valoresVisiveis;
  const _LinhaDeResumo({required this.ctrl, this.valoresVisiveis});

  @override
  Widget build(BuildContext context) {
    // Sem controle de visibilidade nao ha Obx: um Obx cujo corpo nao le
    // nenhum observavel faz o GetX lancar "improper use of a GetX", e a tela
    // inteira vira um ErrorWidget. Foi o que quebrou a demonstracao, que
    // passa `valoresVisiveis` nulo por nao ter HomeController.
    final visibilidade = valoresVisiveis;
    if (visibilidade == null) return _conteudo(context, ocultar: false);

    // Com ele, o olho da home manda aqui tambem: depois da mesclagem este e o
    // unico saldo da tela, entao ocultar valores precisa alcancar os tres.
    return Obx(() => _conteudo(context, ocultar: !visibilidade.value));
  }

  Widget _conteudo(BuildContext context, {required bool ocultar}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: MonthlyTokens.padHorizontal,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Obx(() => _ColunaComPilula(
                  rotulo: 'Inicial',
                  icone: Icons.check_circle_outline,
                  valor: ctrl.saldoInicial.value,
                  esperando: ctrl.esperando,
                  ocultar: ocultar,
                )),
          ),
          Expanded(
            child: Obx(() => _ColunaSaldoFinal(
                  valor: ctrl.saldoFinal.value,
                  esperando: ctrl.esperando,
                  ocultar: ocultar,
                )),
          ),
          Expanded(
            child: Obx(() => _ColunaComPilula(
                  rotulo: 'Previsto',
                  icone: Icons.schedule,
                  valor: ctrl.previsto.value,
                  esperando: ctrl.esperando,
                  ocultar: ocultar,
                )),
          ),
        ],
      ),
    );
  }
}

class _ColunaComPilula extends StatelessWidget {
  final String rotulo;
  final IconData icone;
  final double valor;
  final bool esperando;
  final bool ocultar;

  const _ColunaComPilula({
    required this.rotulo,
    required this.icone,
    required this.valor,
    this.esperando = false,
    this.ocultar = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    // mainAxisSize.min: esta coluna vive dentro de um Expanded de Row, e o
    // cabeçalho inteiro recebe altura ilimitada. Sem isto a coluna tenta
    // ocupar altura infinita e o RenderFlex estoura.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 16, color: pal.iconeApagado),
        const SizedBox(height: 4),
        Text(rotulo, style: MonthlyTokens.rotuloPequeno(pal.textoSecundario)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: pal.pilula,
            borderRadius: BorderRadius.circular(MonthlyTokens.raioPilula),
          ),
          child: ocultar
              ? Text('••••',
                  style: MonthlyTokens.valorPilula(pal.textoSecundario))
              : esperando
                  ? _SemValor(
                      estilo: MonthlyTokens.valorPilula(pal.textoPrimario))
                  : ValorContado(
                      valor: valor,
                      construir: (v) => Text(
                        MonthlyFmt.moeda(v),
                        maxLines: 1,
                        style: MonthlyTokens.valorPilula(
                          v < 0 ? pal.negativo : pal.textoPrimario,
                        ),
                      ),
                    ),
        ),
      ],
    );
  }
}

/// Coluna central: o número que a tela existe para mostrar. Sem pílula, para
/// que nada o emoldure, e com o "R$" em corpo menor, para o olho cair no
/// algarismo e não no símbolo.
class _ColunaSaldoFinal extends StatelessWidget {
  final double valor;
  final bool esperando;
  final bool ocultar;
  const _ColunaSaldoFinal({
    required this.valor,
    this.esperando = false,
    this.ocultar = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    final cor = valor < 0 ? pal.negativo : pal.textoPrimario;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_circle_outline, size: 16, color: pal.iconeApagado),
        const SizedBox(height: 4),
        Text('Saldo final',
            style: MonthlyTokens.rotuloDestaque(pal.textoSecundario)),
        const SizedBox(height: 2),
        if (ocultar)
          Text('R\$ ••••••',
              style: MonthlyTokens.valorGrande(pal.textoSecundario))
        else if (esperando)
          _SemValor(estilo: MonthlyTokens.valorGrande(cor))
        else
          ValorContado(
            valor: valor,
            construir: (v) => FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4, right: 2),
                    child: Text('R\$', style: MonthlyTokens.simboloMoeda(cor)),
                  ),
                  Text(MonthlyFmt.semSimbolo(v),
                      style: MonthlyTokens.valorGrande(cor)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// O lugar de um valor que ainda não chegou, na altura dele. Zero, aqui, seria
/// mentira.
class _SemValor extends StatelessWidget {
  final TextStyle estilo;
  const _SemValor({required this.estilo});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: MonthlyPalette.of(context).esqueleto,
            borderRadius: BorderRadius.circular(6),
          ),
          // Algarismos da mesma letra: a altura é a do valor que vai chegar.
          child: Text('0' * 8,
              maxLines: 1, style: estilo.copyWith(color: Colors.transparent)),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// 3) Gráfico de saldo
// ─────────────────────────────────────────────────────────────────────────────

class _GraficoDeSaldo extends StatelessWidget {
  final SelectedMonthController ctrl;
  final ValueChanged<String>? onTocarPonto;

  const _GraficoDeSaldo({required this.ctrl, this.onTocarPonto});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return SizedBox(
      height: MonthlyTokens.alturaGrafico,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: MonthlyTokens.padHorizontal,
        ),
        child: Obx(() {
          final pontos = ctrl.pontos.toList();
          final previstos = ctrl.pontosPrevistos.toList();
          final mes = ctrl.mesSelecionado.value;
          final esperando = ctrl.esperando;

          // Uma chave por carga: o AnimatedSwitcher cruza o gráfico antigo com
          // o novo em vez de trocar os dados por baixo do mesmo widget.
          final chave = ValueKey('${ctrl.geracao.value}-$esperando');

          return AnimatedSwitcher(
            duration: MonthlyTokens.trocaDeMes,
            switchInCurve: MonthlyTokens.easeTroca,
            switchOutCurve: MonthlyTokens.easeTroca,
            child: esperando
                ? _GraficoCarregando(key: chave)
                : pontos.isEmpty
                    ? _GraficoVazio(key: chave, mes: mes)
                    : LineChart(
                        key: chave,
                        _dados(pontos, previstos, mes, pal),
                        duration: MonthlyTokens.trocaDeMes,
                        curve: MonthlyTokens.easeTroca,
                      ),
          );
        }),
      ),
    );
  }

  LineChartData _dados(
    List<PontoDoEixo> pontos,
    List<FlSpot> previstos,
    DateTime mes,
    MonthlyPalette pal,
  ) {
    final dias = DateUtils.getDaysInMonth(mes.year, mes.month).toDouble();

    // Escala em Y: 20% de folga embaixo e 15% em cima.
    //
    // Quando todos os pontos têm o mesmo saldo — mês sem movimentação — não
    // há amplitude nenhuma e a reta colaria na base. Nesse caso o intervalo é
    // inventado em volta do valor, só para a linha ficar no meio da caixa.
    final saldos = <double>[
      for (final p in pontos) p.saldo,
      for (final s in previstos) s.y,
    ];
    var menor = saldos.reduce((a, b) => a < b ? a : b);
    var maior = saldos.reduce((a, b) => a > b ? a : b);

    if (menor == maior) {
      final base = menor.abs() < 1 ? 100.0 : menor.abs() * 0.1;
      menor -= base;
      maior += base;
    }

    final amplitude = (maior - menor).abs();

    return LineChartData(
      // 0.5 de cada lado: sem isso o ponto do dia 1 e o do último dia saem
      // cortados pela metade na borda da caixa.
      minX: 0.5,
      maxX: dias + 0.5,
      minY: menor - amplitude * 0.20,
      maxY: maior + amplitude * 0.15,
      clipData: const FlClipData.all(),
      gridData: const FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: _eixos(mes, pal),
      lineTouchData: _toque(pontos, pal),
      extraLinesData: ExtraLinesData(horizontalLines: [_linhaDeBase(pal)]),
      lineBarsData: [
        // O futuro vem primeiro para ficar atrás da linha real.
        if (previstos.length > 1)
          LineChartBarData(
            spots: previstos,
            isCurved: true,
            curveSmoothness: 0.4,
            preventCurveOverShooting: true,
            color: pal.coral.withValues(alpha: 0.25),
            barWidth: MonthlyTokens.espessuraLinha,
            dashArray: const [4, 4],
            dotData: const FlDotData(show: false),
          ),
        LineChartBarData(
          spots: [for (final p in pontos) p.spot],
          isCurved: true,
          curveSmoothness: 0.4,
          preventCurveOverShooting: true,
          color: pal.coral,
          barWidth: MonthlyTokens.espessuraLinha,
          dotData: FlDotData(
            // Todos os pontos são iguais. O de hoje ganha só uma borda branca
            // fina: ele não é uma data marcada, é "onde o saldo está agora".
            getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
              radius: MonthlyTokens.raioPonto,
              color: pal.coral,
              strokeWidth: pontos[index].ehHoje ? 1.5 : 0,
              strokeColor: pal.textoPrimario,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                pal.coral.withValues(alpha: 0.18),
                pal.coral.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// A régua fina que ancora as datas embaixo do gráfico.
  HorizontalLine _linhaDeBase(MonthlyPalette pal) => HorizontalLine(
        y: 0,
        color: pal.textoPrimario.withValues(alpha: 0.08),
        strokeWidth: 1,
      );

  /// Rótulo só nas datas marcadas — a mesma lista que gerou os pontos, para o
  /// rótulo nunca cair num lugar onde não há ponto.
  FlTitlesData _eixos(DateTime mes, MonthlyPalette pal) {
    final marcadas = buildAxisDates(mes).map((d) => d.day).toSet();

    return FlTitlesData(
      show: true,
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: 1,
          reservedSize: 22,
          getTitlesWidget: (valor, meta) {
            final dia = valor.round();
            if (!marcadas.contains(dia)) return const SizedBox.shrink();
            // A borda do eixo (minX 0.5, maxX dias + 0.5) também pede rótulo,
            // e arredondada cai em cima de uma data marcada — foi assim que
            // o 01/12 saiu desenhado duas vezes, sobreposto. Só vale o valor
            // que é mesmo o dia.
            if ((valor - dia).abs() > 0.01) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                MonthlyFmt.diaMes(DateTime(mes.year, mes.month, dia)),
                style: MonthlyTokens.rotuloEixo(pal.textoSecundario),
              ),
            );
          },
        ),
      ),
    );
  }

  LineTouchData _toque(List<PontoDoEixo> pontos, MonthlyPalette pal) {
    return LineTouchData(
      handleBuiltInTouches: true,
      touchTooltipData: LineTouchTooltipData(
        getTooltipColor: (_) => pal.pilula,
        tooltipRoundedRadius: MonthlyTokens.raioPilula,
        tooltipPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        // O balão fala do PERÍODO: o saldo naquela data e quanto se moveu
        // desde o ponto anterior da curva.
        getTooltipItems: (spots) => [
          for (final s in spots)
            () {
              final p = pontos[s.spotIndex];
              final subiu = p.movimentadoNoPeriodo >= 0;
              final sinal = subiu ? '+' : '−';
              final desde = p.desde;

              return LineTooltipItem(
                '${MonthlyFmt.diaMes(p.data)}\n',
                MonthlyTokens.rotuloDestaque(pal.textoPrimario),
                children: [
                  TextSpan(
                    text: MonthlyFmt.moeda(p.saldo),
                    style: MonthlyTokens.valorPilula(pal.textoPrimario),
                  ),
                  if (desde != null)
                    TextSpan(
                      text: '\n$sinal${MonthlyFmt.moeda(
                        p.movimentadoNoPeriodo.abs(),
                      )} desde ${MonthlyFmt.diaMes(desde)}',
                      style: MonthlyTokens.rotuloPequeno(
                        p.movimentadoNoPeriodo == 0
                            ? pal.textoTerciario
                            : (subiu ? pal.positivo : pal.negativo),
                      ),
                    ),
                ],
                textAlign: TextAlign.start,
              );
            }(),
        ],
      ),
      touchCallback: (event, resposta) {
        if (!event.isInterestedForInteractions) return;
        final pontoTocado = resposta?.lineBarSpots;
        if (pontoTocado == null || pontoTocado.isEmpty) return;
        final indice = pontoTocado.first.spotIndex;
        if (indice < 0 || indice >= pontos.length) return;

        // Leva ao grupo daquele dia na lista, quando esse dia teve
        // lançamento. Data marcada sem movimento não leva a lugar nenhum.
        final chave = pontos[indice].chave;
        ctrl.destacar(chave);
        onTocarPonto?.call(chave);
      },
    );
  }
}

/// O lugar do gráfico enquanto o mês carrega: uma faixa apagada, sem spinner.
/// A carga dura poucos quadros, e um spinner piscando a cada troca de mês
/// chamaria mais atenção do que o próprio gráfico.
class _GraficoCarregando extends StatelessWidget {
  const _GraficoCarregando({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return Center(
      child: Container(
        height: 2,
        decoration: BoxDecoration(
          color: pal.esqueleto,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }
}

class _GraficoVazio extends StatelessWidget {
  final DateTime mes;
  const _GraficoVazio({super.key, required this.mes});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.center,
          child: Divider(color: pal.linhaBase, height: 1),
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(PhosphorIconsLight.waveSine,
                size: 20, color: pal.iconeApagado),
            const SizedBox(height: 8),
            Text(
              'Nenhuma movimentação em ${MonthlyFmt.nomeDoMes(mes).toLowerCase()}.',
              style: MonthlyTokens.rotuloPequeno(pal.textoSecundario),
            ),
          ],
        ),
      ],
    );
  }
}

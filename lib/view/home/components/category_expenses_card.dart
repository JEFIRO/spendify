// O card "Despesas por categoria" do Resumo.
//
// Base do cálculo: as despesas do MÊS SELECIONADO — efetivadas e pendentes
// juntas, porque metade de um mês costuma ainda estar por vencer — e só de
// categorias com "Considerar em Despesas por Categoria" marcado. Categoria
// nova, ou sem despesa no mês, não vira fatia de valor zero. A regra mora numa
// função pura (`computeDespesasPorCategoria`).
//
// O centro do anel é o total; tocar numa fatia troca o centro pelo nome e pelo
// valor daquela categoria e aumenta o raio dela um pouco. Tocar de novo volta.
//
// Os percentuais são distribuídos pelo método do maior resto: eles somam
// exatamente 100, e a rosca nunca afirma que falta 1% do mês.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/monthly/resumo_cards.dart';
import 'package:spendify/view/home/components/category_trend_sheet.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/home/components/transactions_sheet.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';
import 'package:spendify/view/wallet/statistics_screen.dart';

/// Quantas categorias a lista mostra antes do "Ver todas".
const int _categoriasVisiveis = 3;

class CardDeDespesasPorCategoria extends StatefulWidget {
  final bool valoresVisiveis;

  const CardDeDespesasPorCategoria({super.key, required this.valoresVisiveis});

  @override
  State<CardDeDespesasPorCategoria> createState() =>
      _CardDeDespesasPorCategoriaState();
}

class _CardDeDespesasPorCategoriaState
    extends State<CardDeDespesasPorCategoria> {
  /// A fatia destacada, pelo nome. Nulo = o centro mostra o total.
  String? _destacada;

  /// "Ver todas" aberto.
  bool _todas = false;

  @override
  Widget build(BuildContext context) {
    final prefs = ResumoCardsController.instancia;
    final mes = Get.find<SelectedMonthController>();

    return ObxNaVez(() {
      if (!prefs.visivel(CardDoResumo.porCategoria)) {
        return const SizedBox.shrink();
      }

      final mesSelecionado = mes.mesSelecionado.value;
      final geracao = mes.geracao.value;

      final dados = computeDespesasPorCategoria(
        mes.transacoes,
        mesSelecionado,
        prefs.categoriasDeDespesa,
      );

      // Uma fatia destacada que não existe mais (o mês mudou) volta ao total,
      // em vez de o centro mostrar uma categoria que não está no gráfico.
      final destacada = dados.fatias.any((f) => f.nome == _destacada)
          ? _destacada
          : null;

      return ResumoCard(
        titulo: 'Despesas por categoria',
        rotuloDeAbrir: 'Abrir as despesas agrupadas por categoria',
        aberto: prefs.porCategoriaAberto.value,
        aoAlternar: prefs.alternarPorCategoriaAberto,
        // Estatísticas é a tela que agrupa despesa por categoria; a de
        // Despesas lista lançamento a lançamento, que é outra pergunta.
        aoAbrir: () => Get.to(() => const StatisticsScreen()),
        acoes: [
          AcaoDoCard(
            rotulo: 'Ocultar card',
            icone: PhosphorIconsLight.eyeSlash,
            aoEscolher: () => prefs.ocultar(CardDoResumo.porCategoria),
          ),
        ],
        filho: mes.esperando
            ? const EsqueletoDoCard(linhas: 3, alturaDoBloco: 180)
            : Column(
                children: [
                  _Rosca(
                    dados: dados,
                    destacada: destacada,
                    geracao: geracao,
                    valoresVisiveis: widget.valoresVisiveis,
                    aoTocarFatia: (nome) => setState(
                      () => _destacada = _destacada == nome ? null : nome,
                    ),
                  ),
                  if (dados.vazia)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        'Sem despesas neste mês',
                        style: ResumoTokens.rotulo(
                          Theme.of(context).colorScheme,
                        ).copyWith(fontSize: 14),
                      ),
                    )
                  else ...[
                    const SizedBox(height: 18),
                    _ListaDeCategorias(
                      fatias: _todas
                          ? dados.fatias
                          : dados.fatias
                              .take(_categoriasVisiveis)
                              .toList(growable: false),
                      valoresVisiveis: widget.valoresVisiveis,
                      destacada: destacada,
                      aoTocar: (nome) => setState(
                        () => _destacada = _destacada == nome ? null : nome,
                      ),
                    ),
                    if (dados.fatias.length > _categoriasVisiveis)
                      _VerTodas(
                        aberto: _todas,
                        quantas: dados.fatias.length - _categoriasVisiveis,
                        aoTocar: () => setState(() => _todas = !_todas),
                      ),
                  ],
                ],
              ),
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// A rosca
// ─────────────────────────────────────────────────────────────────────────────

class _Rosca extends StatelessWidget {
  final DespesasPorCategoria dados;
  final String? destacada;
  final int geracao;
  final bool valoresVisiveis;
  final ValueChanged<String> aoTocarFatia;

  const _Rosca({
    required this.dados,
    required this.destacada,
    required this.geracao,
    required this.valoresVisiveis,
    required this.aoTocarFatia,
  });

  /// Espessura do anel e folga do destaque, nas medidas de projeto. Numa tela
  /// de 360pt elas valem como estão; mais estreito que isso, `_medidas` as
  /// encolhe junto — melhor um anel menor do que um anel cortado pela borda.
  static const double _anel = 60;
  static const double _raioDoCentro = 72;
  static const double _destaqueExtra = 8;

  /// (centro, anel) que cabem em `largura`.
  static ({double centro, double anel}) _medidas(double largura) {
    const cheio = _raioDoCentro + _anel + _destaqueExtra;
    final disponivel = largura / 2;
    if (disponivel >= cheio) {
      return (centro: _raioDoCentro, anel: _anel);
    }
    final fator = disponivel / cheio;
    return (centro: _raioDoCentro * fator, anel: _anel * fator);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, limites) {
        final m = _medidas(limites.maxWidth);
        return _desenhar(context, centro: m.centro, anel: m.anel);
      },
    );
  }

  Widget _desenhar(
    BuildContext context, {
    required double centro,
    required double anel,
  }) {
    final cs = Theme.of(context).colorScheme;
    final emFoco = dados.fatias.where((f) => f.nome == destacada).firstOrNull;
    final destaque = _destaqueExtra * (anel / _anel);

    return SizedBox(
      // O anel inteiro mais a folga do destaque: a fatia crescida não pode ser
      // cortada pela borda do card.
      height: (centro + anel + destaque) * 2,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (dados.vazia)
            // Mês sem despesa: o anel cinza fica, vazio. Sumir com o gráfico
            // faria o card encolher e a tela pular de altura.
            CustomPaint(
              size: Size.square((centro + anel) * 2),
              painter: _AnelVazio(cor: cs.outlineVariant, espessura: anel),
            )
          else
            RepaintBoundary(
                child: PieChart(
              PieChartData(
                centerSpaceRadius: centro,
                sectionsSpace: 2,
                startDegreeOffset: -90,
                pieTouchData: PieTouchData(
                  touchCallback: (evento, resposta) {
                    // Só o toque que termina conta: sem isto, arrastar o dedo
                    // sobre o gráfico destacaria e desdestacaria em sequência.
                    if (evento is! FlTapUpEvent) return;
                    final i = resposta?.touchedSection?.touchedSectionIndex;
                    if (i == null || i < 0 || i >= dados.fatias.length) return;
                    aoTocarFatia(dados.fatias[i].nome);
                  },
                ),
                sections: [
                  for (final f in dados.fatias)
                    PieChartSectionData(
                      value: f.valor,
                      color: f.cor,
                      radius: anel + (f.nome == destacada ? destaque : 0),
                      showTitle: false,
                      // A pílula do percentual, só na fatia que tem onde
                      // caber. Abaixo de 5% ela cairia por cima da vizinha.
                      badgeWidget: f.cabePilula
                          ? _Pilula(texto: '${f.percentual}%', fundo: f.cor)
                          : null,
                      badgePositionPercentageOffset: 0.55,
                    ),
                ],
              ),
              duration: ResumoTokens.desenho,
              curve: ResumoTokens.easeTroca,
            )),
          _CentroDaRosca(
            titulo: emFoco?.nome,
            valor: valoresVisiveis
                ? Fmt.money(emFoco?.valor ?? dados.total)
                : r'R$ •••',
            geracao: geracao,
            largura: centro * 1.7,
          ),
        ],
      ),
    );
  }
}

/// O total do mês no meio do anel — ou, com uma fatia em foco, o nome e o
/// valor daquela categoria.
class _CentroDaRosca extends StatelessWidget {
  final String? titulo;
  final String valor;
  final int geracao;
  final double largura;

  const _CentroDaRosca({
    required this.titulo,
    required this.valor,
    required this.geracao,
    required this.largura,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      width: largura,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (titulo != null) ...[
            Text(
              titulo!,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ResumoTokens.rotulo(cs).copyWith(fontSize: 13),
            ),
            const SizedBox(height: 2),
          ],
          QuantiaAnimada(
            texto: valor,
            geracao: geracao,
            alinhamento: Alignment.center,
            estilo: ResumoTokens.valorGrande(cs.onSurface)
                .copyWith(fontSize: titulo == null ? 24 : 21),
          ),
          if (titulo == null) ...[
            const SizedBox(height: 2),
            Text(
              'no mês',
              style: ResumoTokens.rotulo(cs).copyWith(fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// "78%" sobre a cor da fatia. O texto recebe o contraste calculado — sobre
/// amarelo ele fica escuro, sobre violeta fica claro.
class _Pilula extends StatelessWidget {
  final String texto;
  final Color fundo;

  const _Pilula({required this.texto, required this.fundo});

  @override
  Widget build(BuildContext context) {
    // A pílula fica em cima da própria fatia. Pintá-la com a cor da fatia
    // apagava a pílula: no aparelho só se via o texto solto no anel. O chip
    // é a superfície do card, e o texto é a cor da fatia escurecida o
    // bastante para ler sobre branco — amarelo puro sobre branco não lê.
    final cs = Theme.of(context).colorScheme;
    // O chip é escuro no tema escuro e claro no claro, então o texto anda no
    // sentido oposto: escurecer a cor da fatia nos dois casos deixava o cinza
    // de recuo quase invisível sobre o chip escuro, como se viu no A115M.
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final corDoTexto = escuro
        ? Color.lerp(fundo, Colors.white, 0.22)!
        : Color.lerp(fundo, Colors.black, 0.4)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: corDoTexto,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// O anel do mês sem despesa: um aro cinza, sem fatia nenhuma.
class _AnelVazio extends CustomPainter {
  final Color cor;
  final double espessura;

  _AnelVazio({required this.cor, required this.espessura});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      (size.shortestSide - espessura) / 2,
      Paint()
        ..color = cor
        ..style = PaintingStyle.stroke
        ..strokeWidth = espessura,
    );
  }

  @override
  bool shouldRepaint(_AnelVazio anterior) =>
      anterior.cor != cor || anterior.espessura != espessura;
}

// ─────────────────────────────────────────────────────────────────────────────
// A lista
// ─────────────────────────────────────────────────────────────────────────────

class _ListaDeCategorias extends StatelessWidget {
  final List<FatiaDeCategoria> fatias;
  final bool valoresVisiveis;
  final String? destacada;
  final ValueChanged<String> aoTocar;

  const _ListaDeCategorias({
    required this.fatias,
    required this.valoresVisiveis,
    required this.destacada,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return BlocoInterno(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      filho: Column(
        children: [
          for (var i = 0; i < fatias.length; i++) ...[
            if (i > 0) Divider(height: 1, color: cs.outlineVariant),
            _LinhaDaCategoria(
              key: ValueKey(fatias[i].nome),
              fatia: fatias[i],
              valoresVisiveis: valoresVisiveis,
              destacada: fatias[i].nome == destacada,
              aoTocar: () => aoTocar(fatias[i].nome),
            ),
          ],
        ],
      ),
    );
  }
}

class _LinhaDaCategoria extends StatelessWidget {
  final FatiaDeCategoria fatia;
  final bool valoresVisiveis;
  final bool destacada;
  final VoidCallback aoTocar;

  const _LinhaDaCategoria({
    super.key,
    required this.fatia,
    required this.valoresVisiveis,
    required this.destacada,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prefs = ResumoCardsController.instancia;
    final mes = Get.find<SelectedMonthController>();

    return InkWell(
      onTap: aoTocar,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          children: [
            DiscoDeCategoria(cor: fatia.cor, icone: fatia.icone, tamanho: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fatia.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ResumoTokens.nome(cs).copyWith(
                      fontSize: 15,
                      // A fatia em foco ganha peso, não uma segunda cor: a cor
                      // já é a da categoria.
                      fontWeight:
                          destacada ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  Text(
                    valoresVisiveis ? Fmt.money(fatia.valor) : r'R$ •••',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ResumoTokens.valorPequeno(cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            // ── As três ações da linha ────────────────────────────────────
            _BotaoDeTags(fatia: fatia),
            IconButton(
              onPressed: () => abrirTendenciaDaCategoria(
                context,
                nome: fatia.nome,
                cor: fatia.cor,
                icone: fatia.icone,
              ),
              tooltip: 'Tendência de ${fatia.nome}',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              icon: Icon(
                PhosphorIconsLight.trendUp,
                size: 19,
                color: cs.onSurfaceVariant,
              ),
            ),
            MenuDoCard(
              tamanho: 19,
              acoes: [
                AcaoDoCard(
                  rotulo: 'Ver transações',
                  icone: PhosphorIconsLight.listBullets,
                  aoEscolher: () => _verTransacoes(context, mes),
                ),
                AcaoDoCard(
                  rotulo: 'Editar categoria',
                  icone: PhosphorIconsLight.pencilSimple,
                  aoEscolher: () async {
                    final c = prefs.categoriaPeloNome(fatia.nome);
                    if (c == null) return;
                    final mudou = await abrirEdicaoDeCategoria(context, c);
                    if (mudou == true) await prefs.carregarCategorias();
                  },
                ),
                AcaoDoCard(
                  rotulo: 'Ocultar do Resumo',
                  icone: PhosphorIconsLight.eyeSlash,
                  aoEscolher: () =>
                      prefs.ocultarCategoriaDoResumo(fatia.nome),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _verTransacoes(BuildContext context, SelectedMonthController mes) {
    final alvo = fatia.nome.trim().toLowerCase();
    final lista = mes.transacoes
        .where((t) =>
            !t.ehTransferencia &&
            t.valor < 0 &&
            t.data.year == mes.mesSelecionado.value.year &&
            t.data.month == mes.mesSelecionado.value.month &&
            t.categoria.trim().toLowerCase() == alvo)
        .toList()
      ..sort((a, b) => b.data.compareTo(a.data));

    abrirFolhaDeTransacoes(
      context,
      titulo: fatia.nome,
      subtitulo: Fmt.fullMonthYear(mes.mesSelecionado.value),
      transacoes: lista,
      total: fatia.valor,
      corDoTotal: Theme.of(context).colorScheme.error,
      icone: (_) => fatia.icone,
      cor: (_) => fatia.cor,
    );
  }
}

/// O botão de tags da linha: um círculo tingido com a cor da categoria, que
/// abre as hashtags usadas nela dentro do mês.
class _BotaoDeTags extends StatelessWidget {
  final FatiaDeCategoria fatia;

  const _BotaoDeTags({required this.fatia});

  @override
  Widget build(BuildContext context) {
    final mes = Get.find<SelectedMonthController>();

    return Semantics(
      button: true,
      label: 'Tags de ${fatia.nome}',
      child: InkWell(
        onTap: () => _abrir(context, mes),
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              // Tingido, não chapado: a cor cheia já é do disco da categoria,
              // e dois discos cheios na mesma linha brigariam.
              color: fatia.cor.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(PhosphorIconsLight.tag, size: 16, color: fatia.cor),
          ),
        ),
      ),
    );
  }

  void _abrir(BuildContext context, SelectedMonthController mes) {
    final alvo = fatia.nome.trim().toLowerCase();
    final porTag = <String, double>{};

    for (final t in mes.transacoes) {
      if (t.ehTransferencia || t.valor >= 0) continue;
      if (t.data.year != mes.mesSelecionado.value.year ||
          t.data.month != mes.mesSelecionado.value.month) {
        continue;
      }
      if (t.categoria.trim().toLowerCase() != alvo) continue;
      for (final m in t.marcadores) {
        final chave = m.trim();
        if (chave.isEmpty) continue;
        porTag[chave] = (porTag[chave] ?? 0) + -t.valor;
      }
    }

    abrirTagsDaCategoria(
      context,
      nome: fatia.nome,
      cor: fatia.cor,
      mes: mes.mesSelecionado.value,
      porTag: porTag,
    );
  }
}

class _VerTodas extends StatelessWidget {
  final bool aberto;
  final int quantas;
  final VoidCallback aoTocar;

  const _VerTodas({
    required this.aberto,
    required this.quantas,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: aoTocar,
        style: TextButton.styleFrom(
          foregroundColor: cs.primary,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        ),
        icon: AnimatedRotation(
          turns: aberto ? 0.5 : 0,
          duration: ResumoTokens.troca,
          child: const Icon(Icons.keyboard_arrow_down, size: 20),
        ),
        label: Text(
          aberto ? 'Ver menos' : 'Ver todas ($quantas)',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

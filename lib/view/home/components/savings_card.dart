// O card "Economia mensal" do Resumo.
//
// Regra, e ela é estreita de propósito: entram as movimentações EFETIVADAS do
// mês marcadas com "Considerar na economia mensal = Sim". O menu do card tem
// "Incluir previstas", que passa a somar também as pendentes — e fica gravado.
//
// Economizado = receitas − despesas consideradas. Percentual = economizado ÷
// receitas, de 0 a 100%; sem receita no mês, 0%. A conta mora numa função
// pura (`computeEconomia`), testada em test/resumo_cards_test.dart.
//
// A cor do arco não é decoração: verde quando o mês guardou, coral quando as
// despesas passaram das receitas.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/monthly/resumo_cards.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/home/components/savings_gauge.dart';
import 'package:spendify/view/home/components/transactions_sheet.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';

class CardDeEconomiaMensal extends StatelessWidget {
  final bool valoresVisiveis;

  const CardDeEconomiaMensal({super.key, required this.valoresVisiveis});

  String _dinheiro(double v) => valoresVisiveis ? Fmt.money(v) : r'R$ •••';

  @override
  Widget build(BuildContext context) {
    final prefs = ResumoCardsController.instancia;
    final mes = Get.find<SelectedMonthController>();

    return ObxNaVez(() {
      if (!prefs.visivel(CardDoResumo.economia)) return const SizedBox.shrink();

      final cs = Theme.of(context).colorScheme;
      final geracao = mes.geracao.value;
      final previstas = prefs.incluirPrevistas.value;
      final mesSelecionado = mes.mesSelecionado.value;

      final economia = computeEconomia(
        mes.transacoes,
        mesSelecionado,
        incluirPrevistas: previstas,
      );

      final corDoProgresso = economia.economizado < 0
          ? cs.error
          : economia.economizado > 0
              ? AppColor.income
              : cs.primary;

      return ResumoCard(
        titulo: 'Economia mensal',
        rotuloDeAbrir: 'Ver as receitas consideradas',
        aoAbrir: () => _abrirLista(context, mes, previstas, receitas: true),
        acoes: [
          AcaoDoCard(
            rotulo: 'Incluir previstas',
            icone: PhosphorIconsLight.clockCountdown,
            ligada: previstas,
            aoEscolher: prefs.alternarIncluirPrevistas,
          ),
          AcaoDoCard(
            rotulo: 'Ocultar card',
            icone: PhosphorIconsLight.eyeSlash,
            aoEscolher: () => prefs.ocultar(CardDoResumo.economia),
          ),
        ],
        filho: mes.esperando
            ? const EsqueletoDoCard(linhas: 2, alturaDoBloco: 148)
            : LayoutBuilder(
                builder: (context, limites) {
                  final arco = _Arco(
                    economia: economia,
                    cor: corDoProgresso,
                    geracao: geracao,
                    dinheiro: _dinheiro,
                  );

                  final lados = _Lados(
                    economia: economia,
                    geracao: geracao,
                    dinheiro: _dinheiro,
                    aoAbrirReceitas: () =>
                        _abrirLista(context, mes, previstas, receitas: true),
                    aoAbrirDespesas: () =>
                        _abrirLista(context, mes, previstas, receitas: false),
                  );

                  // Em fonte grande do sistema a coluna da direita precisa de
                  // mais largura do que sobra ao lado de um arco de 148px.
                  // Abaixo deste limite o card empilha em vez de deixar
                  // "Receitas consideradas" quebrar em quatro linhas.
                  final estreito = limites.maxWidth <
                      300 * MediaQuery.textScalerOf(context).scale(1);

                  if (estreito) {
                    return Column(
                      children: [
                        arco,
                        const SizedBox(height: 18),
                        lados,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      arco,
                      const SizedBox(width: 16),
                      Expanded(child: lados),
                    ],
                  );
                },
              ),
      );
    });
  }

  void _abrirLista(
    BuildContext context,
    SelectedMonthController mes,
    bool previstas, {
    required bool receitas,
  }) {
    final lista = transacoesDaEconomia(
      mes.transacoes,
      mes.mesSelecionado.value,
      receitas: receitas,
      incluirPrevistas: previstas,
    );
    final total =
        lista.fold<double>(0, (acc, t) => acc + t.valor.abs());
    final cs = Theme.of(context).colorScheme;

    abrirFolhaDeTransacoes(
      context,
      titulo: receitas ? 'Receitas consideradas' : 'Despesas consideradas',
      subtitulo: previstas
          ? '${Fmt.fullMonthYear(mes.mesSelecionado.value)} · com as previstas'
          : Fmt.fullMonthYear(mes.mesSelecionado.value),
      transacoes: lista,
      total: total,
      corDoTotal: receitas ? AppColor.income : cs.error,
      icone: (t) => iconeDaCategoria(t.categoria),
      cor: (t) => receitas ? AppColor.income : cs.error,
    );
  }
}

/// O arco com o percentual no meio, e o valor economizado logo abaixo.
class _Arco extends StatelessWidget {
  final EconomiaDoMes economia;
  final Color cor;
  final int geracao;
  final String Function(double) dinheiro;

  const _Arco({
    required this.economia,
    required this.cor,
    required this.geracao,
    required this.dinheiro,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ArcoDeEconomia(
          fracao: economia.fracao,
          corDoProgresso: cor,
          corDoTrilho: cs.outlineVariant,
          geracao: geracao,
          duracao: ResumoTokens.desenho,
          centro: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedSwitcher(
                  duration: ResumoTokens.troca,
                  child: Text(
                    '${economia.percentual}%',
                    key: ValueKey('$geracao|${economia.percentual}'),
                    style: ResumoTokens.valorGrande(cs.onSurface),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'de economia',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ResumoTokens.rotulo(cs).copyWith(fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        QuantiaAnimada(
          texto: dinheiro(economia.economizado),
          geracao: geracao,
          alinhamento: Alignment.center,
          estilo: ResumoTokens.valor(cor).copyWith(fontSize: 19),
        ),
        const SizedBox(height: 2),
        Text('Valor economizado', style: ResumoTokens.rotulo(cs)),
      ],
    );
  }
}

/// As duas linhas da direita: receitas e despesas consideradas, cada uma com o
/// chevron que abre a sua lista.
class _Lados extends StatelessWidget {
  final EconomiaDoMes economia;
  final int geracao;
  final String Function(double) dinheiro;
  final VoidCallback aoAbrirReceitas;
  final VoidCallback aoAbrirDespesas;

  const _Lados({
    required this.economia,
    required this.geracao,
    required this.dinheiro,
    required this.aoAbrirReceitas,
    required this.aoAbrirDespesas,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LinhaConsiderada(
          rotulo: 'Receitas consideradas',
          valor: dinheiro(economia.receitas),
          cor: AppColor.income,
          geracao: geracao,
          aoTocar: aoAbrirReceitas,
        ),
        const SizedBox(height: 4),
        Divider(height: 1, color: cs.outlineVariant),
        const SizedBox(height: 4),
        _LinhaConsiderada(
          rotulo: 'Despesas consideradas',
          valor: dinheiro(economia.despesas),
          cor: cs.error,
          geracao: geracao,
          aoTocar: aoAbrirDespesas,
        ),
      ],
    );
  }
}

class _LinhaConsiderada extends StatelessWidget {
  final String rotulo;
  final String valor;
  final Color cor;
  final int geracao;
  final VoidCallback aoTocar;

  const _LinhaConsiderada({
    required this.rotulo,
    required this.valor,
    required this.cor,
    required this.geracao,
    required this.aoTocar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      label: '$rotulo: $valor. Tocar para ver a lista.',
      excludeSemantics: true,
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      rotulo,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ResumoTokens.rotulo(cs),
                    ),
                    const SizedBox(height: 2),
                    QuantiaAnimada(
                      texto: valor,
                      geracao: geracao,
                      alinhamento: Alignment.centerLeft,
                      estilo: ResumoTokens.valor(cor).copyWith(fontSize: 18),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 22, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

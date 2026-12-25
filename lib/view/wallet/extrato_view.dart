// A aba Extrato: o resumo do mês e os lançamentos por dia, com o saldo ao fim de
// cada um. A conta é de model/wallet/extrato_mensal.dart; aqui só se desenha.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/services/connectivity_service.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/home/components/back_to_top_button.dart';
import 'package:spendify/view/shared/esqueleto.dart';
import 'package:spendify/view/shared/valor_contado.dart';
import 'package:spendify/view/wallet/extrato_filtros.dart';
import 'package:spendify/view/wallet/extrato_linha.dart';
import 'package:spendify/view/wallet/transacoes_screen.dart';

/// Uma linha da lista já achatada: cabeçalho, lançamento ou saldo do dia.
typedef _Item = ({Key chave, WidgetBuilder construir});

class ExtratoView extends StatefulWidget {
  const ExtratoView({super.key});

  @override
  State<ExtratoView> createState() => _ExtratoViewState();
}

class _ExtratoViewState extends State<ExtratoView> {
  final c = ExtratoController.instancia;
  final _topo = GlobalKey();
  final _rolou = ValueNotifier<double>(0);

  @override
  void dispose() {
    _rolou.dispose();
    super.dispose();
  }

  List<_Item> _itens(ExtratoMensal e) => [
        for (final d in c.antigosPrimeiro.value ? e.dias.reversed : e.dias) ...[
          (
            chave: ValueKey(('dia', d.dia)),
            construir: (_) => CabecalhoDoDia(d.dia),
          ),
          for (final (i, l) in d.linhas.indexed)
            (
              chave: ValueKey(Mudancas.instancia.chaveDe(l.t.id!)),
              construir: (_) => LinhaDoExtratoView(
                    linha: l,
                    c: c,
                    primeira: i == 0,
                    // O fio segue até o ponto do saldo.
                    ultima: false,
                  ),
            ),
          (
            chave: ValueKey(('saldo', d.dia)),
            construir: (_) => _SaldoDoDia(d),
          ),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (c.falhou) return NaoCarregou(c);
      final e = c.extrato.value;
      if (c.esperando || e == null) {
        return const Esqueleto.tela(bloco: 72, linhas: 7, altura: 64);
      }
      final itens = _itens(e);
      final onde = {for (final (i, x) in itens.indexed) x.chave: i};

      return Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.axis == Axis.vertical) {
                _rolou.value = n.metrics.pixels;
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: c.atualizar,
              child: CustomScrollView(
                key: const PageStorageKey('extrato'),
                primary: false,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    key: _topo,
                    child: Column(
                      children: [
                        const _SemConexao(),
                        _Resumo(e),
                        if (e.filtrado case final f?) ResumoDoFiltroView(f, c: c),
                      ],
                    ),
                  ),
                  if (itens.isEmpty)
                    SliverToBoxAdapter(child: _vazio(context, e))
                  else
                    SliverPadding(
                      padding:
                          const EdgeInsets.only(bottom: recuoDoBotaoDeCriar),
                      sliver: SliverList.builder(
                        itemCount: itens.length,
                        findChildIndexCallback: (k) => onde[k],
                        itemBuilder: (ctx, i) => KeyedSubtree(
                          key: itens[i].chave,
                          child: itens[i].construir(ctx),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          BotaoVoltarAoTopo(
            deslocamento: _rolou,
            chaveDoTopo: _topo,
            recuoDeBaixo: 88,
          ),
        ],
      );
    });
  }

  Widget _vazio(BuildContext context, ExtratoMensal e) => e.total > 0
      ? NadaAqui(
          icone: PhosphorIconsLight.funnel,
          titulo: 'Nada com estes filtros',
          texto: 'O mês tem ${e.total} '
              '${e.total == 1 ? 'lançamento' : 'lançamentos'}.',
          acao: 'Limpar tudo',
          aoAgir: c.limparFiltros,
        )
      : NadaAqui(
          icone: PhosphorIconsLight.receipt,
          texto: 'Nenhum lançamento em '
              '${Fmt.monthName(c.mesNaTela.value ?? DateTime.now())}',
          acao: 'Adicionar lançamento',
          aoAgir: () => escolherLancamentoNovo(context),
        );
}

/// O que está na tela veio do aparelho.
class _SemConexao extends StatelessWidget {
  const _SemConexao();

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<ConnectivityService>()) return const SizedBox.shrink();
    final rede = Get.find<ConnectivityService>();
    final cs = Theme.of(context).colorScheme;
    return Obx(() => rede.isOnline.value
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: AppDimens.spaceSM),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(PhosphorIconsLight.wifiSlash,
                    size: AppDimens.iconSM, color: cs.onSurfaceVariant),
                const SizedBox(width: AppDimens.spaceSM),
                Flexible(
                  child: Text('Sem conexão. Mostrando o que já estava salvo.',
                      style: AppTypography.caption(cs.onSurfaceVariant)),
                ),
              ],
            ),
          ));
  }
}

class _Resumo extends StatelessWidget {
  final ExtratoMensal e;
  const _Resumo(this.e);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget coluna(String rotulo, double valor, {bool atenuado = false}) =>
        Expanded(
          child: MergeSemantics(
            child: Column(
              children: [
                Text(rotulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.caption(cs.onSurfaceVariant)),
                const SizedBox(height: AppDimens.spaceXXS),
                RepaintBoundary(
                  child: ValorContado(
                    valor: valor,
                    construir: (v) => FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Fmt.money(v),
                        maxLines: 1,
                        style: AppTypography.amountSmall(v < 0
                                ? cs.despesa
                                : atenuado
                                    ? cs.onSurfaceVariant
                                    : cs.onSurface)
                            .copyWith(
                                fontWeight: atenuado ? FontWeight.w500 : null),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Container(
      margin: const EdgeInsets.fromLTRB(
          AppDimens.spaceLG, AppDimens.spaceSM, AppDimens.spaceLG, 0),
      padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.spaceMD, vertical: AppDimens.spaceMD),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppDimens.radiusXXXL),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          coluna('Inicial', e.inicial),
          const SizedBox(width: AppDimens.spaceSM),
          coluna('Saldo atual', e.atual),
          const SizedBox(width: AppDimens.spaceSM),
          coluna('Previsto', e.previsto, atenuado: true),
        ],
      ),
    );
  }
}

class _SaldoDoDia extends StatelessWidget {
  final DiaDoExtrato d;
  const _SaldoDoDia(this.d);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(eixoDaLinha - 4, AppDimens.spaceXS,
            AppDimens.spaceLG, AppDimens.spaceSM),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: cs.onSurfaceVariant, shape: BoxShape.circle),
            ),
            const SizedBox(width: AppDimens.spaceXXXL),
            Text('Saldo', style: AppTypography.caption(cs.onSurfaceVariant)),
            const SizedBox(width: AppDimens.spaceSM),
            Expanded(
              child: ValorContado(
                valor: d.saldo,
                construir: (v) => Text(
                  Fmt.money(v),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppTypography.bodySemiBoldTabular(v < 0
                          ? cs.despesa
                          : d.comPendentes
                              ? cs.onSurfaceVariant
                              : cs.onSurface)
                      .copyWith(
                          fontWeight: d.comPendentes ? FontWeight.w500 : null),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

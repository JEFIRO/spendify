// Tela de demonstração do resumo mensal: cabeçalho fixo no topo e, abaixo, só
// a lista rolando. É a tela que `lib/main_monthly.dart` abre, com a fonte
// mockada; a tela de verdade do app é a home mesclada.
//
// Nada aqui guarda o mês. O cabeçalho e a lista leem o mesmo
// SelectedMonthController, que é a fonte única de verdade.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/view/monthly/monthly_summary_header.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';
import 'package:spendify/view/monthly/monthly_transaction_list.dart';

class MonthlyScreen extends StatefulWidget {
  /// Fonte dos dados. Nula usa o ledger real; a demonstração injeta o mock.
  final MonthlySource? fonte;

  const MonthlyScreen({super.key, this.fonte});

  @override
  State<MonthlyScreen> createState() => _MonthlyScreenState();
}

class _MonthlyScreenState extends State<MonthlyScreen> {
  late final SelectedMonthController ctrl;

  final ScrollController _scroll = ScrollController();

  /// Uma chave por transação, para rolar até a linha certa quando o usuário
  /// toca num ponto do gráfico.
  final Map<String, GlobalKey> _chaves = {};

  @override
  void initState() {
    super.initState();
    // Registra aqui, e não num `late` inicializado no build: o cabeçalho faz
    // Get.find no seu próprio build, que roda antes de qualquer Obx desta
    // tela. Com o `late` preguiçoso o controlador ainda não existia.
    ctrl = Get.isRegistered<SelectedMonthController>()
        ? Get.find<SelectedMonthController>()
        : Get.put(
            SelectedMonthController(fonte: widget.fonte),
            permanent: true,
          );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _chaveDe(String id) => _chaves.putIfAbsent(id, () => GlobalKey());

  /// Rola até a transação tocada no gráfico. `ensureVisible` em vez de um
  /// offset calculado: a altura de cada grupo varia com a quantidade de itens
  /// do dia, então só o próprio widget sabe onde está.
  Future<void> _irAte(String id) async {
    await WidgetsBinding.instance.endOfFrame;
    final ctx = _chaves[id]?.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(
      ctx,
      alignment: 0.25,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MonthlyPalette.of(context).fundo,
      body: Column(
        children: [
          // ── Topo fixo ──────────────────────────────────────────────────
          MonthlySummaryHeader(onTocarPonto: _irAte),

          // ── Abaixo, rolável ────────────────────────────────────────────
          Expanded(
            child: Obx(() {
              if (ctrl.carregando.value && ctrl.transacoes.isEmpty) {
                return const ListaCarregando();
              }
              if (ctrl.transacoes.isEmpty) {
                return ListaVazia(mes: ctrl.mesSelecionado.value);
              }

              return AnimatedSwitcher(
                duration: MonthlyTokens.trocaDeMes,
                switchInCurve: MonthlyTokens.easeTroca,
                child: ListView(
                  key: ValueKey(ctrl.geracao.value),
                  controller: _scroll,
                  padding: const EdgeInsets.only(top: 8, bottom: 32),
                  children: gruposDeTransacoes(
                    ctrl: ctrl,
                    chaveDe: _chaveDe,
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

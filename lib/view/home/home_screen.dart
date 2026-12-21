import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/view/monthly/monthly_summary_header.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';
import 'package:spendify/view/monthly/monthly_transaction_list.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/controller/walkthrough_controller.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/services/insights_service.dart';
import 'package:spendify/view/wallet/add_transaction_screen.dart';
import 'package:shimmer/shimmer.dart';
import 'package:spendify/view/wallet/sms_import_screen.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/config/feature_flags.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeController ctrl;
  late final SelectedMonthController mes;

  /// Uma chave por transação, para o toque num ponto do gráfico rolar até a
  /// linha correspondente da lista.
  final Map<String, GlobalKey> _chaves = {};

  @override
  void initState() {
    super.initState();
    ctrl = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>()
        : Get.put(HomeController());
    if (!Get.isRegistered<TransactionController>()) {
      Get.put(TransactionController());
    }
    // Registrado aqui, antes do primeiro build: o cabeçalho faz Get.find no
    // próprio build dele.
    mes = Get.isRegistered<SelectedMonthController>()
        ? Get.find<SelectedMonthController>()
        : Get.put(SelectedMonthController(), permanent: true);
  }

  GlobalKey _chaveDe(String id) => _chaves.putIfAbsent(id, () => GlobalKey());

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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    ));

    final fundo = isDark ? AppColor.darkBg : AppColor.lightBg;

    return Scaffold(
      backgroundColor: fundo,
      body: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                // ── App bar do mês ─────────────────────────────────────────
                // A barra com ‹ Dezembro › é a app bar desta tela: fica. O
                // corpo (valores e gráfico) encolhe e desaparece conforme o
                // usuário rola, devolvendo a altura para a lista.
                _AppBarDoMes(
                  ctrl: mes,
                  fundo: fundo,
                  onTocarPonto: _irAte,
                  valoresVisiveis: ctrl.isAmountVisible,
                ),

                // Saudação, saldo consolidado e o botão de ocultar valores —
                // tudo isto já existia e continua existindo.
                SliverToBoxAdapter(child: _Header(isDark: isDark, ctrl: ctrl)),

                // Do mês selecionado
                SliverToBoxAdapter(
                  child: _MonthSummary(isDark: isDark, ctrl: ctrl, mes: mes),
                ),

                // Do agora — não seguem o mês do cabeçalho
                SliverToBoxAdapter(
                  child: _SeparadorDoAgora(isDark: isDark),
                ),
                SliverToBoxAdapter(
                  child: _InsightsStrip(isDark: isDark, ctrl: ctrl),
                ),
                SliverToBoxAdapter(child: _BudgetAlertsBanner(isDark: isDark)),
                SliverToBoxAdapter(child: _UrgentGoalsBanner(isDark: isDark)),

                // De volta ao mês selecionado: os lançamentos
                Obx(() {
                  if (mes.carregando.value && mes.transacoes.isEmpty) {
                    return const SliverToBoxAdapter(child: ListaCarregando());
                  }
                  if (mes.transacoes.isEmpty) {
                    return SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        child: ListaVazia(mes: mes.mesSelecionado.value),
                      ),
                    );
                  }
                  return SliverList.list(
                    children:
                        gruposDeTransacoes(ctrl: mes, chaveDe: _chaveDe),
                  );
                }),

                const SliverToBoxAdapter(child: SizedBox(height: 120)),
              ],
      ),
    );
  }
}

/// App bar desta tela. A barra do mês fica fixa no topo; os valores e o
/// gráfico encolhem e somem conforme a rolagem desce.
///
/// Não uso FlexibleSpaceBar: ela faz paralaxe com o fundo, e aqui o que se
/// quer é o corpo perder altura ancorado no topo, sem escorregar. O
/// LayoutBuilder entrega a altura corrente da app bar e o resto é regra de
/// três entre a altura recolhida e a expandida.
class _AppBarDoMes extends StatelessWidget {
  final SelectedMonthController ctrl;
  final Color fundo;
  final ValueChanged<String>? onTocarPonto;
  final RxBool? valoresVisiveis;

  const _AppBarDoMes({
    required this.ctrl,
    required this.fundo,
    this.onTocarPonto,
    this.valoresVisiveis,
  });

  @override
  Widget build(BuildContext context) {
    final recuoDoTopo = MediaQuery.of(context).padding.top;
    final recolhida = recuoDoTopo + MonthlyTokens.alturaBarra;
    final expandida = recolhida + MonthlySummaryBody.altura;

    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      backgroundColor: fundo,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: MonthlyTokens.alturaBarra,
      expandedHeight: expandida - recuoDoTopo,
      flexibleSpace: LayoutBuilder(
        builder: (context, limites) {
          // 1 = totalmente aberta, 0 = recolhida na barra do mês.
          final abertura = ((limites.maxHeight - recolhida) /
                  (expandida - recolhida))
              .clamp(0.0, 1.0);

          return Container(
            color: fundo,
            child: Column(
              children: [
                SizedBox(height: recuoDoTopo),
                MonthlyTopBar(ctrl: ctrl),
                Expanded(
                  // ClipRect + OverflowBox: o corpo mantém a altura natural e
                  // fica ancorado no topo enquanto a janela diminui, em vez de
                  // ser espremido e deformar o gráfico.
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: MonthlySummaryBody.altura,
                      child: Opacity(
                        // Some mais depressa do que encolhe, para não ficar
                        // uma faixa de gráfico cortada pendurada na barra.
                        opacity: (abertura * 1.6).clamp(0.0, 1.0),
                        child: MonthlySummaryBody(
                          ctrl: ctrl,
                          onTocarPonto: onTocarPonto,
                          valoresVisiveis: valoresVisiveis,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Divide o que é do mês escolhido do que é do agora. Sem esta linha, insights
/// e alertas pareceriam filtrados pelo mês do cabeçalho — e não são: alerta de
/// orçamento e prazo de meta falam do presente, não de dezembro passado.
class _SeparadorDoAgora extends StatelessWidget {
  final bool isDark;
  const _SeparadorDoAgora({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final cor = isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
    final linha = isDark ? AppColor.darkBorder : AppColor.lightBorder;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 4),
      child: Row(
        children: [
          Text('AGORA',
              style: AppTypography.label(cor)),
          const SizedBox(width: 12),
          Expanded(child: Container(height: 1, color: linha)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header — greeting, balance, visibility toggle
// ─────────────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final bool isDark;
  final HomeController ctrl;
  const _Header({required this.isDark, required this.ctrl});

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
        final now = DateTime.now();
    final greeting = now.hour < 12
        ? 'Bom dia'
        : now.hour < 17
            ? 'Boa tarde'
            : 'Boa noite';

    // top: false — este bloco nao esta mais no topo da tela. O cabecalho do
    // mes ja consumiu o recuo da barra de status; reaplicar aqui abria um vao
    // morto entre o grafico e a saudacao.
    return SafeArea(
      top: false,
      bottom: false,
      child: Obx(() {
        final name = ctrl.userName.value;
        final first = name.split(' ').first;
        final visible = ctrl.isAmountVisible.value;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Showcase(
              key: Get.find<WalkthroughController>().balanceKey,
              title: 'O mês manda na tela',
              description:
                  'Saldo, gráfico e lançamentos seguem o mês escolhido lá em '
                  'cima. Toque no olho para ocultar os valores.',
              tooltipBackgroundColor: AppColor.primary,
              textColor: Colors.white,
              titleTextStyle: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
              descTextStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 13,
                height: 1.5,
              ),
              targetShapeBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        first.isEmpty ? greeting : '$greeting, $first',
                        style: TextStyle(color: textMuted, fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Suas finanças',
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  // Importação por SMS — FeatureFlags.smsImport
                  if (FeatureFlags.smsImport)
                  GestureDetector(
                    onTap: () => Get.to(() => const SmsImportScreen(),
                        transition: Transition.fadeIn),
                    child: Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColor.darkCard
                            : const Color(0xFFF4F4F5),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: PhosphorIcon(
                          PhosphorIconsLight.chatCircleText,
                          color: textMuted,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: ctrl.toggleVisibility,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColor.darkCard
                            : const Color(0xFFF4F4F5),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: PhosphorIcon(
                          visible
                              ? PhosphorIconsLight.eye
                              : PhosphorIconsLight.eyeSlash,
                          color: textMuted,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
            const SizedBox(height: 20),
            Divider(height: 1, color: divColor),
          ],
        );
      }),
    );
  }
}

class _MonthSummary extends StatelessWidget {
  final bool isDark;
  final HomeController ctrl;
  final SelectedMonthController mes;
  const _MonthSummary({
    required this.isDark,
    required this.ctrl,
    required this.mes,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    return Obx(() {
      if (mes.carregando.value && mes.transacoes.isEmpty) {
        return _MonthSummaryShimmer(isDark: isDark);
      }

      // Os numeros vem do mes selecionado no cabecalho, nao de DateTime.now().
      // Era o unico jeito de a tela inteira falar do mesmo mes.
      final visivel = ctrl.isAmountVisible.value;
      String dinheiro(double v) => visivel
          ? '${ctrl.currencySymbol.value}${Fmt.integer(v)}'
          : '${ctrl.currencySymbol.value} •••';

      final monthName = Fmt.monthName(mes.mesSelecionado.value);
      final txCount = mes.transacoes.length;
      final monthSpent = mes.despesasDoMes.value;
      final monthIncome = mes.receitasDoMes.value;
      final saved = monthIncome - monthSpent;
      
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              children: [
                Text('Resumo de $monthName',
                    style: TextStyle(
                        color: textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDark ? AppColor.darkCard : const Color(0xFFF4F4F5),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    txCount == 1 ? '1 lançamento' : '$txCount lançamentos',
                    style: TextStyle(color: textMuted, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _MiniStat(
                  icon: PhosphorIconsLight.arrowUp,
                  label: 'Recebido',
                  value: dinheiro(monthIncome),
                  color: AppColor.income,
                  isDark: isDark,
                ),
                _MiniStat(
                  icon: PhosphorIconsLight.arrowDown,
                  label: 'Gasto',
                  value: dinheiro(monthSpent),
                  color: AppColor.expense,
                  isDark: isDark,
                ),
                _MiniStat(
                  icon: PhosphorIconsLight.piggyBank,
                  label: saved >= 0 ? 'Guardado' : 'Acima',
                  value: dinheiro(saved.abs()),
                  color: saved >= 0 ? AppColor.income : AppColor.expense,
                  isDark: isDark,
                ),
              ],
            ),
          ),
          // ── Monthly budget bar ──────────────────────────────
          if (ctrl.monthlyBudget.value > 0) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _BudgetBar(
                spent: monthSpent,
                budget: ctrl.monthlyBudget.value,
                sym: ctrl.currencySymbol.value,
                isDark: isDark,
                oculto: !visivel,
              ),
            ),
          ],
          const SizedBox(height: 20),
          Showcase(
            key: Get.find<WalkthroughController>().quickActionsKey,
            title: 'Registre rápido',
            description:
                'Toque para lançar uma despesa ou receita em segundos, com categoria e observação.',
            tooltipBackgroundColor: AppColor.primary,
            textColor: Colors.white,
            titleTextStyle: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
            descTextStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
              height: 1.5,
            ),
            targetShapeBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickAction(
                      label: 'Despesa',
                      color: AppColor.expense,
                      onTap: () => Get.to(() =>
                          const AddTransactionScreen(initialType: 'expense')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickAction(
                      label: 'Receita',
                      color: AppColor.income,
                      onTap: () => Get.to(() =>
                          const AddTransactionScreen(initialType: 'income')),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Month summary shimmer skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _MonthSummaryShimmer extends StatelessWidget {
  final bool isDark;
  const _MonthSummaryShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final base = isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF4F4F5);
    final highlight =
        isDark ? const Color(0xFF2A2A3E) : const Color(0xFFE4E4E7);
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title row
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              children: [
                Container(
                    height: 14,
                    width: 120,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6))),
                const Spacer(),
                Container(
                    height: 20,
                    width: 52,
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(100))),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // 3 mini-stat boxes
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: List.generate(
                  3,
                  (i) => Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: i < 2 ? 12 : 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                  height: 11,
                                  width: 50,
                                  decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(5))),
                              const SizedBox(height: 5),
                              Container(
                                  height: 13,
                                  width: 64,
                                  decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(5))),
                            ],
                          ),
                        ),
                      )),
            ),
          ),
          const SizedBox(height: 20),
          // Quick action buttons
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                    child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10)))),
                const SizedBox(width: 10),
                Expanded(
                    child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10)))),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  final double spent;
  final double budget;
  final String sym;
  final bool isDark;
  final bool oculto;

  const _BudgetBar({
    required this.spent,
    required this.budget,
    required this.sym,
    required this.isDark,
    this.oculto = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (spent / budget).clamp(0.0, 1.0);
    final isOver = spent > budget;
    final barColor = isOver
        ? AppColor.expense
        : pct >= 0.8
            ? AppColor.warning
            : AppColor.income;
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textMuted =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
    final trackColor = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Orçamento do mês',
                  style: TextStyle(
                      color: textMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
              const Spacer(),
              Text(
                oculto
                    ? (isOver ? 'acima do limite' : 'dentro do limite')
                    : isOver
                        ? '$sym${Fmt.integer(spent - budget)} acima'
                        : 'restam $sym${Fmt.integer(budget - spent)}',
                style: TextStyle(
                    color: barColor, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              backgroundColor:
                  isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(oculto ? '$sym ••• gastos' : '$sym${Fmt.integer(spent)} gastos',
                  style: TextStyle(color: textMuted, fontSize: 11)),
              const Spacer(),
              Text(oculto ? 'de $sym •••' : 'de $sym${Fmt.integer(budget)}',
                  style: TextStyle(
                      color: textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final PhosphorIconData icon;
  final String label;
  final String value;
  final Color color;
  final bool isDark;

  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PhosphorIcon(icon, size: 11, color: color),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(color: textMuted, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.15)),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Insights shimmer skeleton
// ─────────────────────────────────────────────────────────────────────────────

class _InsightsShimmer extends StatelessWidget {
  final bool isDark;
  const _InsightsShimmer({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final base = isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF4F4F5);
    final highlight =
        isDark ? const Color(0xFF2A2A3E) : const Color(0xFFE4E4E7);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Container(
                height: 14,
                width: 70,
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6))),
          ),
          SizedBox(
            height: 148,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: 3,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, __) => Container(
                width: 240,
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: divColor),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Insights strip — horizontally scrollable insight cards
// ─────────────────────────────────────────────────────────────────────────────

class _InsightsStrip extends StatelessWidget {
  final bool isDark;
  final HomeController ctrl;
  const _InsightsStrip({required this.isDark, required this.ctrl});

  void _showInsightSheet(BuildContext context, Insight insight, bool isDark) {
    final bg = isDark ? AppColor.darkSurface : Colors.white;
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final accent = insight.accentColor;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColor.darkBorder : const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 20),
            // emoji + badge row
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(insight.emoji,
                        style: const TextStyle(fontSize: 22)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    insight.title,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // full body text — no maxLines limit
            Text(
              insight.body,
              style: TextStyle(
                color: textMuted,
                fontSize: 14,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 24),
            // close button
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Entendi',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w600,
                    )),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    SavingsController? savingsCtrl;
    try {
      savingsCtrl = Get.find<SavingsController>();
    } catch (_) {}

    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);

    return Obx(() {
      if (ctrl.isOverviewLoading.value && ctrl.allTransactions.isEmpty) {
        return _InsightsShimmer(isDark: isDark);
      }

      if (!FeatureFlags.autoInsights) return const SizedBox.shrink();

      final insights = InsightsService.compute(
        allTransactions: ctrl.allTransactions.toList(),
        monthlyBudget: ctrl.monthlyBudget.value,
        sym: ctrl.currencySymbol.value,
        savingsGoals: savingsCtrl?.goals.toList() ?? [],
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text('Análises',
                style: TextStyle(
                    color: textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ),
          SizedBox(
            height: 148,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: insights.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => _showInsightSheet(context, insights[i], isDark),
                child: _InsightCard(insight: insights[i], isDark: isDark),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

class _InsightCard extends StatelessWidget {
  final Insight insight;
  final bool isDark;
  const _InsightCard({required this.insight, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final accent = insight.accentColor;
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textMuted =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;

    final typeLabel = switch (insight.type) {
      InsightType.warning => 'Atenção',
      InsightType.positive => 'Tranquilo',
      InsightType.info => 'Aviso',
    };

    return Container(
      width: 240,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.3), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: Text(insight.emoji, style: const TextStyle(fontSize: 15)),
                ),
              ),
              const Spacer(),
              if (insight.stat != null)
                Text(
                  insight.stat!,
                  style: TextStyle(
                    color: accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    typeLabel,
                    style: TextStyle(
                        color: accent, fontSize: 10, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            insight.title,
            style: TextStyle(
              color: textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Text(
              insight.body,
              style: TextStyle(
                color: textMuted,
                fontSize: 11,
                height: 1.45,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (insight.progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(
                value: insight.progress,
                minHeight: 4,
                backgroundColor: accent.withValues(alpha: 0.1),
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Budget limits banner — shows at-risk category limits (≥75% spent)
// ─────────────────────────────────────────────────────────────────────────────

class _BudgetAlertsBanner extends StatelessWidget {
  final bool isDark;
  const _BudgetAlertsBanner({required this.isDark});

  static const _catColors = {
    'Alimentação': Color(0xFFEAB308),
    'Mercado': Color(0xFF22C55E),
    'Transporte': Color(0xFF8B5CF6),
    'Contas': Color(0xFFF97316),
    'Saúde': Color(0xFFEF4444),
    'Carro': Color(0xFF6366F1),
    'Compras': Color(0xFFEC4899),
    'Lazer': Color(0xFF14B8A6),
    'Investimentos': Color(0xFF3B82F6),
    'Educação': Color(0xFF8B5CF6),
    'Viagem': Color(0xFF06B6D4),
    'Presentes': Color(0xFFFF7849),
    'Assinaturas': Color(0xFFA855F7),
    'Outros': Color(0xFF71717A),
    'All': AppColor.primary,
  };

  static PhosphorIconData _catIcon(String category) {
    switch (category) {
      case 'Alimentação':
        return PhosphorIconsLight.forkKnife;
      case 'Mercado':
        return PhosphorIconsLight.shoppingCart;
      case 'Transporte':
        return PhosphorIconsLight.bus;
      case 'Carro':
        return PhosphorIconsLight.car;
      case 'Compras':
        return PhosphorIconsLight.bag;
      case 'Contas':
        return PhosphorIconsLight.lightning;
      case 'Saúde':
        return PhosphorIconsLight.pill;
      case 'Lazer':
        return PhosphorIconsLight.filmSlate;
      case 'Viagem':
        return PhosphorIconsLight.airplane;
      case 'Investimentos':
        return PhosphorIconsLight.trendUp;
      case 'Educação':
        return PhosphorIconsLight.graduationCap;
      case 'Assinaturas':
        return PhosphorIconsLight.receipt;
      case 'Presentes':
        return PhosphorIconsLight.gift;
      case 'Outros':
        return PhosphorIconsLight.tag;
      default:
        return PhosphorIconsLight.chartBar;
    }
  }

  @override
  Widget build(BuildContext context) {
    GoalsController goalsCtrl;
    try {
      goalsCtrl = Get.find<GoalsController>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final trackColor = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    final sym = Get.find<HomeController>().currencySymbol.value;
    
    return Obx(() {
      final atRisk = goalsCtrl.goals.where((g) {
        final spent = goalsCtrl.currentSpending(g);
        return g.limitAmount > 0 && spent / g.limitAmount >= 0.75;
      }).toList()
        ..sort((a, b) {
          final pa = goalsCtrl.currentSpending(a) / a.limitAmount;
          final pb = goalsCtrl.currentSpending(b) / b.limitAmount;
          return pb.compareTo(pa); // highest % first
        });

      if (atRisk.isEmpty) return const SizedBox.shrink();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text('Alertas de orçamento',
                style: TextStyle(
                    color: textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ),
          ...atRisk.map((g) {
            final spent = goalsCtrl.currentSpending(g);
            final pct = (spent / g.limitAmount).clamp(0.0, 1.0);
            final isOver = spent >= g.limitAmount;
            final barColor = isOver
                ? AppColor.expense
                : pct >= 0.9
                    ? AppColor.warning
                    : AppColor.income;
            final catColor = _catColors[g.category] ?? AppColor.primary;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: barColor.withValues(alpha: 0.35), width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: PhosphorIcon(
                              _catIcon(g.category),
                              size: 15,
                              color: catColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            g.category == 'All' ? 'Total gasto' : g.category,
                            style: TextStyle(
                                color: textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: barColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Text(
                            isOver
                                ? 'Acima do limite'
                                : '${(pct * 100).toInt()}% used',
                            style: TextStyle(
                                color: barColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 5,
                        backgroundColor: trackColor,
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          '$sym${Fmt.integer(spent)} spent',
                          style: TextStyle(color: textMuted, fontSize: 11),
                        ),
                        const Spacer(),
                        Text(
                          'de $sym${Fmt.integer(g.limitAmount)} ${g.period == 'monthly' ? 'por mês' : 'por semana'}',
                          style: TextStyle(
                              color: textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Urgent savings goals banner
// ─────────────────────────────────────────────────────────────────────────────

class _UrgentGoalsBanner extends StatelessWidget {
  final bool isDark;
  const _UrgentGoalsBanner({required this.isDark});

  @override
  Widget build(BuildContext context) {
    SavingsController savingsCtrl;
    try {
      savingsCtrl = Get.find<SavingsController>();
    } catch (_) {
      return const SizedBox.shrink();
    }

    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);

    return Obx(() {
      final goals = savingsCtrl.goals.toList(); // trigger reactivity
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final urgent = goals.where((g) {
        if (g.targetDate == null) return false;
        if (g.savedAmount >= g.targetAmount) return false;
        final deadline = DateTime(
            g.targetDate!.year, g.targetDate!.month, g.targetDate!.day);
        final daysLeft = deadline.difference(today).inDays;
        return daysLeft >= 0 && daysLeft <= 7;
      }).toList()
        ..sort((a, b) {
          final da = DateTime(
              a.targetDate!.year, a.targetDate!.month, a.targetDate!.day);
          final db = DateTime(
              b.targetDate!.year, b.targetDate!.month, b.targetDate!.day);
          return da.compareTo(db);
        });

      if (urgent.isEmpty) return const SizedBox.shrink();

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Text('Prazos próximos',
                style: TextStyle(
                    color: textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ),
          ...urgent.map((g) => _UrgentGoalTile(goal: g, isDark: isDark)),
          const SizedBox(height: 8),
          Divider(height: 1, color: divColor),
        ],
      );
    });
  }
}

class _UrgentGoalTile extends StatelessWidget {
  final SavingsGoal goal;
  final bool isDark;
  const _UrgentGoalTile({required this.goal, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final trackColor = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);
    final sym = Get.find<HomeController>().currencySymbol.value;
    
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final deadline = DateTime(
        goal.targetDate!.year, goal.targetDate!.month, goal.targetDate!.day);
    final daysLeft = deadline.difference(today).inDays;

    final urgencyColor = daysLeft == 0
        ? AppColor.expense
        : daysLeft == 1
            ? AppColor.warning
            : AppColor.primary;

    final urgencyLabel = daysLeft == 0
        ? 'Vence hoje'
        : daysLeft == 1
            ? 'Vence amanhã'
            : '$daysLeft days left';

    final pct = (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0);
    final remaining = goal.targetAmount - goal.savedAmount;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: urgencyColor.withValues(alpha: 0.35), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(goal.emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(goal.name,
                      style: TextStyle(
                          color: textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: urgencyColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(urgencyLabel,
                      style: TextStyle(
                          color: urgencyColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 5,
                backgroundColor: trackColor,
                valueColor: AlwaysStoppedAnimation<Color>(urgencyColor),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text('${(pct * 100).toInt()}% funded',
                    style: TextStyle(color: textMuted, fontSize: 11)),
                const Spacer(),
                Text('$sym${Fmt.integer(remaining)} to go',
                    style: TextStyle(
                        color: urgencyColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

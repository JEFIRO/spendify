import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/model/categories_model.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/model/spending_goal_model.dart';
import 'package:spendify/utils/utils.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/config/feature_flags.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/shared/esqueleto.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GOALS SCREEN
// Two-tab design inspired by Five Cents Monthly Budget:
//   Tab 1 — Budget: category spending limits with summary overview
//   Tab 2 — Savings: goal-based savings tracker
// ─────────────────────────────────────────────────────────────────────────────

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController =
        TabController(length: FeatureFlags.savingsGoals ? 2 : 1, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() => _tabIndex = _tabController.index);
      }
    });
    if (!Get.isRegistered<SavingsController>()) {
      Get.put(SavingsController());
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final tabBorder = isDark ? AppColor.darkBorder : AppColor.lightBorder;

    final spendingC = Get.find<GoalsController>();
    final savingsC = Get.find<SavingsController>();

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text('Metas', style: AppTypography.heading2(textPrimary)),
        actions: [
          IconButton(
            tooltip: _tabIndex == 0 ? 'Adicionar limite' : 'Nova meta de poupança',
            onPressed: () {
              HapticFeedback.lightImpact();
              if (_tabIndex == 0) {
                _showAddBudgetSheet(context, spendingC);
              } else {
                _showAddSavingsSheet(context, savingsC);
              }
            },
            icon: const PhosphorIcon(PhosphorIconsLight.plusCircle),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColor.primary,
          indicatorWeight: 2,
          labelColor: AppColor.primary,
          unselectedLabelColor:
              isDark ? AppColor.textSecondary : AppColor.lightTextSecondary,
          labelStyle: AppTypography.bodySemiBold(AppColor.primary),
          unselectedLabelStyle: AppTypography.body(
              isDark ? AppColor.textSecondary : AppColor.lightTextSecondary),
          dividerColor: tabBorder,
          tabs: [
            const Tab(text: 'Orçamento'),
            if (FeatureFlags.savingsGoals) const Tab(text: 'Poupança'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _BudgetTab(controller: spendingC, isDark: isDark),
          if (FeatureFlags.savingsGoals)
            _SavingsTab(controller: savingsC, isDark: isDark),
        ],
      ),
    );
  }

  void _showAddBudgetSheet(BuildContext ctx, GoalsController controller) {
    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddBudgetSheet(controller: controller),
    );
  }

  void _showAddSavingsSheet(BuildContext ctx, SavingsController controller) {
    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddSavingsSheet(controller: controller),
    );
  }
}

// ── Budget Tab ────────────────────────────────────────────────────────────────

class _BudgetTab extends StatelessWidget {
  final GoalsController controller;
  final bool isDark;

  const _BudgetTab({required this.controller, required this.isDark});

  /// This month's total expenses computed from allTransactions.
  double _thisMonthExpense(HomeController hc) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    return hc.allTransactions.where((t) {
      if (t['type'] != 'expense') return false;
      final d = t['parsedDate'] as DateTime?;
      if (d == null) return false;
      return !d.isBefore(start) && !d.isAfter(end);
    }).fold(0.0, (sum, t) => sum + double.parse(t['amount'].toString()));
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textSecondary =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
    final cardBg = isDark ? AppColor.darkCard : AppColor.lightSurface;
    final dividerColor = isDark ? AppColor.darkBorder : AppColor.lightBorder;

    final hc = Get.find<HomeController>();

    return Obx(() {
      if (controller.esperando) {
        return const Esqueleto.tela(
            bloco: 150, altura: 96, margem: EdgeInsets.all(AppDimens.spaceLG));
      }

      final monthlyBudget = hc.monthlyBudget.value;
      final hasMonthlyBudget = monthlyBudget > 0;
      final hasGoals = controller.goals.isNotEmpty;

      // If nothing to show at all
      if (!hasMonthlyBudget && !hasGoals) {
        return _EmptyView(
          icon: PhosphorIconsLight.wallet,
          title: 'Nenhum limite definido',
          subtitle:
              'Defina um orçamento mensal nas preferências, ou crie limites por categoria aqui.',
          cta: 'Toque no + para criar · Arraste para excluir',
          textPrimary: textPrimary,
          textSecondary: textSecondary,
        );
      }

      // Compute category-limit totals
      double totalLimit = 0;
      double totalSpent = 0;
      for (final g in controller.goals) {
        totalLimit += g.limitAmount;
        totalSpent += controller.currentSpending(g);
      }
      final totalProgress =
          totalLimit > 0 ? (totalSpent / totalLimit).clamp(0.0, 1.0) : 0.0;

      final monthExpense = _thisMonthExpense(hc);

      return RefreshIndicator(
        onRefresh: controller.atualizar,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 100),
          children: [
            // ── Monthly budget overview card (from onboarding/prefs) ──────
            if (hasMonthlyBudget)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppDimens.spaceLG, AppDimens.spaceLG, AppDimens.spaceLG, 0),
                child: _MonthlyBudgetCard(
                  budget: monthlyBudget,
                  spent: monthExpense,
                  isDark: isDark,
                ),
              ),

            // ── Category limits summary card ──────────────────────────────
            if (hasGoals) ...[
              Padding(
                padding: const EdgeInsets.all(AppDimens.spaceLG),
                child: _BudgetSummaryCard(
                  totalLimit: totalLimit,
                  totalSpent: totalSpent,
                  totalProgress: totalProgress,
                  isDark: isDark,
                ),
              ),
              // Category rows
              Container(
                clipBehavior: Clip.antiAlias,
                margin:
                    const EdgeInsets.symmetric(horizontal: AppDimens.spaceLG),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(AppDimens.radiusXL),
                  border: Border.all(color: dividerColor),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < controller.goals.length; i++) ...[
                      _BudgetRow(
                        goal: controller.goals[i],
                        controller: controller,
                        isDark: isDark,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                      if (i < controller.goals.length - 1)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: dividerColor,
                          indent: AppDimens.spaceLG + 36 + AppDimens.spaceMD,
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppDimens.spaceLG),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppDimens.spaceLG),
                child: Text(
                  'Arraste a linha para a esquerda para excluir o limite.',
                  style: AppTypography.caption(isDark
                      ? AppColor.textTertiary
                      : AppColor.lightTextTertiary),
                  textAlign: TextAlign.center,
                ),
              ),
            ] else if (hasMonthlyBudget) ...[
              // Has monthly budget but no category limits
              const SizedBox(height: AppDimens.spaceLG),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppDimens.spaceLG),
                child: Text(
                  'Toque no + para criar limites por categoria.',
                  style: AppTypography.caption(isDark
                      ? AppColor.textTertiary
                      : AppColor.lightTextTertiary),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}

// ── Budget Summary Card (Five Cents hero header) ──────────────────────────────

class _BudgetSummaryCard extends StatelessWidget {
  final double totalLimit;
  final double totalSpent;
  final double totalProgress;
  final bool isDark;

  const _BudgetSummaryCard({
    required this.totalLimit,
    required this.totalSpent,
    required this.totalProgress,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
        final remaining = totalLimit - totalSpent;
    final isOver = remaining < 0;
    final barColor = totalProgress >= 1.0
        ? AppColor.expense
        : totalProgress >= 0.8
            ? AppColor.warning
            : AppColor.income;
    final monthName = Fmt.fullMonthYear(DateTime.now());

    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF9F9FB);
    final border = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);

    return Container(
      padding: const EdgeInsets.all(AppDimens.spaceXL),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDimens.radiusXL),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PhosphorIcon(PhosphorIconsLight.calendar,
                  color: textMuted, size: AppDimens.iconSM),
              const SizedBox(width: AppDimens.spaceXS),
              Text(monthName, style: AppTypography.caption(textMuted)),
            ],
          ),
          const SizedBox(height: AppDimens.spaceXL),
          Row(
            children: [
              Expanded(
                child: _SummaryCol(
                  label: 'Orçado',
                  value:
                      '${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(totalLimit)}',
                  color: textPrimary,
                ),
              ),
              Expanded(
                child: _SummaryCol(
                  label: 'Gasto',
                  value:
                      '${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(totalSpent)}',
                  color: textPrimary,
                ),
              ),
              Expanded(
                child: _SummaryCol(
                  label: isOver ? 'Excedeu em' : 'Restante',
                  value:
                      '${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(remaining.abs())}',
                  color: isOver ? AppColor.expense : AppColor.income,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.spaceXL),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
            child: LinearProgressIndicator(
              value: totalProgress,
              minHeight: 5,
              backgroundColor: barColor.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: AppDimens.spaceXS),
          Text(
            '${(totalProgress * 100).toStringAsFixed(0)}% do limite total usado',
            style: AppTypography.label(textMuted),
          ),
        ],
      ),
    );
  }
}

class _SummaryCol extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryCol({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.label(color.withValues(alpha: 0.5))),
        const SizedBox(height: AppDimens.spaceXXS),
        Text(value,
            style: AppTypography.bodySemiBold(color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ],
    );
  }
}

// ── Monthly Budget Card (from onboarding/preferences) ────────────────────────

class _MonthlyBudgetCard extends StatelessWidget {
  final double budget;
  final double spent;
  final bool isDark;

  const _MonthlyBudgetCard({
    required this.budget,
    required this.spent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
        final sym = Get.find<HomeController>().currencySymbol.value;
    final remaining = budget - spent;
    final isOver = remaining < 0;
    final progress = (spent / budget).clamp(0.0, 1.0);
    final barColor = progress >= 1.0
        ? AppColor.expense
        : progress >= 0.8
            ? AppColor.warning
            : AppColor.income;

    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF9F9FB);
    final border = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final monthName = Fmt.fullMonthYear(DateTime.now());

    return Container(
      padding: const EdgeInsets.all(AppDimens.spaceXL),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(AppDimens.radiusXL),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColor.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const PhosphorIcon(
                  PhosphorIconsLight.wallet,
                  color: AppColor.primary,
                  size: 14,
                ),
              ),
              const SizedBox(width: 8),
              Text('Orçamento do mês',
                  style: AppTypography.bodySemiBold(textPrimary)),
              const Spacer(),
              Text(monthName, style: AppTypography.caption(textMuted)),
            ],
          ),
          const SizedBox(height: AppDimens.spaceXL),
          Row(
            children: [
              Expanded(
                child: _SummaryCol(
                  label: 'Orçamento',
                  value: '$sym${Fmt.integer(budget)}',
                  color: textPrimary,
                ),
              ),
              Expanded(
                child: _SummaryCol(
                  label: 'Gasto',
                  value: '$sym${Fmt.integer(spent)}',
                  color: textPrimary,
                ),
              ),
              Expanded(
                child: _SummaryCol(
                  label: isOver ? 'Excedeu em' : 'Restante',
                  value: '$sym${Fmt.integer(remaining.abs())}',
                  color: isOver ? AppColor.expense : AppColor.income,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDimens.spaceXL),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: barColor.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: AppDimens.spaceXS),
          Text(
            '${(progress * 100).toStringAsFixed(0)}% do orçamento do mês usado',
            style: AppTypography.label(textMuted),
          ),
        ],
      ),
    );
  }
}

// ── Budget Row (compact Five Cents-style table row) ───────────────────────────

class _BudgetRow extends StatelessWidget {
  final SpendingGoal goal;
  final GoalsController controller;
  final bool isDark;
  final Color textPrimary;
  final Color textSecondary;

  const _BudgetRow({
    required this.goal,
    required this.controller,
    required this.isDark,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
        final spent = controller.currentSpending(goal);
    final progress =
        goal.limitAmount > 0 ? (spent / goal.limitAmount).clamp(0.0, 1.0) : 0.0;
    final isOver = spent > goal.limitAmount;
    final isNear = !isOver && progress >= 0.8;
    final barColor = isOver
        ? AppColor.expense
        : isNear
            ? AppColor.warning
            : AppColor.income;
    final iconBg = isDark ? AppColor.darkElevated : const Color(0xFFF4F4F8);
    final iconFg = isDark ? AppColor.textSecondary : const Color(0xFF71717A);

    return Dismissible(
      key: Key(goal.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppDimens.spaceXXL),
        color: AppColor.expense.withValues(alpha: 0.10),
        child: const PhosphorIcon(PhosphorIconsLight.trash,
            color: AppColor.expense),
      ),
      onDismissed: (_) => controller.deleteGoal(goal.id),
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.spaceLG),
        child: Row(
          children: [
            // Category icon
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(AppDimens.radiusSM),
              ),
              child: PhosphorIcon(
                _categoryIcon(goal.category),
                color: iconFg,
                size: AppDimens.iconMD,
              ),
            ),
            const SizedBox(width: AppDimens.spaceMD),
            // Name + progress bar + amounts
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          goal.category == 'All'
                              ? 'Total gasto'
                              : goal.category,
                          style: AppTypography.bodySemiBold(textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(spent)} / ${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(goal.limitAmount)}',
                        style: AppTypography.caption(
                            isOver ? AppColor.expense : textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppDimens.spaceXS),
                  LayoutBuilder(builder: (context, constraints) {
                    return Stack(children: [
                      Container(
                        height: 4,
                        width: constraints.maxWidth,
                        decoration: BoxDecoration(
                          color: barColor.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AppDimens.radiusCircle),
                        ),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOut,
                        height: 4,
                        width: constraints.maxWidth * progress,
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius:
                              BorderRadius.circular(AppDimens.radiusCircle),
                        ),
                      ),
                    ]);
                  }),
                  const SizedBox(height: AppDimens.spaceXXS),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}% usado'
                    '${isOver ? ' · Acima do limite' : isNear ? ' · Perto do limite' : ''}',
                    style: AppTypography.label(
                      isOver
                          ? AppColor.expense
                          : isNear
                              ? AppColor.warning
                              : isDark
                                  ? AppColor.textTertiary
                                  : AppColor.lightTextTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  PhosphorIconData _categoryIcon(String category) {
    if (category == 'All') return PhosphorIconsLight.wallet;
    final k = category.toLowerCase();
    if (k.contains('invest')) return PhosphorIconsLight.chartBar;
    if (k.contains('saúde') || k.contains('saude') || k.contains('health'))
      return PhosphorIconsLight.heart;
    if (k.contains('conta') || k.contains('bill'))
      return PhosphorIconsLight.receipt;
    if (k.contains('aliment') || k.contains('food'))
      return PhosphorIconsLight.coffee;
    if (k.contains('carro') || k.contains('car'))
      return PhosphorIconsLight.car;
    if (k.contains('mercado') || k.contains('grocer')) return PhosphorIconsLight.shoppingCart;
    if (k.contains('presente') || k.contains('gift')) return PhosphorIconsLight.gift;
    if (k.contains('transporte') || k.contains('transport')) return PhosphorIconsLight.bus;
    return PhosphorIconsLight.squaresFour;
  }
}

// ── Savings Tab ───────────────────────────────────────────────────────────────

class _SavingsTab extends StatelessWidget {
  final SavingsController controller;
  final bool isDark;

  const _SavingsTab({required this.controller, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textSecondary =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;

    return Obx(() {
      if (controller.esperando) {
        return const Esqueleto.tela(
            linhas: 4, altura: 140, margem: EdgeInsets.all(AppDimens.spaceLG));
      }

      if (controller.goals.isEmpty) {
        return _EmptyView(
          icon: PhosphorIconsLight.currencyCircleDollar,
          title: 'Nenhuma meta de poupança',
          subtitle:
              'Crie uma meta, defina o valor desejado e\nacompanhe o quanto já guardou.',
          cta: 'Toque no + para criar · Arraste para excluir',
          textPrimary: textPrimary,
          textSecondary: textSecondary,
        );
      }

      return Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: controller.atualizar,
              child: ListView.separated(
                padding: const EdgeInsets.all(AppDimens.spaceLG)
                    .copyWith(bottom: AppDimens.spaceMD),
                itemCount: controller.goals.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppDimens.spaceMD),
                itemBuilder: (_, index) {
                  final goal = controller.goals[index];
                  return _SavingsGoalCard(
                    goal: goal,
                    controller: controller,
                    isDark: isDark,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    onAddMoney: () =>
                        _showAddMoneySheet(context, controller, goal),
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppDimens.spaceLG, 0, AppDimens.spaceLG, AppDimens.spaceLG),
            child: Text(
              'Arraste o card para a esquerda para excluir a meta.',
              style: AppTypography.caption(isDark
                  ? AppColor.textTertiary
                  : AppColor.lightTextTertiary),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 80),
        ],
      );
    });
  }

  void _showAddMoneySheet(
      BuildContext ctx, SavingsController controller, SavingsGoal goal) {
    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddMoneySheet(controller: controller, goal: goal),
    );
  }
}

// ── Savings Goal Card ─────────────────────────────────────────────────────────

class _SavingsGoalCard extends StatelessWidget {
  final SavingsGoal goal;
  final SavingsController controller;
  final bool isDark;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onAddMoney;

  const _SavingsGoalCard({
    required this.goal,
    required this.controller,
    required this.isDark,
    required this.textPrimary,
    required this.textSecondary,
    required this.onAddMoney,
  });

  @override
  Widget build(BuildContext context) {
        final progress = goal.targetAmount > 0
        ? (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0)
        : 0.0;
    final isComplete = goal.savedAmount >= goal.targetAmount;
    final cardBg = isDark ? AppColor.darkCard : AppColor.lightSurface;
    final border = isDark ? AppColor.darkBorder : AppColor.lightBorder;
    final barColor = isComplete ? AppColor.income : AppColor.primary;

    // Days remaining calculation
    String? daysLabel;
    if (goal.targetDate != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final deadline = DateTime(goal.targetDate!.year, goal.targetDate!.month, goal.targetDate!.day);
      final days = deadline.difference(today).inDays;
      daysLabel = days < 0
          ? 'Atrasada'
          : days == 0
              ? 'Vence hoje'
              : days == 1
                  ? 'Vence amanhã'
                  : 'Faltam $days dias';
    }

    return Dismissible(
      key: Key(goal.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: AppDimens.spaceLG),
        decoration: BoxDecoration(
          color: AppColor.expense.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppDimens.radiusXL),
        ),
        child: const PhosphorIcon(PhosphorIconsLight.trash,
            color: AppColor.expense),
      ),
      onDismissed: (_) => controller.deleteGoal(goal.id),
      child: Container(
        padding: const EdgeInsets.all(AppDimens.spaceXL),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(AppDimens.radiusXL),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              children: [
                Text(goal.emoji, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: AppDimens.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(goal.name,
                          style: AppTypography.bodySemiBold(textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      if (daysLabel != null)
                        Text(daysLabel,
                            style: AppTypography.caption(textSecondary)),
                    ],
                  ),
                ),
                if (isComplete)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.spaceMD,
                        vertical: AppDimens.spaceXXS + 2),
                    decoration: BoxDecoration(
                      color: AppColor.income.withValues(alpha: 0.12),
                      borderRadius:
                          BorderRadius.circular(AppDimens.radiusCircle),
                    ),
                    child: Text('Meta batida! 🎉',
                        style: AppTypography.captionSemiBold(AppColor.income)),
                  ),
              ],
            ),
            const SizedBox(height: AppDimens.spaceXL),

            // Amount row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                    '${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(goal.savedAmount)} guardados',
                    style: AppTypography.bodySemiBoldTabular(textPrimary)),
                Text(
                    'de ${Get.find<HomeController>().currencySymbol.value}${Fmt.integer(goal.targetAmount)}',
                    style: AppTypography.caption(textSecondary)),
              ],
            ),
            const SizedBox(height: AppDimens.spaceMD),

            // Progress bar
            LayoutBuilder(builder: (context, constraints) {
              return Stack(children: [
                Container(
                  height: 8,
                  width: constraints.maxWidth,
                  decoration: BoxDecoration(
                    color: barColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOut,
                  height: 8,
                  width: constraints.maxWidth * progress,
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
                  ),
                ),
              ]);
            }),
            const SizedBox(height: AppDimens.spaceSM),

            // Footer row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${(progress * 100).toStringAsFixed(0)}% guardado',
                  style: AppTypography.caption(textSecondary),
                ),
                if (!isComplete)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onAddMoney();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.spaceMD,
                          vertical: AppDimens.spaceXS),
                      decoration: BoxDecoration(
                        color: AppColor.primary.withValues(alpha: 0.10),
                        borderRadius:
                            BorderRadius.circular(AppDimens.radiusCircle),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const PhosphorIcon(PhosphorIconsLight.plus,
                              size: 14, color: AppColor.primary),
                          const SizedBox(width: 4),
                          Text('Guardar dinheiro',
                              style: AppTypography.captionSemiBold(
                                  AppColor.primary)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Shared empty state ────────────────────────────────────────────────────────

class _EmptyView extends StatelessWidget {
  final PhosphorIconData icon;
  final String title;
  final String subtitle;
  final String cta;
  final Color textPrimary;
  final Color textSecondary;

  const _EmptyView({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDimens.spaceXXXL),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColor.primaryGlow,
                borderRadius: BorderRadius.circular(AppDimens.radiusXXL),
              ),
              child: PhosphorIcon(icon,
                  color: AppColor.primary, size: AppDimens.iconHero),
            ),
            const SizedBox(height: AppDimens.spaceXXL),
            Text(title, style: AppTypography.heading3(textPrimary)),
            const SizedBox(height: AppDimens.spaceSM),
            Text(subtitle,
                style: AppTypography.body(textSecondary),
                textAlign: TextAlign.center),
            const SizedBox(height: AppDimens.spaceSM),
            Text(cta,
                style: AppTypography.captionSemiBold(AppColor.primary),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ── Add Budget Sheet ──────────────────────────────────────────────────────────

class _AddBudgetSheet extends StatefulWidget {
  final GoalsController controller;

  const _AddBudgetSheet({required this.controller});

  @override
  State<_AddBudgetSheet> createState() => _AddBudgetSheetState();
}

class _AddBudgetSheetState extends State<_AddBudgetSheet> {
  final _amountController = TextEditingController();
  String _selectedCategory = 'All';
  String _selectedPeriod = 'monthly';

  List<String> get _categories {
    final homeC = Get.find<HomeController>();
    final fromTx = homeC.transactions
        .map((t) => t['category'] as String? ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    final predefined = categoryList.map((c) => c.name).toSet();
    final all = {...predefined, ...fromTx}.toList()..sort();
    return ['All', ...all];
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _save() {
    // O segundo toque chega com a folha já saindo.
    if (ModalRoute.isCurrentOf(context) == false) return;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Informe um valor válido')));
      return;
    }
    widget.controller.addGoal(
      category: _selectedCategory,
      limitAmount: amount,
      period: _selectedPeriod,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColor.darkSurface : AppColor.lightSurface;
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textSecondary =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
    final chipBg = isDark ? AppColor.darkCard : AppColor.lightBg;

    final keyboardH = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppDimens.radiusXXXL)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppDimens.spaceXXL,
          AppDimens.spaceXXL,
          AppDimens.spaceXXL,
          AppDimens.spaceXXL + keyboardH,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
                ),
              ),
            ),
            const SizedBox(height: AppDimens.spaceXXL),
            Text('Definir limite',
                style: AppTypography.heading2(textPrimary)),
            const SizedBox(height: AppDimens.spaceXXL),
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Valor do limite',
                prefixIcon: Align(
                  widthFactor: 1.0,
                  child: Text(
                    Get.find<HomeController>().currencySymbol.value,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColor.textSecondary
                          : AppColor.lightTextSecondary,
                    ),
                  ),
                ),
                hintText: 'ex.: 5000',
              ),
            ),
            const SizedBox(height: AppDimens.spaceXL),
            Text('Período', style: AppTypography.bodySemiBold(textPrimary)),
            const SizedBox(height: AppDimens.spaceSM),
            Row(
              children: ['monthly', 'weekly'].map((p) {
                final isSelected = _selectedPeriod == p;
                return Padding(
                  padding: const EdgeInsets.only(right: AppDimens.spaceSM),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedPeriod = p),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.spaceLG,
                          vertical: AppDimens.spaceSM),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColor.primary : chipBg,
                        borderRadius: BorderRadius.circular(AppDimens.radiusMD),
                        border: Border.all(
                          color: isSelected
                              ? AppColor.primary
                              : (isDark
                                  ? AppColor.darkBorder
                                  : AppColor.lightBorder),
                        ),
                      ),
                      child: Text(
                        p == 'monthly' ? 'Mensal' : 'Semanal',
                        style: AppTypography.bodySemiBold(
                          isSelected ? Colors.white : textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppDimens.spaceXL),
            Text('Categoria', style: AppTypography.bodySemiBold(textPrimary)),
            const SizedBox(height: AppDimens.spaceSM),
            Wrap(
              spacing: AppDimens.spaceSM,
              runSpacing: AppDimens.spaceSM,
              children: _categories.map((cat) {
                final isSelected = _selectedCategory == cat;
                final catColor = AppColor.categoryColor(cat);
                final catEntry = categoryList.firstWhere(
                  (c) => c.name == cat,
                  orElse: () => CategoriesModel(name: cat, icon: PhosphorIconsLight.tag),
                );
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? catColor.withValues(alpha: 0.10)
                          : chipBg,
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: isSelected
                            ? catColor
                            : (isDark ? AppColor.darkBorder : AppColor.lightBorder),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: PhosphorIcon(
                              catEntry.icon as PhosphorIconData,
                              color: catColor,
                              size: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          cat == 'All' ? 'Tudo' : cat.split(' ').first,
                          style: AppTypography.body(
                            isSelected ? catColor : textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppDimens.spaceXXXL),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Salvar limite'),
              ),
            ),
            const SizedBox(height: AppDimens.spaceMD),
          ],
        ),
      ),
    );
  }
}

// ── Add Savings Goal Sheet ────────────────────────────────────────────────────

class _AddSavingsSheet extends StatefulWidget {
  final SavingsController controller;

  const _AddSavingsSheet({required this.controller});

  @override
  State<_AddSavingsSheet> createState() => _AddSavingsSheetState();
}

class _AddSavingsSheetState extends State<_AddSavingsSheet> {
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();

  // Onde o dinheiro guardado vai ficar. Opcional: sem conta de poupança a
  // contribuição só sai da conta de origem, sem destino registrado.
  List<AccountModel> _poupancas = [];
  String? _poupancaId;
  String _selectedEmoji = '🎯';
  DateTime? _targetDate;

  static const _emojis = [
    '🎯',
    '🏖️',
    '✈️',
    '🚗',
    '🏠',
    '💍',
    '📱',
    '🎓',
    '🏋️',
    '💊',
    '🛍️',
    '🍕',
    '🎮',
    '🎸',
    '🐶',
    '🌱',
    '📷',
    '🎁',
  ];

  @override
  void initState() {
    super.initState();
    _leitura.rodar();
  }

  late final _leitura = LeituraDeTela(_carregarPoupancas);

  Future<void> _carregarPoupancas() async {
    try {
      final contas = await FinanceRepository().accountsWithBalance();
      if (LeituraDeTela.superada) return;
      setState(() {
        // Só contas de poupança: o dinheiro guardado não deveria voltar para
        // a conta corrente, senão ele some de vista junto com o resto.
        // `kind` é um enum, não String: comparar com 'savings' dava sempre
        // falso e a lista de poupanças ficava vazia para todo mundo. O
        // analisador avisava; passava como "info" no meio de 85 linhas.
        _poupancas = contas.where((a) => a.kind == AccountKind.savings).toList();
      });
    } catch (e) {
      debugPrint('_AddSavingsSheet: falha ao carregar poupanças — $e');
      LeituraDeTela.falhou();
    }
  }

  @override
  void dispose() {
    _leitura.encerrar();
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 10)),
    );
    if (picked != null) setState(() => _targetDate = picked);
  }

  void _save() {
    // O segundo toque chega com a folha já saindo.
    if (ModalRoute.isCurrentOf(context) == false) return;
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text.trim());
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Dê um nome para a meta')));
      return;
    }
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Informe um valor desejado válido')));
      return;
    }
    widget.controller.addGoal(
      name: name,
      targetAmount: amount,
      emoji: _selectedEmoji,
      targetDate: _targetDate,
      savingsAccountId: _poupancaId,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColor.darkSurface : AppColor.lightSurface;
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textSecondary =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;

    final keyboardH = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppDimens.radiusXXXL)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppDimens.spaceXXL,
          AppDimens.spaceXXL,
          AppDimens.spaceXXL,
          AppDimens.spaceXXL + keyboardH,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
                ),
              ),
            ),
            const SizedBox(height: AppDimens.spaceXXL),
            Text('Nova meta de poupança',
                style: AppTypography.heading2(textPrimary)),
            const SizedBox(height: AppDimens.spaceXXL),

            // Emoji picker
            Text('Ícone', style: AppTypography.bodySemiBold(textPrimary)),
            const SizedBox(height: AppDimens.spaceSM),
            Wrap(
              spacing: AppDimens.spaceSM,
              runSpacing: AppDimens.spaceSM,
              children: _emojis.map((e) {
                final isSelected = _selectedEmoji == e;
                return GestureDetector(
                  onTap: () => setState(() => _selectedEmoji = e),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColor.primary.withValues(alpha: 0.12)
                          : (isDark ? AppColor.darkCard : AppColor.lightBg),
                      borderRadius: BorderRadius.circular(AppDimens.radiusMD),
                      border: Border.all(
                        color:
                            isSelected ? AppColor.primary : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(e, style: const TextStyle(fontSize: 20)),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppDimens.spaceXL),

            // Goal name
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nome da meta',
                hintText: 'ex.: Viagem para a praia',
                prefixIcon: PhosphorIcon(PhosphorIconsLight.pencilSimple),
              ),
            ),
            const SizedBox(height: AppDimens.spaceMD),

            // Target amount
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Valor desejado',
                hintText: 'ex.: 50000',
                prefixIcon: Align(
                  widthFactor: 1.0,
                  child: Text(
                    Get.find<HomeController>().currencySymbol.value,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? AppColor.textSecondary
                          : AppColor.lightTextSecondary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppDimens.spaceMD),

            // Target date (optional)
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppDimens.spaceLG, vertical: AppDimens.spaceMD),
                decoration: BoxDecoration(
                  color: isDark ? AppColor.darkSurface : AppColor.lightSurface,
                  borderRadius: BorderRadius.circular(AppDimens.radiusMD),
                  border: Border.all(
                    color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
                  ),
                ),
                child: Row(
                  children: [
                    PhosphorIcon(PhosphorIconsLight.calendar,
                        color: textSecondary, size: AppDimens.iconMD),
                    const SizedBox(width: AppDimens.spaceMD),
                    Text(
                      _targetDate == null
                          ? 'Data alvo (opcional)'
                          : Fmt.dayMonthYear(_targetDate!),
                      style: AppTypography.body(
                        _targetDate == null
                            ? (isDark
                                ? AppColor.textTertiary
                                : AppColor.lightTextTertiary)
                            : textPrimary,
                      ),
                    ),
                    const Spacer(),
                    if (_targetDate != null)
                      GestureDetector(
                        onTap: () => setState(() => _targetDate = null),
                        child: PhosphorIcon(PhosphorIconsLight.x,
                            size: AppDimens.iconSM, color: textSecondary),
                      ),
                  ],
                ),
              ),
            ),
            if (_poupancas.isNotEmpty) ...[
              const SizedBox(height: AppDimens.spaceLG),
              DropdownButtonFormField<String>(
                // Outra lista de contas, outro campo: ele guarda a escolha
                // sozinho, e ela pode não estar mais entre as opções.
                key: ValueKey(Object.hashAll(_poupancas.map((a) => a.id))),
                isExpanded: true,
                initialValue: _poupancaId,
                decoration: const InputDecoration(
                  labelText: 'Guardar em (opcional)',
                ),
                items: _poupancas
                    .map((a) => DropdownMenuItem(
                          value: a.id,
                          child: RotuloDaConta(conta: a),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _poupancaId = v),
              ),
              const SizedBox(height: AppDimens.spaceSM),
              Text(
                'Apontando a meta para uma conta de poupança, o que você '
                'guardar sai da conta de origem e entra nela — e aparece no '
                'saldo das duas.',
                style: AppTypography.caption(textSecondary),
              ),
            ],
            const SizedBox(height: AppDimens.spaceXXXL),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Criar meta'),
              ),
            ),
            const SizedBox(height: AppDimens.spaceMD),
          ],
        ),
      ),
    );
  }
}

// ── Add Money Sheet ───────────────────────────────────────────────────────────

class _AddMoneySheet extends StatefulWidget {
  final SavingsController controller;
  final SavingsGoal goal;

  const _AddMoneySheet({required this.controller, required this.goal});

  @override
  State<_AddMoneySheet> createState() => _AddMoneySheetState();
}

class _AddMoneySheetState extends State<_AddMoneySheet> {
  final _amountController = TextEditingController();

  // De qual conta o dinheiro sai. Guardar é transferência: tem de sair de
  // algum lugar, senão o contador da meta cresce sem lastro.
  // Nula enquanto não se sabe.
  List<AccountModel>? _contas;
  String? _contaId;

  @override
  void initState() {
    super.initState();
    _leitura.rodar();
  }

  late final _leitura = LeituraDeTela(_carregarContas);

  Future<void> _carregarContas() async {
    try {
      final contas = await FinanceRepository().accountsWithBalance();
      if (LeituraDeTela.superada) return;
      setState(() {
        _contas = contas;
        // A lista pode chegar de novo: a escolha da pessoa fica.
        if (!contas.any((c) => c.id == _contaId)) {
          _contaId = contas.isEmpty ? null : contas.first.id;
        }
      });
    } catch (e) {
      debugPrint('_AddMoneySheet: falha ao carregar contas — $e');
      LeituraDeTela.falhou();
    }
  }

  @override
  void dispose() {
    _leitura.encerrar();
    _amountController.dispose();
    super.dispose();
  }

  void _save() {
    // O segundo toque chega com a folha já saindo.
    if (ModalRoute.isCurrentOf(context) == false) return;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Informe um valor válido')));
      return;
    }
    final contaId = _contaId;
    if (contaId == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
        content: Text(_contas == null
            ? 'Suas contas ainda estão chegando. Tente de novo.'
            : 'Cadastre uma conta para dizer de onde o dinheiro sai'),
      ));
      return;
    }
    widget.controller
        .addSavings(widget.goal.id, amount, fromAccountId: contaId);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColor.darkSurface : AppColor.lightSurface;
    final textPrimary =
        isDark ? AppColor.textPrimary : AppColor.lightTextPrimary;
    final textSecondary =
        isDark ? AppColor.textSecondary : AppColor.lightTextSecondary;
        final remaining = widget.goal.targetAmount - widget.goal.savedAmount;

    final keyboardH = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppDimens.radiusXXXL)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppDimens.spaceXXL,
          AppDimens.spaceXXL,
          AppDimens.spaceXXL,
          AppDimens.spaceXXL + keyboardH,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColor.darkBorder : AppColor.lightBorder,
                  borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
                ),
              ),
            ),
            const SizedBox(height: AppDimens.spaceXXL),
            Row(
              children: [
                Text(widget.goal.emoji, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: AppDimens.spaceMD),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.goal.name,
                          style: AppTypography.heading2(textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Text(
                        'faltam ${Fmt.money(remaining)}',
                        style: AppTypography.caption(textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppDimens.spaceXXL),
            TextField(
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              decoration: InputDecoration(
                labelText:
                    'Quanto guardar (${Get.find<HomeController>().currencySymbol.value})',
                prefixText: Get.find<HomeController>().currencySymbol.value,
                hintText: 'ex.: 1000',
              ),
            ),
            const SizedBox(height: AppDimens.spaceLG),
            if (_contas == null)
              const EsqueletoDoCard(linhas: 1, alturaDaLinha: 56)
            else if (_contas!.isEmpty)
              Text(
                'Cadastre uma conta em Perfil › Minhas finanças: guardar é '
                'transferência, então o dinheiro precisa sair de algum lugar.',
                style: AppTypography.caption(textSecondary),
              )
            else
              DropdownButtonFormField<String>(
                key: ValueKey(Object.hashAll(_contas!.map((a) => a.id))),
                isExpanded: true,
                initialValue: _contaId,
                decoration: const InputDecoration(labelText: 'Sai de'),
                items: _contas!
                    .map((a) => DropdownMenuItem(
                          value: a.id,
                          child: RotuloDaConta(
 conta: a, texto: '${a.name} · ${Fmt.money(a.balance ?? 0)}'),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _contaId = v),
              ),
            const SizedBox(height: AppDimens.spaceSM),
            Text(
              'Guardar não é gastar: isto sai da conta mas não entra como '
              'despesa do mês.',
              style: AppTypography.caption(textSecondary),
            ),
            const SizedBox(height: AppDimens.spaceXXXL),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Guardar na meta'),
              ),
            ),
            const SizedBox(height: AppDimens.spaceMD),
          ],
        ),
      ),
    );
  }
}

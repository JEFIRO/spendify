import 'package:flutter/material.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/model/savings_goal_model.dart';

enum InsightType { warning, positive, info }

class Insight {
  final String emoji;
  final String title;
  final String body;
  final InsightType type;
  /// Optional short stat shown prominently on the card (ex.: "R$450/dia")
  final String? stat;
  /// Optional progress value 0.0–1.0 for mini bar on card
  final double? progress;

  const Insight({
    required this.emoji,
    required this.title,
    required this.body,
    required this.type,
    this.stat,
    this.progress,
  });

  Color get accentColor {
    switch (type) {
      case InsightType.warning:
        return const Color(0xFFF97316);
      case InsightType.positive:
        return const Color(0xFF22C55E);
      case InsightType.info:
        return const Color(0xFF6366F1);
    }
  }
}

class InsightsService {
  /// Computes a list of insights from raw data. No external calls, no state.
  static List<Insight> compute({
    required List<Map<String, dynamic>> allTransactions,
    required double monthlyBudget,
    required String sym,
    required List<SavingsGoal> savingsGoals,
  }) {
    final insights = <Insight>[];
    final now = DateTime.now();

    final thisMonthStart = DateTime(now.year, now.month, 1);
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);

    double amt(Map<String, dynamic> t) =>
        (t['amount'] as num?)?.toDouble() ?? 0.0;

    DateTime? parseDate(Map<String, dynamic> t) =>
        DateTime.tryParse(t['date'] ?? '');

    final thisMonthExp = allTransactions.where((t) {
      final d = parseDate(t);
      return d != null && !d.isBefore(thisMonthStart) && t['type'] == 'expense';
    }).toList();

    // Compare same number of days into last month — clamp to last month's actual length
    // e.g. March 31 → clamp to Feb 28, not Feb 31 (which overflows to March 3)
    final lastMonthDays = DateTime(now.year, now.month, 0).day;
    final clampedDay = now.day.clamp(1, lastMonthDays);
    final lastMonthSameDayEnd =
        DateTime(now.year, now.month - 1, clampedDay, 23, 59, 59);
    final lastMonthExp = allTransactions.where((t) {
      final d = parseDate(t);
      return d != null &&
          !d.isBefore(lastMonthStart) &&
          !d.isAfter(lastMonthSameDayEnd) &&
          t['type'] == 'expense';
    }).toList();

    final thisMonthInc = allTransactions.where((t) {
      final d = parseDate(t);
      return d != null && !d.isBefore(thisMonthStart) && t['type'] == 'income';
    }).toList();

    final thisSpent = thisMonthExp.fold(0.0, (s, t) => s + amt(t));
    final lastSpent = lastMonthExp.fold(0.0, (s, t) => s + amt(t));
    final thisIncome = thisMonthInc.fold(0.0, (s, t) => s + amt(t));

    // ── 1. Spending vs last month ──────────────────────────────────────────
    if (lastSpent > 0 && thisSpent > 0) {
      final pct = ((thisSpent - lastSpent) / lastSpent * 100).round();
      if (pct > 10) {
        insights.add(Insight(
          emoji: '📈',
          title: 'Gastos $pct% maiores que no mês passado',
          body: 'Você gastou $sym${_fmt(thisSpent)} até agora neste mês: $sym${_fmt(thisSpent - lastSpent)} a mais que no mesmo ponto do mês passado. Veja qual categoria puxou o aumento.',
          type: InsightType.warning,
          stat: '+$pct%',
        ));
      } else if (pct < -10) {
        insights.add(Insight(
          emoji: '📉',
          title: 'Gastos ${pct.abs()}% menores que no mês passado',
          body: 'Você gastou $sym${_fmt(thisSpent)} neste mês: $sym${_fmt(lastSpent - thisSpent)} a menos que no mesmo ponto do mês passado. Continue assim!',
          type: InsightType.positive,
          stat: '${pct.abs()}% a menos',
        ));
      }
    }

    // ── 2. Top spending category with MoM comparison ───────────────────────
    if (thisMonthExp.isNotEmpty) {
      final catTotals = <String, double>{};
      for (final t in thisMonthExp) {
        final cat = (t['category'] as String?) ?? 'Outros';
        catTotals[cat] = (catTotals[cat] ?? 0) + amt(t);
      }
      final top = catTotals.entries.reduce((a, b) => a.value > b.value ? a : b);
      final pct = thisSpent > 0 ? (top.value / thisSpent * 100).round() : 0;

      // Check same category last month
      final lastCatSpend = lastMonthExp
          .where((t) => (t['category'] as String?) == top.key)
          .fold(0.0, (s, t) => s + amt(t));
      final catChange = lastCatSpend > 0
          ? ((top.value - lastCatSpend) / lastCatSpend * 100).round()
          : null;
      final changeStr = catChange != null
          ? (catChange > 0 ? ', $catChange% a mais que no mês passado' : ', ${catChange.abs()}% a menos que no mês passado')
          : '';

      insights.add(Insight(
        emoji: '🏆',
        title: 'Maior gasto: ${top.key}',
        body: '$sym${_fmt(top.value)} em ${top.key} neste mês: $pct% das suas despesas$changeStr.',
        type: catChange != null && catChange > 25 ? InsightType.warning : InsightType.info,
        stat: '$pct% dos gastos',
        progress: thisSpent > 0 ? (top.value / thisSpent).clamp(0.0, 1.0) : null,
      ));
    }

    // ── 3. Savings rate ────────────────────────────────────────────────────
    if (thisIncome > 0) {
      final rate = ((thisIncome - thisSpent) / thisIncome * 100).round();
      final savedAmt = thisIncome - thisSpent;
      if (rate >= 20) {
        insights.add(Insight(
          emoji: '💰',
          title: 'Guardando $rate% do que recebe',
          body: 'Você guardou $sym${_fmt(savedAmt.abs())} dos $sym${_fmt(thisIncome)} que recebeu neste mês. A regra 50/30/20 recomenda pelo menos 20%, e você está lá.',
          type: InsightType.positive,
          stat: '$rate% guardado',
          progress: (rate / 100).clamp(0.0, 1.0),
        ));
      } else if (rate < 0) {
        insights.add(Insight(
          emoji: '⚠️',
          title: 'Gastando mais do que recebeu',
          body: 'Você gastou $sym${_fmt(savedAmt.abs())} a mais que os $sym${_fmt(thisIncome)} que recebeu neste mês. Tente cortar o que não é essencial.',
          type: InsightType.warning,
          stat: '${rate.abs()}% acima',
        ));
      } else {
        insights.add(Insight(
          emoji: '📊',
          title: 'Guardando $rate% do que recebe',
          body: 'Você está guardando $sym${_fmt(savedAmt)} dos $sym${_fmt(thisIncome)} que recebeu. Mire em 20% ($sym${_fmt(thisIncome * 0.2)} por mês) para ter mais folga.',
          type: InsightType.info,
          stat: '$rate% guardado',
          progress: (rate / 20).clamp(0.0, 1.0),
        ));
      }
    }

    // ── 4. Budget projection ───────────────────────────────────────────────
    if (monthlyBudget > 0 && now.day > 3) {
      final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      final dailyAvg = thisSpent / now.day;
      final projected = dailyAvg * daysInMonth;
      final budgetUsedPct = (thisSpent / monthlyBudget * 100).round();
      final monthPct = (now.day / daysInMonth * 100).round();

      if (projected > monthlyBudget * 1.05) {
        final over = projected - monthlyBudget;
        insights.add(Insight(
          emoji: '🚨',
          title: 'No ritmo de estourar',
          body: 'Você usou $budgetUsedPct% do orçamento em $monthPct% do mês. Gastando $sym${_fmt(dailyAvg)} por dia, vai passar $sym${_fmt(over)} do orçamento. Tente ficar em $sym${_fmt((monthlyBudget - thisSpent) / (daysInMonth - now.day).clamp(1, 31))} por dia daqui para a frente.',
          type: InsightType.warning,
          stat: '$budgetUsedPct% usado',
          progress: (thisSpent / monthlyBudget).clamp(0.0, 1.0),
        ));
      } else if (projected < monthlyBudget * 0.85) {
        final under = monthlyBudget - projected;
        insights.add(Insight(
          emoji: '✅',
          title: 'Bem dentro do orçamento',
          body: 'Só $budgetUsedPct% do orçamento usado em $monthPct% do mês. Neste ritmo, você termina $sym${_fmt(under)} abaixo do orçamento.',
          type: InsightType.positive,
          stat: '$budgetUsedPct% do orçamento',
          progress: (thisSpent / monthlyBudget).clamp(0.0, 1.0),
        ));
      }
    }

    // ── 5. Daily spending pace ─────────────────────────────────────────────
    if (thisMonthExp.isNotEmpty && now.day > 3) {
      final dailyAvg = thisSpent / now.day;
      final lastMonthDailyAvg = lastSpent > 0 ? lastSpent / now.day : 0.0;
      if (lastMonthDailyAvg > 0) {
        final paceChange = ((dailyAvg - lastMonthDailyAvg) / lastMonthDailyAvg * 100).round();
        if (paceChange.abs() >= 20) {
          insights.add(Insight(
            emoji: paceChange > 0 ? '⚡' : '🐢',
            title: paceChange > 0
                ? 'Ritmo $paceChange% mais rápido neste mês'
                : 'Ritmo ${paceChange.abs()}% mais lento neste mês',
            body: 'Média diária: $sym${_fmt(dailyAvg)} por dia neste mês, contra $sym${_fmt(lastMonthDailyAvg)} no mesmo ponto do mês passado.',
            type: paceChange > 30 ? InsightType.warning : InsightType.info,
            stat: '$sym${_fmt(dailyAvg)}/dia',
          ));
        }
      }
    }

    // ── 6. Transaction logging streak ─────────────────────────────────────
    if (allTransactions.isNotEmpty) {
      final dates = allTransactions
          .map((t) => parseDate(t))
          .whereType<DateTime>()
          .map((d) => DateTime(d.year, d.month, d.day))
          .toSet()
          .toList()
        ..sort((a, b) => b.compareTo(a));

      final today = DateTime(now.year, now.month, now.day);
      int streak = 0;
      for (int i = 0; i < dates.length; i++) {
        final expected = today.subtract(Duration(days: i));
        if (dates[i] == expected) {
          streak++;
        } else {
          break;
        }
      }

      // No-spend days this month (exclude today — day isn't over yet)
      final daysInMonthSoFar = (now.day - 1).clamp(0, 31);
      final daysWithSpend = thisMonthExp
          .map((t) => parseDate(t))
          .whereType<DateTime>()
          .map((d) => DateTime(d.year, d.month, d.day))
          .where((d) => d != today) // exclude today to match daysInMonthSoFar
          .toSet()
          .length;
      final noSpendDays = daysInMonthSoFar - daysWithSpend;

      if (streak >= 3) {
        insights.add(Insight(
          emoji: '🔥',
          title: '$streak dias seguidos registrando',
          body: 'Você registrou lançamentos por $streak dias seguidos. Quanto mais constante, mais certeiras ficam as análises.',
          type: InsightType.positive,
          stat: '$streak dias',
        ));
      } else if (noSpendDays >= 3) {
        insights.add(Insight(
          emoji: '🌿',
          title: '$noSpendDays dias sem gastar neste mês',
          body: 'Você teve $noSpendDays dias sem gastar nada neste mês. Cada dia assim ajuda a guardar.',
          type: InsightType.positive,
          stat: '$noSpendDays dias',
        ));
      } else {
        final daysSince = now.difference(dates.first).inDays;
        if (daysSince >= 5) {
          insights.add(Insight(
            emoji: '📝',
            title: '$daysSince dias sem registrar',
            body: 'Faz $daysSince dias que você não registra nada. Lançamentos faltando deixam as análises menos certeiras.',
            type: InsightType.warning,
            stat: '$daysSince dias',
          ));
        }
      }
    }

    // ── 7. Savings goal nudge ──────────────────────────────────────────────
    final activeGoals =
        savingsGoals.where((g) => g.savedAmount < g.targetAmount).toList();

    for (final goal in activeGoals.take(2)) {
      final remaining = goal.targetAmount - goal.savedAmount;
      final goalPct = (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0);
      if (goal.targetDate != null) {
        final monthsLeft = ((goal.targetDate!.year - now.year) * 12 +
                goal.targetDate!.month -
                now.month)
            .clamp(1, 999);
        if (monthsLeft > 0) {
          final needed = remaining / monthsLeft;
          insights.add(Insight(
            emoji: goal.emoji,
            title: '${goal.name}: ${monthsLeft == 1 ? 'falta 1 mês' : 'faltam $monthsLeft meses'}',
            body: '${(goalPct * 100).round()}% guardado. Guarde $sym${_fmt(needed)} por mês para chegar a tempo. Ainda faltam $sym${_fmt(remaining)}.',
            type: monthsLeft <= 2 ? InsightType.warning : InsightType.info,
            stat: '$sym${_fmt(needed)}/mês',
            progress: goalPct,
          ));
        }
      } else {
        final pct = (goal.savedAmount / goal.targetAmount * 100).round();
        insights.add(Insight(
          emoji: goal.emoji,
          title: '${goal.name}: $pct%',
          body: '$sym${_fmt(goal.savedAmount)} de $sym${_fmt(goal.targetAmount)} guardados. Faltam $sym${_fmt(remaining)} para a meta.',
          type: InsightType.info,
          stat: '$pct% guardado',
          progress: goalPct,
        ));
      }
    }

    // ── 8. Largest single transaction this month ───────────────────────────
    if (thisMonthExp.isNotEmpty) {
      final biggest = thisMonthExp.reduce((a, b) => amt(a) > amt(b) ? a : b);
      final bigAmt = amt(biggest);
      final avgTx = thisSpent / thisMonthExp.length;
      if (bigAmt > avgTx * 2.5 && bigAmt > 500) {
        final d = parseDate(biggest);
        final dateStr = d != null
            ? 'em ${Fmt.date(d)}'
            : 'neste mês';
        insights.add(Insight(
          emoji: '👀',
          title: 'Maior gasto: $sym${_fmt(bigAmt)}',
          body: '${biggest['description'] ?? biggest['category'] ?? 'Um lançamento'}, $dateStr, foi sua maior despesa: ${((bigAmt / thisSpent) * 100).round()}% dos gastos do mês.',
          type: InsightType.info,
          stat: '$sym${_fmt(bigAmt)}',
        ));
      }
    }

    // ── 9. Weekend vs weekday spending ────────────────────────────────────
    if (thisMonthExp.length >= 5) {
      final weekendSpend = thisMonthExp
          .where((t) => [6, 7].contains(parseDate(t)?.weekday))
          .fold(0.0, (s, t) => s + amt(t));
      final weekdaySpend = thisSpent - weekendSpend;
      final weekendPct = thisSpent > 0 ? (weekendSpend / thisSpent * 100).round() : 0;
      if (weekendPct > 50) {
        insights.add(Insight(
          emoji: '🎉',
          title: '$weekendPct% dos gastos no fim de semana',
          body: 'Você gasta $sym${_fmt(weekendSpend)} nos fins de semana contra $sym${_fmt(weekdaySpend)} nos dias úteis. Passeios e restaurantes somam rápido.',
          type: InsightType.info,
          stat: '$weekendPct% no fim de semana',
          progress: weekendPct / 100,
        ));
      }
    }

    // ── 10. No data fallback ───────────────────────────────────────────────
    if (insights.isEmpty) {
      insights.add(const Insight(
        emoji: '👋',
        title: 'Comece a registrar',
        body: 'Depois de alguns lançamentos, as análises aparecem aqui — tendência de gastos, ritmo do orçamento, quanto você guarda e mais.',
        type: InsightType.info,
      ));
    }

    // Warnings first, then positives, then info
    insights.sort((a, b) {
      const order = {
        InsightType.warning: 0,
        InsightType.positive: 1,
        InsightType.info: 2,
      };
      return order[a.type]!.compareTo(order[b.type]!);
    });

    return insights;
  }

  static String _fmt(double v) {
    // O Spendify original usava "L" (lakh, 100 mil na Índia): R$ 150.000
    // aparecia como "1.5L".
    String curto(double x) =>
        x.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');
    if (v >= 1000000) return '${curto(v / 1000000)} mi';
    if (v >= 1000) return '${curto(v / 1000)} mil';
    return v.toStringAsFixed(0);
  }
}

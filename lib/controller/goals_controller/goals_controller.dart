import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/spending_goal_model.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class GoalsController extends GetxController with LeDoBanco {
  var goals = <SpendingGoal>[].obs;

  @override
  final carregando = false.obs;

  // Lazily resolve HomeController when needed to avoid registration-order issues
  HomeController get _homeC => Get.find<HomeController>();

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  @override
  Future<Mostrar> ler() async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null) return () {};
    final linhas = await supabaseC
        .from('spending_goals')
        .select('id, user_id, category, limit_amount, period')
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return () =>
        goals.assignAll([for (final l in linhas) SpendingGoal.fromMap(l)]);
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não foi possível carregar os limites');

  Future<void> addGoal({
    required String category,
    required double limitAmount,
    required String period,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null) return;
    final novo = SpendingGoal(
      id: const Uuid().v4(),
      userId: userId,
      category: category,
      limitAmount: limitAmount,
      period: period,
    );
    await mudar(
      goals,
      (atual) => [novo, ...atual],
      gravar: () => audited(
        'criar_limite',
        () => supabaseC.from('spending_goals').upsert(
          {'id': novo.id, ...novo.toMap()},
          ignoreDuplicates: true,
        ),
      ),
      falhou: 'Não foi possível salvar o limite.',
      deu: () => CustomToast.successToast('Limite definido', 'Limite salvo'),
    );
  }

  Future<void> deleteGoal(String goalId) async {
    await mudar(
      goals,
      (atual) => [
        for (final g in atual)
          if (g.id != goalId) g,
      ],
      gravar: () => audited('excluir_limite',
          () => supabaseC.from('spending_goals').delete().eq('id', goalId)),
      falhou: 'Não foi possível excluir o limite.',
      deu: () => CustomToast.successToast('Excluído', 'Limite removido'),
    );
  }

  /// Returns current spending for a goal's category & period from cached transactions.
  double currentSpending(SpendingGoal goal) {
    final now = DateTime.now();
    DateTime start;
    DateTime end;

    if (goal.period == 'weekly') {
      start = DateTime(now.year, now.month, now.day - now.weekday + 1);
      end = start.add(const Duration(days: 6));
    } else {
      // monthly
      start = DateTime(now.year, now.month, 1);
      end = DateTime(now.year, now.month + 1, 0);
    }

    return _homeC.allTransactions
        .where((t) {
          if (t['type'] != 'expense') return false;
          if (goal.category != 'All' && t['category'] != goal.category) {
            return false;
          }
          final date = t['parsedDate'] as DateTime? ??
              DateTime.tryParse(t['date'] ?? '');
          if (date == null) return false;
          return !date.isBefore(start) && !date.isAfter(end);
        })
        .fold(0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
  }

  /// Called after every expense transaction. Alerts the user only when a threshold is crossed.
  void checkAndAlert(double addedAmount) {
    for (final goal in goals) {
      if (goal.limitAmount <= 0) continue;
      final spent = currentSpending(goal);
      final prevSpent = spent - addedAmount;
      final pct = spent / goal.limitAmount;
      final prevPct = prevSpent / goal.limitAmount;
      final label = goal.category == 'All' ? 'Total gasto' : goal.category;
      final sym = Get.find<HomeController>().currencySymbol.value;
      final periodo = goal.period == 'weekly' ? 'da semana' : 'do mês';

      if (prevPct < 1.0 && pct >= 1.0) {
        const title = 'Limite estourado!';
        final body = '$label passou do limite $periodo, de $sym${goal.limitAmount.toStringAsFixed(0)}';
        CustomToast.errorToast(title, body);
        NotificationService.showBudgetAlert(title: title, body: body);
      } else if (prevPct < 0.9 && pct >= 0.9) {
        const title = 'Perto do limite';
        final body = '$label está em ${(pct * 100).toStringAsFixed(0)}% do limite $periodo, de $sym${goal.limitAmount.toStringAsFixed(0)}';
        CustomToast.errorToast(title, body);
        NotificationService.showBudgetAlert(title: title, body: body);
      }
    }
  }
}

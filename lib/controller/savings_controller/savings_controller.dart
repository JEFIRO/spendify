import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class SavingsController extends GetxController {
  final _tx = TransactionRepository();
  var goals = <SavingsGoal>[].obs;
  var isLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    fetchGoals();
  }

  Future<void> fetchGoals() async {
    isLoading.value = true;
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) return;
      final response = await supabaseC
          .from('savings_goals')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
      goals.value = response.map((m) => SavingsGoal.fromMap(m)).toList();
    } catch (e) {
      debugPrint('Error fetching savings goals: $e');
      CustomToast.errorToast('Erro', 'Não foi possível carregar as metas');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> addGoal({
    required String name,
    required double targetAmount,
    required String emoji,
    DateTime? targetDate,
    /// Conta onde o dinheiro guardado vai ficar. Sem ela, a contribuição sai
    /// da conta de origem sem destino registrado.
    String? savingsAccountId,
  }) => audited('criar_meta', () async {
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) return;
      await supabaseC.from('savings_goals').insert({
        'user_id': userId,
        'name': name,
        'target_amount': targetAmount,
        'emoji': emoji,
        if (targetDate != null)
          'target_date': targetDate.toIso8601String().substring(0, 10),
        if (savingsAccountId != null) 'savings_account_id': savingsAccountId,
      });
      await fetchGoals();
      // Schedule deadline reminders if a target date was set
      if (targetDate != null) {
        final created = goals.firstWhereOrNull((g) =>
            g.name == name && g.targetAmount == targetAmount);
        if (created != null) {
          try {
            await NotificationService.scheduleSavingsReminder(
              goalId: created.id,
              goalName: created.name,
              targetDate: targetDate,
            );
          } catch (e) {
            debugPrint('Notification scheduling skipped: $e');
          }
        }
      }
      CustomToast.successToast('Meta criada', 'Meta de poupança criada');
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('Error adding savings goal: $e');
      CustomToast.errorToast('Erro', 'Não foi possível criar a meta');
    }
  });

  /// Guardar dinheiro é transferência, não despesa.
  ///
  /// Antes isto só incrementava saved_amount: o contador da meta crescia sem
  /// o dinheiro sair de lugar nenhum, e o saldo das contas não refletia o que
  /// estava guardado. Agora a contribuição sai da conta escolhida e, se a
  /// meta tiver conta de poupança, entra nela — neutra na despesa do mês, que
  /// é o que o PRD pede: guardar não é gastar.
  Future<void> addSavings(
    String goalId,
    double amount, {
    required String fromAccountId,
  }) => audited('guardar_na_meta', () async {
    try {
      final goal = goals.firstWhereOrNull((g) => g.id == goalId);
      if (goal == null) return;

      await _tx.contributeToSavings(
        fromAccountId: fromAccountId,
        savingsAccountId: goal.savingsAccountId,
        amount: amount,
        date: DateTime.now(),
        description: 'Guardado para ${goal.name}',
      );

      final newSaved = goal.savedAmount + amount;
      await supabaseC
          .from('savings_goals')
          .update({'saved_amount': newSaved})
          .eq('id', goalId);
      final idx = goals.indexWhere((g) => g.id == goalId);
      if (idx != -1) goals[idx] = goal.copyWith(savedAmount: newSaved);
      if (newSaved >= goal.targetAmount) {
        CustomToast.successToast('Meta batida! 🎉', 'Você juntou tudo para ${goal.name}.');
        NotificationService.showMilestone(
          '${goal.emoji} Meta batida!',
          'Você juntou tudo para ${goal.name}. 🎉',
        );
      } else {
        CustomToast.successToast('Guardado!',
            '${Fmt.money(amount)} em ${goal.name} — saiu da conta, não '
            'entrou como despesa.');
      }
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('Error updating savings: $e');
      CustomToast.errorToast('Erro', 'Não foi possível atualizar a meta');
    }
  });

  Future<void> deleteGoal(String goalId) => audited('excluir_meta', () async {
    try {
      await supabaseC.from('savings_goals').delete().eq('id', goalId);
      goals.removeWhere((g) => g.id == goalId);
      await NotificationService.cancelSavingsReminder(goalId);
      CustomToast.successToast('Excluído', 'Meta de poupança removida');
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('Error deleting savings goal: $e');
      CustomToast.errorToast('Erro', 'Não foi possível excluir a meta');
    }
  });
}

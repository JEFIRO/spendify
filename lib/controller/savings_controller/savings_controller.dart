import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/savings_goal_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class SavingsController extends GetxController with LeDoBanco {
  final _tx = TransactionRepository();
  var goals = <SavingsGoal>[].obs;

  @override
  final carregando = false.obs;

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
        .from('savings_goals')
        .select('id, user_id, name, target_amount, saved_amount, emoji, '
            'target_date, savings_account_id, created_at')
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return () =>
        goals.assignAll([for (final l in linhas) SavingsGoal.fromMap(l)]);
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não foi possível carregar as metas');

  Future<void> addGoal({
    required String name,
    required double targetAmount,
    required String emoji,
    DateTime? targetDate,
    /// Conta onde o dinheiro guardado vai ficar. Sem ela, a contribuição sai
    /// da conta de origem sem destino registrado.
    String? savingsAccountId,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null) return;
    final nova = SavingsGoal(
      id: const Uuid().v4(),
      userId: userId,
      name: name,
      targetAmount: targetAmount,
      savedAmount: 0,
      emoji: emoji,
      targetDate: targetDate,
      savingsAccountId: savingsAccountId,
      createdAt: DateTime.now(),
    );
    await mudar(
      goals,
      (atual) => [nova, ...atual],
      gravar: () => audited(
        'criar_meta',
        () => supabaseC.from('savings_goals').upsert(
          {'id': nova.id, ...nova.toMap()},
          ignoreDuplicates: true,
        ),
      ),
      falhou: 'Não foi possível criar a meta.',
      deu: () {
        CustomToast.successToast('Meta criada', 'Meta de poupança criada');
        _lembrarDoPrazo(nova);
      },
    );
  }

  /// Schedule deadline reminders if a target date was set
  Future<void> _lembrarDoPrazo(SavingsGoal meta) async {
    final prazo = meta.targetDate;
    if (prazo == null) return;
    try {
      await NotificationService.scheduleSavingsReminder(
        goalId: meta.id,
        goalName: meta.name,
        targetDate: prazo,
      );
    } catch (e) {
      debugPrint('Notification scheduling skipped: $e');
    }
  }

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
  }) async {
    final goal = goals.firstWhereOrNull((g) => g.id == goalId);
    if (goal == null) return;
    final saida = _tx.contribuicaoParaMeta(
      fromAccountId: fromAccountId,
      savingsAccountId: goal.savingsAccountId,
      amount: amount,
      date: DateTime.now(),
      description: 'Guardado para ${goal.name}',
    );
    double? primeiraVez;
    await mudar(
      goals,
      (atual) => [
        for (final g in atual)
          g.id == goalId ? g.copyWith(savedAmount: g.savedAmount + amount) : g,
      ],
      gravar: () => audited('guardar_na_meta', () async {
        final (meta, jaSaiu) = await (
          supabaseC
              .from('savings_goals')
              .select('saved_amount')
              .eq('id', goalId)
              .single(),
          supabaseC
              .from('transactions')
              .select('id')
              .eq('id', saida.first.id!)
              .maybeSingle(),
        ).wait;
        final noBanco = (meta['saved_amount'] as num).toDouble();
        final antes = primeiraVez ??= noBanco;
        // A tentativa anterior foi até o fim; só a resposta se perdeu.
        if (jaSaiu != null && noBanco != antes) return;
        // Nesta ordem: se só metade gravar, a meta não pode crescer sem o
        // dinheiro ter saído da conta.
        if (jaSaiu == null) {
          await _tx.gravar([
            for (final t in saida) LinhaMudada(depois: t.toLinha()),
          ]);
        }
        await supabaseC
            .from('savings_goals')
            .update({'saved_amount': noBanco + amount}).eq('id', goalId);
      }),
      falhou: 'Não foi possível guardar na meta.',
      deu: () => _avisarQueGuardou(goal, amount,
          bateu: goal.savedAmount + amount >= goal.targetAmount),
    );
  }

  void _avisarQueGuardou(SavingsGoal goal, double amount,
      {required bool bateu}) {
    if (bateu) {
      CustomToast.successToast(
          'Meta batida! 🎉', 'Você juntou tudo para ${goal.name}.');
      NotificationService.showMilestone(
        '${goal.emoji} Meta batida!',
        'Você juntou tudo para ${goal.name}. 🎉',
      );
    } else {
      CustomToast.successToast(
          'Guardado!',
          '${Fmt.money(amount)} em ${goal.name} — saiu da conta, não '
              'entrou como despesa.');
    }
  }

  Future<void> deleteGoal(String goalId) async {
    await mudar(
      goals,
      (atual) => [
        for (final g in atual)
          if (g.id != goalId) g,
      ],
      gravar: () => audited('excluir_meta',
          () => supabaseC.from('savings_goals').delete().eq('id', goalId)),
      falhou: 'Não foi possível excluir a meta.',
      deu: () {
        CustomToast.successToast('Excluído', 'Meta de poupança removida');
        NotificationService.cancelSavingsReminder(goalId);
      },
    );
  }
}

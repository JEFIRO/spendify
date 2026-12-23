import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/group_model.dart';
import 'package:spendify/model/settlement_model.dart';
import 'package:spendify/model/split_model.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class SplitsController extends GetxController with LeDoBanco {
  final String groupId;
  SplitsController({required this.groupId});

  var splits = <SplitModel>[].obs;
  var members = <GroupMember>[].obs;
  @override
  final carregando = false.obs;
  var isSubmitting = false.obs;

  // Set true while GroupDetailScreen is mounted — suppresses notifications
  bool isScreenActive = false;

  // userId -> net balance (positive = they owe you, negative = you owe them)
  var myBalances = <String, double>{}.obs;

  // Simplified debt list for the whole group
  var simplifiedDebts = <DebtEntry>[].obs;

  static const _uuid = Uuid();

  RealtimeChannel? _channel;
  Worker? _contas;
  bool _loadPending = false;

  @override
  void onInit() {
    super.onInit();
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return;
    _contas = ever(splits, (_) => _recomputeBalances());
    carregar();
    _subscribe();
  }

  @override
  void onClose() {
    _channel?.unsubscribe();
    _contas?.dispose();
    super.onClose();
  }

  // ── Load ─────────────────────────────────────────────────────────────────────

  static const _comCotas = 'id, group_id, title, total_amount, paid_by, '
      'category, date, notes, created_by, created_at, '
      'split_shares(id, split_id, user_id, amount_owed, is_settled, '
      'settled_at)';

  static SplitModel _divisao(Map<String, dynamic> m) => SplitModel.fromMap(m)
    ..shares = [
      for (final s in m['split_shares'] as List? ?? const [])
        SplitShare.fromMap(s as Map<String, dynamic>),
    ];

  @override
  Future<Mostrar> ler() async {
    final (membros, divisoes) = await (
      supabaseC
          .from('group_members')
          .select('group_id, user_id, display_name, joined_at')
          .eq('group_id', groupId),
      supabaseC
          .from('splits')
          .select(_comCotas)
          .eq('group_id', groupId)
          .order('date', ascending: false),
    ).wait;
    return () {
      // Os nomes antes: as contas do grupo saem com eles.
      members.assignAll(membros.map(GroupMember.fromMap));
      splits.assignAll(divisoes.map(_divisao));
    };
  }

  /// Outra pessoa do grupo gravou: o que está guardado aqui não sabe disso.
  Future<void> _debouncedLoad() async {
    if (_loadPending) return;
    _loadPending = true;
    await Future.delayed(const Duration(milliseconds: 300));
    _loadPending = false;
    if (!isClosed) await atualizar();
  }

  // ── Realtime ──────────────────────────────────────────────────────────────────

  void _subscribe() {
    _channel = supabaseC
        .channel('splits:$groupId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'splits',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (payload) {
            _debouncedLoad();
            _notifyNewSplit(payload);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'splits',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (_) async => _debouncedLoad(),
        )
        // split_shares has no group_id but acceptable since scoped per group
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'split_shares',
          callback: (_) async => _debouncedLoad(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'settlements',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (_) async => _debouncedLoad(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'group_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (payload) async {
            await atualizar();

            // Local notification when someone else joins this group
            try {
              final uid = supabaseC.auth.currentUser?.id;
              final newUserId = payload.newRecord['user_id'] as String?;
              if (uid == null || newUserId == null || newUserId == uid) return;
              if (isScreenActive) return;

              final memberIndex =
                  members.indexWhere((m) => m.userId == newUserId);
              final name = memberIndex == -1
                  ? 'Alguém'
                  : members[memberIndex].displayName;

              await NotificationService.showSplitAlert(
                title: 'Novo participante',
                body: '$name entrou neste grupo.',
              );
            } catch (_) {}
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'group_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'group_id',
            value: groupId,
          ),
          callback: (payload) async {
            // Local notification when someone else leaves this group
            try {
              final uid = supabaseC.auth.currentUser?.id;
              final leftUserId = payload.oldRecord['user_id'] as String?;
              if (uid == null || leftUserId == null || leftUserId == uid) return;
              if (isScreenActive) return;

              final name =
                  (payload.oldRecord['display_name'] as String?) ?? 'Alguém';

              await NotificationService.showSplitAlert(
                title: 'Participante saiu',
                body: '$name saiu deste grupo.',
              );
            } catch (_) {}

            await atualizar();
          },
        )
        .subscribe();
  }

  // ── New-split notification (independent of debounce) ─────────────────────────

  Future<void> _notifyNewSplit(PostgresChangePayload payload) async {
    try {
      final uid = supabaseC.auth.currentUser?.id;
      if (uid == null) return;

      final splitId = payload.newRecord['id'] as String?;
      if (splitId == null) return;

      // Wait for split_shares to be written after the splits row
      await Future.delayed(const Duration(milliseconds: 600));

      // Suppress if the user is already viewing this group screen
      if (isScreenActive) return;

      final res = await supabaseC
          .from('splits')
          .select(_comCotas)
          .eq('id', splitId)
          .single();

      final split = _divisao(res);

      final shareIdx = split.shares.indexWhere((sh) => sh.userId == uid);
      final hasShare = shareIdx != -1;

      if (!hasShare && split.paidBy != uid) return;

      if (hasShare) {
        final myShare = split.shares[shareIdx];
        if (myShare.userId != split.paidBy && myShare.amountOwed > 0) {
          await NotificationService.showSplitAlert(
            title: 'Você deve em ${split.title}',
            body:
                'Sua parte nesta despesa é de R\$${myShare.amountOwed.toStringAsFixed(2)}.',
          );
        }
      } else if (split.paidBy == uid) {
        final pendingFromOthers = split.shares
            .where((s) => s.userId != uid && !s.isSettled)
            .fold<double>(0.0, (sum, s) => sum + s.amountOwed);

        if (pendingFromOthers > 0.01) {
          await NotificationService.showSplitAlert(
            title: 'Nova despesa em ${split.title}',
            body:
                'O grupo te deve R\$${pendingFromOthers.toStringAsFixed(2)} desta despesa.',
          );
        }
      }
    } catch (_) {}
  }

  // ── Create split ──────────────────────────────────────────────────────────────

  /// [id] nasce com o formulário: salvar de novo depois de uma falha grava por
  /// cima da mesma despesa, em vez de criar outra.
  Future<bool> createSplit({
    required String id,
    required String title,
    required double totalAmount,
    required String paidByUserId,
    required String category,
    required DateTime date,
    required Map<String, double> shares,
    String? notes,
  }) => audited('dividir_despesa', () async {
    isSubmitting.value = true;
    try {
      final uid = supabaseC.auth.currentUser?.id;
      if (uid == null) return false;

      final dateStr = date.toIso8601String().substring(0, 10);
      final divisao = {
        'id': id,
        'group_id': groupId,
        'title': title.trim(),
        'total_amount': totalAmount,
        'paid_by': paidByUserId,
        'category': category,
        'date': dateStr,
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes?.trim(),
        'created_by': uid,
      };
      final cotas = [
        for (final e in shares.entries)
          {
            'id': _uuid.v5(id, e.key),
            'split_id': id,
            'user_id': e.key,
            'amount_owed': e.value,
            'is_settled': e.key == paidByUserId,
          },
      ];
      final minha = paidByUserId == uid ? shares[uid] ?? 0 : 0;

      await supabaseC.from('splits').upsert(divisao);
      await Future.wait([
        supabaseC.from('split_shares').upsert(cotas),
        if (minha > 0)
          supabaseC.from('transactions').upsert({
            'id': _uuid.v5(id, 'transactions'),
            'user_id': uid,
            'amount': minha,
            'description': title.trim(),
            'type': 'expense',
            'category': category,
            'date': dateStr,
            'source': 'split',
            'split_id': id,
          }),
      ]);

      splits.assignAll([
        _divisao({
          ...divisao,
          'created_at': DateTime.now().toIso8601String(),
          'split_shares': cotas,
        }),
        for (final s in splits)
          if (s.id != id) s,
      ]..sort((a, b) => b.date.compareTo(a.date)));
      if (minha > 0) _avisarInicio();
      CustomToast.successToast('Adicionado', 'Despesa dividida');
      return true;
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('createSplit error: $e');
      CustomToast.errorToast('Erro', 'Não foi possível dividir a despesa');
      return false;
    } finally {
      isSubmitting.value = false;
    }
  });

  // ── Settle share ──────────────────────────────────────────────────────────────

  Future<void> settleShare({
    required SplitShare share,
    required SplitModel split,
  }) async {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return;

    final agora = DateTime.now();
    // Os ids saem da cota: quitar de novo a mesma não lança duas vezes.
    Map<String, dynamic> lancamento(String tipo, String descricao) => {
          'id': _uuid.v5(share.id, tipo),
          'user_id': uid,
          'amount': share.amountOwed,
          'description': descricao,
          'type': tipo,
          'category': split.category,
          'date': agora.toIso8601String().substring(0, 10),
          'source': 'settlement',
          'split_id': split.id,
        };
    final lancamentos = [
      // Transaction for the payer (income)
      if (split.paidBy == uid)
        lancamento(
            'income', '${_nameOf(share.userId)} quitou "${split.title}"'),
      // Transaction for the debtor (expense)
      if (share.userId == uid)
        lancamento(
            'expense', '"${split.title}" quitado com ${_nameOf(split.paidBy)}'),
    ];

    final quitada = share.copyWith(isSettled: true, settledAt: agora);
    await mudar(
      splits,
      (atual) => [
        for (final s in atual) s.id == split.id ? s.comCota(quitada) : s,
      ],
      gravar: () => audited('quitar_cota', () async {
        await supabaseC.from('split_shares').update({
          'is_settled': true,
          'settled_at': agora.toIso8601String(),
        }).eq('id', share.id);
        await Future.wait([
          supabaseC.from('settlements').upsert({
            'id': _uuid.v5(share.id, 'settlements'),
            'group_id': groupId,
            'from_user': share.userId,
            'to_user': split.paidBy,
            'amount': share.amountOwed,
          }, ignoreDuplicates: true),
          if (lancamentos.isNotEmpty)
            supabaseC
                .from('transactions')
                .upsert(lancamentos, ignoreDuplicates: true),
        ]);
      }),
      falhou: 'Não foi possível quitar a cota.',
      deu: () {
        CustomToast.successToast('Quitado', 'Cota marcada como quitada');
        if (lancamentos.isNotEmpty) _avisarInicio();
      },
    );
  }

  /// O que se lança aqui não passa pela tela de lançar: sem isto, os avisos de
  /// orçamento não ficam sabendo.
  void _avisarInicio() {
    if (!Get.isRegistered<HomeController>()) return;
    unawaited(Get.find<HomeController>().fetchTotalBalanceData());
  }

  // ── Balance computation ───────────────────────────────────────────────────────

  void _recomputeBalances() {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return;

    final memberIds = {
      ...members.map((m) => m.userId),
      ...splits.expand((s) => [s.paidBy, ...s.shares.map((sh) => sh.userId)]),
    };
    final Map<String, double> net = {for (final id in memberIds) id: 0.0};
    final Map<String, double> my = {};

    for (final split in splits) {
      for (final share in split.shares) {
        if (share.isSettled) continue;
        if (share.userId == split.paidBy) continue;

        net[split.paidBy] = (net[split.paidBy] ?? 0) + share.amountOwed;
        net[share.userId] = (net[share.userId] ?? 0) - share.amountOwed;

        if (split.paidBy == uid) {
          my[share.userId] = (my[share.userId] ?? 0) + share.amountOwed;
        } else if (share.userId == uid) {
          my[split.paidBy] = (my[split.paidBy] ?? 0) - share.amountOwed;
        }
      }
    }

    myBalances.value = my;
    simplifiedDebts.value = _simplifyDebts(net);
  }

  // Greedy O(N²) simplify debts algorithm
  List<DebtEntry> _simplifyDebts(Map<String, double> net) {
    final creditorKeys = net.keys.where((k) => net[k]! > 0.01).toList()
      ..sort((a, b) => net[b]!.compareTo(net[a]!));
    final debtorKeys = net.keys.where((k) => net[k]! < -0.01).toList()
      ..sort((a, b) => net[a]!.compareTo(net[b]!));

    final creditAmts = {for (final k in creditorKeys) k: net[k]!};
    final debtAmts = {for (final k in debtorKeys) k: -net[k]!};

    final result = <DebtEntry>[];
    int i = 0, j = 0;

    while (i < creditorKeys.length && j < debtorKeys.length) {
      if (i >= creditorKeys.length || j >= debtorKeys.length) break;

      final creditor = creditorKeys[i];
      final debtor = debtorKeys[j];
      final settle = min(creditAmts[creditor]!, debtAmts[debtor]!);

      if (settle > 0.01) {
        result.add(DebtEntry(
          fromUserId: debtor,
          fromName: _nameOf(debtor),
          toUserId: creditor,
          toName: _nameOf(creditor),
          amount: settle,
        ));
      }

      creditAmts[creditor] = creditAmts[creditor]! - settle;
      debtAmts[debtor] = debtAmts[debtor]! - settle;

      if (creditAmts[creditor]! < 0.01) i++;
      if (debtAmts[debtor]! < 0.01) j++;
    }

    return result;
  }

  // ── Helpers ───────────────────────────────────────────────────────────────────

  String _nameOf(String userId) {
    try {
      return members.firstWhere((m) => m.userId == userId).displayName;
    } catch (_) {
      return 'Participante';
    }
  }

  String nameOf(String userId) => _nameOf(userId);

  double myTotalOwed() =>
      myBalances.values.where((v) => v < 0).fold(0.0, (s, v) => s + v.abs());

  double totalOwedToMe() =>
      myBalances.values.where((v) => v > 0).fold(0.0, (s, v) => s + v);
}

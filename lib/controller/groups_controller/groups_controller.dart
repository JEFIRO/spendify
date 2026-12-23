import 'dart:math';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/group_model.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class GroupsController extends GetxController with LeDoBanco {
  final groups = <GroupModel>[].obs;

  @override
  final carregando = false.obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  /// Os grupos de quem pede e, dentro de cada um, todos os participantes, numa
  /// consulta só.
  @override
  Future<Mostrar> ler() async {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return () {};

    final linhas = await supabaseC
        .from('group_members')
        .select('groups(id, name, emoji, invite_code, created_by, created_at, '
            'group_members(group_id, user_id, display_name, joined_at))')
        .eq('user_id', uid);
    final lidos = [
      for (final l in linhas)
        GroupModel.fromMap(l['groups'] as Map<String, dynamic>)
          ..members = [
            for (final m in l['groups']['group_members'] as List)
              GroupMember.fromMap(m as Map<String, dynamic>),
          ],
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return () => groups.assignAll(lidos);
  }

  /// Este controlador sobrevive ao logout: quem entrar depois não pode ver os
  /// grupos de quem saiu.
  @override
  void limpar() {
    super.limpar();
    groups.clear();
  }

  Future<GroupModel?> createGroup(String name, String emoji) => audited('criar_grupo', () async {
    try {
      final uid = supabaseC.auth.currentUser?.id;
      if (uid == null) return null;

      final (code, displayName) =
          await (_generateUniqueCode(), _getDisplayName(uid)).wait;

      final res = await supabaseC
          .from('groups')
          .insert({
            'name': name.trim(),
            'emoji': emoji,
            'invite_code': code,
            'created_by': uid,
          })
          .select()
          .single();

      final group = GroupModel.fromMap(res)
        ..members = [
          GroupMember(
            groupId: res['id'] as String,
            userId: uid,
            displayName: displayName,
            joinedAt: DateTime.now(),
          ),
        ];
      await supabaseC.from('group_members').insert({
        'group_id': group.id,
        'user_id': uid,
        'display_name': displayName,
      });

      groups.insert(0, group);
      return group;
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('GroupsController.createGroup error: $e');
      CustomToast.errorToast('Erro', 'Não foi possível criar o grupo');
      return null;
    }
  });

  Future<bool> joinGroup(String code) => audited('entrar_no_grupo', () async {
    try {
      final uid = supabaseC.auth.currentUser?.id;
      if (uid == null) return false;

      final (res, displayName) = await (
        supabaseC
            .from('groups')
            .select('id, name')
            .eq('invite_code', code.toUpperCase().trim())
            .maybeSingle(),
        _getDisplayName(uid),
      ).wait;

      if (res == null) {
        CustomToast.errorToast('Código inválido', 'Nenhum grupo com esse código');
        return false;
      }

      final groupId = res['id'] as String;

      try {
        // ✅ Use unique constraint + catch duplicate instead of pre-check query
        await supabaseC.from('group_members').insert({
          'group_id': groupId,
          'user_id': uid,
          'display_name': displayName,
        });
      } catch (e) {
        final msg = e.toString();
        if (msg.contains('duplicate') ||
            msg.contains('23505') ||
            msg.contains('unique')) {
          CustomToast.errorToast(
              'Você já está no grupo', 'Você já participa deste grupo');
          return false;
        }
        rethrow;
      }

      CustomToast.successToast('Entrou!', 'Você entrou em ${res['name']}');
      return true;
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('GroupsController.joinGroup error: $e');
      CustomToast.errorToast('Erro', 'Não foi possível entrar no grupo');
      return false;
    }
  });

  Future<void> leaveGroup(String groupId) => audited('sair_do_grupo', () async {
    try {
      final uid = supabaseC.auth.currentUser?.id;
      if (uid == null) return;

      // Prevent leaving if there are unsettled balances in this group
      final dues = await supabaseC
          .from('split_shares')
          .select('amount_owed, is_settled, splits!inner(group_id, paid_by)')
          .eq('user_id', uid)
          .eq('splits.group_id', groupId);

      double net = 0.0;
      for (final row in dues) {
        if (row['is_settled'] == true) continue;
        final amt = (row['amount_owed'] as num?)?.toDouble() ?? 0.0;
        final paidBy = row['splits']['paid_by'] as String?;
        if (amt <= 0 || paidBy == null) continue;

        if (paidBy == uid) {
          // Others owe me
          net += amt;
        } else {
          // I owe someone else
          net -= amt;
        }
      }

      if (net.abs() > 0.01) {
        CustomToast.errorToast(
          'Não dá para sair',
          'Você ainda tem saldos em aberto neste grupo.',
        );
        return;
      }

      await supabaseC
          .from('group_members')
          .delete()
          .eq('group_id', groupId)
          .eq('user_id', uid);

      groups.removeWhere((g) => g.id == groupId);
      CustomToast.successToast('Saiu do grupo', 'Você saiu do grupo');
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('GroupsController.leaveGroup error: $e');
      CustomToast.errorToast('Erro', 'Não foi possível sair do grupo');
    }
  });

  // ── Helpers ──────────────────────────────────────────────────────────────────

  Future<String> _getDisplayName(String uid) async {
    try {
      final res = await supabaseC
          .from('users')
          .select('name')
          .eq('id', uid)
          .maybeSingle();
      return (res?['name'] as String?) ?? 'Participante';
    } catch (_) {
      return 'Participante';
    }
  }

  Future<String> _generateUniqueCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();

    String code;
    bool exists;
    do {
      final p1 =
          List.generate(3, (_) => chars[rand.nextInt(chars.length)]).join();
      final p2 =
          List.generate(3, (_) => chars[rand.nextInt(chars.length)]).join();
      code = '$p1-$p2';

      final res = await supabaseC
          .from('groups')
          .select('id')
          .eq('invite_code', code)
          .maybeSingle();
      exists = res != null;
    } while (exists);

    return code;
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:spendify/auditoria/audit_logger.dart';
import '../../main.dart';
import '../../services/cache_de_leitura.dart';

/// As operações da seção 10 do PRD: auditoria, consentimento, preferências de
/// alerta, exportação e exclusão da conta.
class PrivacyRepository {
  const PrivacyRepository();

  String get _uid => supabaseC.auth.currentUser?.id ?? '';

  // ------------------------------------------------------------ auditoria

  /// Registra uma ação sensível.
  ///
  /// Nunca lança: uma falha ao auditar não pode impedir a ação em si, nem
  /// aparecer como erro para quem só quis aprovar um mês. Mas também não
  /// desaparece em silêncio — vai para o log.
  Future<void> registrar({
    required String acao,
    required String entidade,
    String? entidadeId,
    Map<String, dynamic>? antes,
    Map<String, dynamic>? depois,
    String? userId,
  }) async {
    try {
      await supabaseC.rpc('audit', params: {
        'p_user': userId ?? _uid,
        'p_acao': acao,
        'p_entidade': entidade,
        'p_entidade_id': entidadeId,
        'p_antes': antes,
        'p_depois': depois,
      });
    } catch (e) {
      // ignore: avoid_print
      print('audit falhou ($acao/$entidade): $e');
    }
  }

  Future<List<Map<String, dynamic>>> historico({int limite = 50}) async {
    final rows = await supabaseC
        .from('audit_log')
        .select()
        .order('criado_em', ascending: false)
        .limit(limite);
    return rows.map<Map<String, dynamic>>(Map<String, dynamic>.from).toList();
  }

  // --------------------------------------------------------- consentimento

  Future<List<Map<String, dynamic>>> consentimentos() async {
    final rows = await supabaseC
        .from('consents')
        .select()
        .eq('user_id', _uid)
        .order('aceito_em', ascending: false);
    return rows.map<Map<String, dynamic>>(Map<String, dynamic>.from).toList();
  }

  /// [id] é posto por quem chama: repetir não registra duas vezes.
  Future<void> aceitar(String tipo, String versao, {required String id}) => audited('aceitar_termo', () async {
    await supabaseC.from('consents').upsert({
      'id': id,
      'user_id': _uid,
      'tipo': tipo,
      'versao': versao,
    }, ignoreDuplicates: true);
    await registrar(acao: 'aceitou_consentimento', entidade: 'consents',
        depois: {'tipo': tipo, 'versao': versao});
  });

  // ------------------------------------------------- preferências de alerta

  Future<Map<String, dynamic>> preferencias() async =>
      await _gravadas() ??
      await LeituraDeTela.direto(
          () async => await _gravadas() ?? await _comOsPadroes());

  Future<Map<String, dynamic>?> _gravadas() => supabaseC
      .from('notification_preferences')
      .select()
      .eq('user_id', _uid)
      .maybeSingle();

  /// Primeira vez: cria com os padrões da tabela. Sem isto a tela abriria vazia
  /// e o cliente pensaria que nenhum alerta está ligado.
  Future<Map<String, dynamic>> _comOsPadroes() async {
    final criado = await supabaseC
        .from('notification_preferences')
        .insert({'user_id': _uid})
        .select()
        .single();
    return Map<String, dynamic>.from(criado);
  }

  Future<void> salvarPreferencia(String campo, bool valor) => audited('alterar_aviso', () async {
    await supabaseC.from('notification_preferences').update({
      campo: valor,
      'atualizado_em': DateTime.now().toIso8601String(),
    }).eq('user_id', _uid);
  });

  // ------------------------------------------------------------- exportação

  /// Todos os dados do cliente, em JSON.
  Future<Map<String, dynamic>> exportarTudo() => audited('exportar_dados', () async {
    final j = await supabaseC.rpc('export_my_data');
    // Nunca lança, e quem pediu os dados não precisa esperar por ele.
    unawaited(registrar(acao: 'exportou_dados', entidade: 'users'));
    return Map<String, dynamic>.from(j as Map);
  });

  String exportarTudoComoTexto(Map<String, dynamic> dados) =>
      const JsonEncoder.withIndent('  ').convert(dados);

  // --------------------------------------------------------------- exclusão

  /// Apaga a conta e os dados. Não tem volta.
  Future<Map<String, dynamic>> excluirConta() => audited('excluir_conta', () async {
    final j = await supabaseC.rpc('delete_my_account');
    return Map<String, dynamic>.from(j as Map);
  });
}

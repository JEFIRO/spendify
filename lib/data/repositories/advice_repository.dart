import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/advice_models.dart';

/// Recomendações e reuniões, dos dois lados.
///
/// Quem pode mudar o quê mora no banco (migrações 0017 e 0018), não aqui. Este
/// repositório só pede; se a tentativa for inválida, o Postgres recusa. Repetir
/// a regra em Dart criaria duas versões dela, e a hora de descobrir seria
/// quando discordassem.
class AdviceRepository {
  String get _uid => supabaseC.auth.currentUser!.id;

  // ── recomendações ─────────────────────────────────────────────────────────

  Future<List<Recommendation>> recomendacoes(String clientId) async {
    final linhas = await supabaseC
        .from('recommendations')
        .select()
        .eq('client_id', clientId)
        .order('created_at', ascending: false);
    return linhas.map<Recommendation>(Recommendation.fromJson).toList();
  }

  /// As minhas, como cliente.
  Future<List<Recommendation>> minhasRecomendacoes() => recomendacoes(_uid);

  Future<void> recomendar({
    required String clientId,
    required String titulo,
    String? corpo,
    DateTime? mes,
  }) => audited('recomendar', () async {
    await supabaseC.from('recommendations').insert({
      'professional_id': _uid,
      'client_id': clientId,
      'title': titulo,
      if (corpo != null && corpo.trim().isNotEmpty) 'body': corpo.trim(),
      if (mes != null)
        'reference_month':
            DateTime(mes.year, mes.month).toIso8601String().split('T').first,
    });
  });

  /// A decisão do cliente. `decided_at` quem põe é o gatilho, não nós.
  Future<void> decidir({
    required String id,
    required AdviceStatus para,
    String? nota,
  }) => audited('decidir_recomendacao', () async {
    await supabaseC.from('recommendations').update({
      'status': para.wire,
      if (nota != null && nota.trim().isNotEmpty) 'client_note': nota.trim(),
    }).eq('id', id);
  });

  Future<void> retirar(String id) => audited('retirar_recomendacao', () async {
    await supabaseC.from('recommendations').delete().eq('id', id);
  });

  // ── reuniões ──────────────────────────────────────────────────────────────

  Future<List<Meeting>> reunioes(String clientId) async {
    final linhas = await supabaseC
        .from('meetings')
        .select()
        .eq('client_id', clientId)
        .order('scheduled_at', ascending: false);
    return linhas.map<Meeting>(Meeting.fromJson).toList();
  }

  Future<List<Meeting>> minhasReunioes() => reunioes(_uid);

  Future<void> marcar({
    required String clientId,
    required DateTime quando,
    String? observacoes,
    String? link,
  }) => audited('marcar_reuniao', () async {
    await supabaseC.from('meetings').insert({
      'professional_id': _uid,
      'client_id': clientId,
      'scheduled_at': quando.toUtc().toIso8601String(),
      if (observacoes != null && observacoes.trim().isNotEmpty)
        'notes': observacoes.trim(),
      if (link != null && link.trim().isNotEmpty) 'external_link': link.trim(),
    });
  });

  /// O que o cliente quer tratar. É o único campo que ele mexe.
  Future<void> anotarNaReuniao(String id, String texto) =>
      audited('anotar_na_reuniao', () async {
    await supabaseC
        .from('meetings')
        .update({'client_notes': texto.trim()}).eq('id', id);
  });

  Future<void> mudarEstado(String id, String estado) =>
      audited('mudar_reuniao', () async {
    await supabaseC.from('meetings').update({'status': estado}).eq('id', id);
  });

  Future<void> desmarcar(String id) => audited('desmarcar_reuniao', () async {
    await supabaseC.from('meetings').delete().eq('id', id);
  });
}

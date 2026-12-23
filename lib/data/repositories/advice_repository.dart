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

  /// O id nasce na tela: repetir não recomenda duas vezes.
  Future<void> recomendar(Recommendation r, {DateTime? mes}) => audited('recomendar', () async {
    await supabaseC.from('recommendations').upsert({
      'id': r.id,
      'professional_id': r.professionalId,
      'client_id': r.clientId,
      'title': r.title,
      if (r.body != null) 'body': r.body,
      if (mes != null)
        'reference_month':
            DateTime(mes.year, mes.month).toIso8601String().split('T').first,
    }, ignoreDuplicates: true);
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

  /// O id nasce na tela: repetir não marca duas vezes.
  Future<void> marcar(Meeting m) => audited('marcar_reuniao', () async {
    await supabaseC.from('meetings').upsert({
      'id': m.id,
      'professional_id': m.professionalId,
      'client_id': m.clientId,
      'scheduled_at': m.scheduledAt.toUtc().toIso8601String(),
      if (m.notes != null) 'notes': m.notes,
      if (m.externalLink != null) 'external_link': m.externalLink,
    }, ignoreDuplicates: true);
  });

  /// O que o cliente quer tratar. É o único campo que ele mexe.
  Future<void> anotarNaReuniao(String id, String texto) => audited('anotar_na_reuniao', () async {
    await supabaseC
        .from('meetings')
        .update({'client_notes': texto.trim()}).eq('id', id);
  });

  Future<void> mudarEstado(String id, String estado) => audited('mudar_reuniao', () async {
    await supabaseC.from('meetings').update({'status': estado}).eq('id', id);
  });

  Future<void> desmarcar(String id) => audited('desmarcar_reuniao', () async {
    await supabaseC.from('meetings').delete().eq('id', id);
  });
}

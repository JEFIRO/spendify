import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/month_closure_model.dart';

/// Fechamento mensal.
///
/// As regras de quem pode mover o quê moram no banco (migração 0014), não
/// aqui. Este repositório só pede a mudança; se a tentativa for inválida, o
/// Postgres recusa. Repetir a regra em Dart criaria duas versões dela, e a
/// hora de descobrir seria quando discordassem.
class MonthClosureRepository {
  String get _uid => supabaseC.auth.currentUser!.id;

  static String _mes(DateTime d) =>
      DateTime(d.year, d.month, 1).toIso8601String().split('T').first;

  /// O fechamento de um mês. Sem linha no banco, o mês está aberto.
  Future<MonthClosure> doMes(DateTime mes, {String? userId}) async {
    final uid = userId ?? _uid;
    final linha = await supabaseC
        .from('month_closures')
        .select()
        .eq('user_id', uid)
        .eq('month', _mes(mes))
        .maybeSingle();

    return linha == null
        ? MonthClosure.aberto(uid, mes)
        : MonthClosure.fromJson(linha);
  }

  /// Os últimos fechamentos, do mais recente para trás.
  Future<List<MonthClosure>> historico({String? userId, int limite = 12}) async {
    final linhas = await supabaseC
        .from('month_closures')
        .select()
        .eq('user_id', userId ?? _uid)
        .order('month', ascending: false)
        .limit(limite);
    return linhas.map<MonthClosure>(MonthClosure.fromJson).toList();
  }

  /// Encerra o mês e manda revisar.
  ///
  /// Cria a linha se ainda não existir: um mês que nunca foi encerrado não
  /// tem registro, e é isso que o deixa aberto.
  Future<void> encerrar(DateTime mes) => audited('encerrar_mes', () async {
    final existente = await doMes(mes);
    if (existente.id == null) {
      await supabaseC.from('month_closures').insert({
        'user_id': _uid,
        'month': _mes(mes),
      });
    }
    await supabaseC
        .from('month_closures')
        .update({'status': 'submitted'})
        .eq('user_id', _uid)
        .eq('month', _mes(mes));
  });

  /// Quem revisa os meses de quem está usando o app. É a mesma pergunta que
  /// `tem_revisor()` faz no banco; aqui ela separa "não tem" de "falta
  /// autorizar", que a tela trata de jeitos diferentes.
  Future<Revisor> revisor() async {
    final (vinculos, aceites) = await (
      supabaseC
          .from('client_professional_links')
          .select('id')
          .eq('client_id', _uid)
          .eq('status', 'active')
          .limit(1),
      supabaseC
          .from('consents')
          .select('id')
          .eq('user_id', _uid)
          .eq('tipo', 'uso_profissional')
          .isFilter('revogado_em', null)
          .limit(1),
    ).wait;
    if (vinculos.isEmpty) return Revisor.nenhum;
    return aceites.isEmpty ? Revisor.semAutorizacao : Revisor.autorizado;
  }

  /// Cliente sem revisor: desfaz o encerramento. Com revisor, o banco recusa.
  Future<void> reabrir(DateTime mes) => audited('reabrir_mes', () async {
    await supabaseC
        .from('month_closures')
        .update({'status': 'open'})
        .eq('user_id', _uid)
        .eq('month', _mes(mes));
  });

  /// Profissional: reabre um mês que já tinha aprovado, dizendo o que corrigir.
  ///
  /// O `select().single()` faz falhar o que a RLS barra: sem ele, nenhuma linha
  /// mudaria e a tela diria que reabriu.
  Future<void> reabrirAprovado({
    required String clientId,
    required DateTime mes,
    required String nota,
  }) => audited('reabrir_mes', () async {
    await supabaseC
        .from('month_closures')
        .update({'status': 'changes_requested', 'review_note': nota})
        .eq('user_id', clientId)
        .eq('month', _mes(mes))
        .eq('status', 'approved')
        .select('id')
        .single();
  });

  /// Profissional: pede complementação, dizendo o que falta.
  Future<void> pedirComplementacao({
    required String clientId,
    required DateTime mes,
    required String nota,
  }) => audited('pedir_complementacao', () async {
    await supabaseC
        .from('month_closures')
        .update({'status': 'changes_requested', 'review_note': nota})
        .eq('user_id', clientId)
        .eq('month', _mes(mes));
  });

  /// Profissional: aprova o mês, o que libera o relatório.
  Future<void> aprovar({
    required String clientId,
    required DateTime mes,
    String? pontosIdentificados,
    String? planoDeAcoes,
  }) => audited('aprovar_mes', () async {
    await supabaseC
        .from('month_closures')
        .update({
          'status': 'approved',
          if (pontosIdentificados != null)
            'pontos_identificados': pontosIdentificados,
          if (planoDeAcoes != null) 'plano_de_acoes': planoDeAcoes,
        })
        .eq('user_id', clientId)
        .eq('month', _mes(mes));
  });
}

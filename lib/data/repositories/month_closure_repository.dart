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
  Future<void> encerrar(DateTime mes) async {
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
  }

  /// Profissional: pede complementação, dizendo o que falta.
  Future<void> pedirComplementacao({
    required String clientId,
    required DateTime mes,
    required String nota,
  }) async {
    await supabaseC
        .from('month_closures')
        .update({'status': 'changes_requested', 'review_note': nota})
        .eq('user_id', clientId)
        .eq('month', _mes(mes));
  }

  /// Profissional: aprova o mês, o que libera o relatório.
  Future<void> aprovar({
    required String clientId,
    required DateTime mes,
    String? pontosIdentificados,
    String? planoDeAcoes,
  }) async {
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
  }

  /// Salva os blocos 6 e 8 sem aprovar.
  ///
  /// Separado da aprovação porque o profissional escreve a análise enquanto
  /// revisa, e pode fechar a tela antes de decidir. Perder o texto escrito
  /// porque ele ainda não bateu o martelo seria o tipo de coisa que faz
  /// alguém não escrever da próxima vez.
  Future<void> salvarAnalise({
    required String clientId,
    required DateTime mes,
    String? pontosIdentificados,
    String? planoDeAcoes,
  }) async {
    await supabaseC
        .from('month_closures')
        .update({
          'pontos_identificados': pontosIdentificados,
          'plano_de_acoes': planoDeAcoes,
        })
        .eq('user_id', clientId)
        .eq('month', _mes(mes));
  }
}

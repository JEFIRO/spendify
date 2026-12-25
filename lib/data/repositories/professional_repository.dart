import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/professional_models.dart';

/// Leitura do painel profissional.
///
/// Tudo aqui é leitura do que é do cliente, menos as anotações, que são do
/// profissional. A RLS decide o que aparece — nenhuma consulta filtra por
/// vínculo à mão, porque uma consulta que se protege sozinha mente: basta
/// esquecer um `where` para vazar, e nada avisa.
class ProfessionalRepository {
  /// Os clientes vinculados, com o resumo do mês.
  Future<List<ClientOverview>> clientes() async {
    final linhas = await supabaseC
        .from('client_overview')
        .select()
        .order('client_name');
    return linhas.map<ClientOverview>(ClientOverview.fromJson).toList();
  }

  /// Os ids de todos os vínculos ativos, autorizados ou não.
  Future<Set<String>> vinculados() async {
    final linhas = await supabaseC
        .from('client_professional_links')
        .select('client_id')
        .eq('professional_id', supabaseC.auth.currentUser!.id)
        .eq('status', 'active');
    return {for (final l in linhas) l['client_id'] as String};
  }

  Future<ClientOverview?> cliente(String clientId) async {
    final linha = await supabaseC
        .from('client_overview')
        .select()
        .eq('client_id', clientId)
        .maybeSingle();
    return linha == null ? null : ClientOverview.fromJson(linha);
  }

  /// Gasto por categoria no mês, do maior para o menor.
  Future<List<({String categoria, double total})>> porCategoria(
    String clientId,
    DateTime mes,
  ) async {
    final inicio = DateTime(mes.year, mes.month, 1);
    final fim = DateTime(mes.year, mes.month + 1, 0);

    final linhas = await supabaseC
        .from('transactions')
        .select('category, amount')
        .eq('user_id', clientId)
        .eq('type', 'expense')
        .eq('confirmation_status', 'confirmed')
        .gte('date', inicio.toIso8601String().split('T').first)
        .lte('date', fim.toIso8601String().split('T').first);

    final soma = <String, double>{};
    for (final l in linhas) {
      final c = (l['category'] as String?) ?? 'Outros';
      soma[c] = (soma[c] ?? 0) + ((l['amount'] as num?)?.toDouble() ?? 0);
    }

    final saida = soma.entries
        .map((e) => (categoria: e.key, total: e.value))
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    return saida;
  }

  /// Receitas, despesas e margem dos últimos meses, do mais antigo ao atual.
  Future<List<({DateTime mes, double receita, double despesa, double margem})>>
      comparacaoMensal(String clientId, {int meses = 6}) async {
    final agora = DateTime.now();
    final desde = DateTime(agora.year, agora.month - (meses - 1), 1);

    final linhas = await supabaseC
        .from('monthly_summary')
        .select()
        .eq('user_id', clientId)
        .gte('month', desde.toIso8601String().split('T').first)
        .order('month');

    return linhas
        .map((l) => (
              mes: DateTime.parse(l['month'] as String),
              receita: (l['income'] as num?)?.toDouble() ?? 0,
              despesa: (l['expense'] as num?)?.toDouble() ?? 0,
              margem: (l['margin'] as num?)?.toDouble() ?? 0,
            ))
        .toList();
  }

  // ── anotações privadas ────────────────────────────────────────────────────

  Future<List<ProfessionalNote>> anotacoes(String clientId) async {
    final linhas = await supabaseC
        .from('professional_notes')
        .select()
        .eq('client_id', clientId)
        .order('created_at', ascending: false);
    return linhas.map<ProfessionalNote>(ProfessionalNote.fromJson).toList();
  }

  /// O id nasce na tela: repetir não anota duas vezes.
  Future<void> anotar(ProfessionalNote n) => audited('anotar_no_cliente', () async {
    await supabaseC.from('professional_notes').upsert({
      'id': n.id,
      'professional_id': n.professionalId,
      'client_id': n.clientId,
      'body': n.body,
    }, ignoreDuplicates: true);
  });

  Future<void> apagarAnotacao(String id) => audited('apagar_anotacao', () async {
    await supabaseC.from('professional_notes').delete().eq('id', id);
  });
}

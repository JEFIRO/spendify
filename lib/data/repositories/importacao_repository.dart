// O que a importação de planilha lê e grava no banco.

import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/livro_do_mes.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/csv/importacao_csv.dart';
import 'package:spendify/model/csv/leitura_csv.dart';

class ImportacaoRepository {
  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  /// Todas as marcas do que já entrou.
  Future<Set<String>> marcas() async => {
        for (final h in await paginado((de, ate) => supabaseC
            .from('sms_imported_hashes')
            .select('sms_hash')
            .eq('user_id', _uid)
            .order('sms_hash', ascending: true)
            .range(de, ate)))
          if (h['sms_hash'] case final String marca) marca,
      };

  /// Da mais nova para a mais antiga.
  Future<List<ImportacaoCsv>> historico() async {
    // Todas as colunas, e não as novas pelo nome: assim a tela abre também num
    // banco que ainda não recebeu a 0045.
    final linhas = await supabaseC
        .from('csv_imports')
        .select()
        .eq('user_id', _uid)
        .order('imported_at', ascending: false)
        .limit(200);
    return linhas.map<ImportacaoCsv>(ImportacaoCsv.fromJson).toList();
  }

  /// O dia 1º de cada mês que já foi enviado ou aprovado: nada entra neles.
  Future<Set<DateTime>> mesesFechados() async {
    final linhas = await supabaseC
        .from('month_closures')
        .select('month')
        .eq('user_id', _uid)
        .inFilter('status', ['submitted', 'approved']);
    return {
      for (final l in linhas) DateTime.parse(l['month'] as String),
    };
  }

  /// A última categoria que a pessoa deu a cada descrição.
  Future<Map<String, String>> categoriasUsadas() async {
    final linhas = await supabaseC
        .from('transactions')
        .select('description, category, type')
        .eq('user_id', _uid)
        .inFilter('type', ['income', 'expense'])
        .neq('category', 'Outros')
        .order('date', ascending: false)
        .limit(1000);
    final usadas = <String, String>{};
    for (final l in linhas) {
      usadas.putIfAbsent(
          chaveDoHistorico(l['description'] as String? ?? '',
              despesa: l['type'] == 'expense'),
          () => l['category'] as String);
    }
    return usadas;
  }

  /// Tira tudo que a importação trouxe, numa transação só. Devolve quantos
  /// lançamentos saíram.
  Future<int> desfazer(String id) => audited('desfazer_importacao', () async =>
      await supabaseC.rpc('desfazer_importacao', params: {'p_id': id}) as int);
}

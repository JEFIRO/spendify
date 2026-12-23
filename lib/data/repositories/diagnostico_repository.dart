// Os dados de diagnóstico do próprio cliente (0039_auditoria_do_piloto.sql).
// A política do banco só devolve as linhas dele; o filtro não é feito aqui.

import 'package:spendify/main.dart';

class ResumoDoDiagnostico {
  const ResumoDoDiagnostico({
    required this.total,
    required this.relatos,
    required this.porTipo,
    this.primeiro,
    this.ultimo,
  });

  factory ResumoDoDiagnostico.fromJson(Map<String, dynamic> j) =>
      ResumoDoDiagnostico(
        total: (j['total'] as num?)?.toInt() ?? 0,
        relatos: (j['relatos'] as num?)?.toInt() ?? 0,
        porTipo: {
          for (final e in ((j['por_tipo'] as Map?) ?? const {}).entries)
            '${e.key}': (e.value as num).toInt(),
        },
        primeiro: DateTime.tryParse('${j['primeiro']}')?.toLocal(),
        ultimo: DateTime.tryParse('${j['ultimo']}')?.toLocal(),
      );

  final int total;
  final int relatos;
  final Map<String, int> porTipo;
  final DateTime? primeiro;
  final DateTime? ultimo;
}

class DiagnosticoRepository {
  const DiagnosticoRepository();

  Future<ResumoDoDiagnostico> resumo() async =>
      ResumoDoDiagnostico.fromJson(Map<String, dynamic>.from(
          await supabaseC.rpc('resumo_dos_meus_diagnosticos') as Map));

  /// Todos os eventos do cliente, em páginas: três meses de uso passam do
  /// limite de linhas de uma resposta.
  Stream<List<Map<String, dynamic>>> eventos({int porPagina = 1000}) async* {
    for (var de = 0;; de += porPagina) {
      final linhas = await supabaseC
          .from('audit_events')
          .select()
          .order('ts_utc')
          .order('id')
          .range(de, de + porPagina - 1);
      if (linhas.isNotEmpty) yield linhas;
      if (linhas.length < porPagina) return;
    }
  }

  Future<List<Map<String, dynamic>>> relatos() =>
      supabaseC
      .from('bug_reports')
      .select('*, anexo:bug_report_anexos(imagem)')
      .order('ts_utc');

  Future<void> apagar() => supabaseC.rpc('apagar_meus_diagnosticos');
}

// Uma importação feita, como o histórico mostra. Do arquivo só fica o nome.

class ImportacaoCsv {
  final String id;
  final String arquivo;
  final String? modelo;
  final int importadas;
  final int repetidas;
  final DateTime em;
  final DateTime? desfeitaEm;

  const ImportacaoCsv({
    required this.id,
    required this.arquivo,
    required this.importadas,
    required this.em,
    this.modelo,
    this.repetidas = 0,
    this.desfeitaEm,
  });

  factory ImportacaoCsv.fromJson(Map<String, dynamic> j) => ImportacaoCsv(
        id: j['id'] as String,
        arquivo: j['file_name'] as String? ?? 'Planilha',
        modelo: j['model_name'] as String?,
        importadas: (j['row_count'] as num?)?.toInt() ?? 0,
        repetidas: (j['skipped_count'] as num?)?.toInt() ?? 0,
        em: DateTime.parse(j['imported_at'] as String).toLocal(),
        desfeitaEm: j['undone_at'] == null
            ? null
            : DateTime.parse(j['undone_at'] as String).toLocal(),
      );

  bool get desfeita => desfeitaEm != null;

  /// As de antes dos lotes não sabem quais lançamentos trouxeram, e são as únicas
  /// sem modelo.
  bool get podeDesfazer => !desfeita && modelo != null;
}

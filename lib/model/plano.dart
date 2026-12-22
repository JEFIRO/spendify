/// O plano do cliente, como o banco o calcula.
///
/// Nunca é construído a partir de palpite da tela: vem sempre de `my_plan()`,
/// que já aplica a regra do critério 14 (gestão ativa inclui o aplicativo
/// completo). Se o app decidisse isso sozinho, duas telas poderiam discordar
/// sobre o que o mesmo cliente pode fazer.
library;

class Plano {
  final String codigo;
  final String nome;

  /// Quantas importações de CSV cabem no mês. `null` é ilimitado — e é
  /// diferente de zero, que seria "nenhuma".
  final int? limiteCsvMes;

  final bool exporta;
  final bool temProfissional;

  const Plano({
    required this.codigo,
    required this.nome,
    required this.limiteCsvMes,
    required this.exporta,
    required this.temProfissional,
  });

  /// O que vale antes de o banco responder, e se a consulta falhar.
  ///
  /// É o gratuito de propósito: na dúvida o app oferece menos, nunca mais.
  /// Um padrão generoso transformaria uma falha de rede em acesso liberado.
  static const Plano gratuito = Plano(
    codigo: 'free',
    nome: 'Gratuito',
    limiteCsvMes: 1,
    exporta: false,
    temProfissional: false,
  );

  factory Plano.fromJson(Map<String, dynamic> j) => Plano(
        codigo: j['codigo'] as String? ?? 'free',
        nome: j['nome'] as String? ?? 'Gratuito',
        limiteCsvMes: (j['limite_csv_mes'] as num?)?.toInt(),
        exporta: j['exporta'] == true,
        temProfissional: j['tem_profissional'] == true,
      );

  bool get ilimitadoCsv => limiteCsvMes == null;

  /// O que dizer ao cliente quando ele esbarra no limite. O PRD pede
  /// linguagem "educativa, acolhedora e não punitiva": a frase explica o que
  /// o plano dele faz, não o que ele deixou de pagar.
  String get porqueNaoExporta =>
      'A exportação faz parte do aplicativo completo. '
      'No plano $nome o relatório fica disponível aqui dentro.';
}

/// Em que pé está o fechamento de um mês.
enum ClosureStatus {
  /// O cliente ainda está lançando.
  open,

  /// Encerrou e mandou revisar. Ninguém edita o mês.
  submitted,

  /// O profissional pediu complementação. Volta a editar.
  changesRequested,

  /// Aprovado. Fechado, e o relatório fica liberado.
  approved;

  static ClosureStatus parse(String? s) => switch (s) {
        'submitted' => ClosureStatus.submitted,
        'changes_requested' => ClosureStatus.changesRequested,
        'approved' => ClosureStatus.approved,
        _ => ClosureStatus.open,
      };

  String get wire => switch (this) {
        ClosureStatus.submitted => 'submitted',
        ClosureStatus.changesRequested => 'changes_requested',
        ClosureStatus.approved => 'approved',
        ClosureStatus.open => 'open',
      };

  /// O mês aceita lançamento e edição.
  bool get editavel =>
      this == ClosureStatus.open || this == ClosureStatus.changesRequested;

  String get rotulo => switch (this) {
        ClosureStatus.open => 'Aberto',
        ClosureStatus.submitted => 'Em revisão',
        ClosureStatus.changesRequested => 'Falta complementar',
        ClosureStatus.approved => 'Aprovado',
      };
}

/// Se há quem revise os meses deste cliente.
enum Revisor {
  /// Nenhum profissional vinculado: encerrar o mês só fecha os números.
  nenhum,

  /// Há vínculo, mas o cliente não autorizou o acompanhamento. O banco não
  /// deixa o profissional ver nada, então ninguém revisaria.
  semAutorizacao,

  autorizado,
}

class MonthClosure {
  final String? id;
  final String userId;

  /// Sempre o dia 1º.
  final DateTime month;
  final ClosureStatus status;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final DateTime? approvedAt;

  /// O que o profissional pediu, quando pediu complementação.
  final String? reviewNote;

  /// Bloco 6 do relatório: o que o profissional identificou neste mês.
  ///
  /// Texto livre, e não número calculado: é o julgamento de uma pessoa sobre
  /// um mês, e isso não se deriva de soma nenhuma.
  final String? pontosIdentificados;

  /// Bloco 8: o que fazer no próximo período.
  final String? planoDeAcoes;

  const MonthClosure({
    this.id,
    required this.userId,
    required this.month,
    this.status = ClosureStatus.open,
    this.submittedAt,
    this.reviewedAt,
    this.approvedAt,
    this.reviewNote,
    this.pontosIdentificados,
    this.planoDeAcoes,
  });

  /// Um mês sem linha no banco está aberto: nunca foi encerrado.
  factory MonthClosure.aberto(String userId, DateTime month) => MonthClosure(
        userId: userId,
        month: DateTime(month.year, month.month, 1),
      );

  factory MonthClosure.fromJson(Map<String, dynamic> j) => MonthClosure(
        id: j['id'] as String?,
        userId: j['user_id'] as String,
        month: DateTime.parse(j['month'] as String),
        status: ClosureStatus.parse(j['status'] as String?),
        submittedAt: j['submitted_at'] == null
            ? null
            : DateTime.parse(j['submitted_at'] as String),
        reviewedAt: j['reviewed_at'] == null
            ? null
            : DateTime.parse(j['reviewed_at'] as String),
        approvedAt: j['approved_at'] == null
            ? null
            : DateTime.parse(j['approved_at'] as String),
        reviewNote: j['review_note'] as String?,
        pontosIdentificados: j['pontos_identificados'] as String?,
        planoDeAcoes: j['plano_de_acoes'] as String?,
      );

  bool get editavel => status.editavel;
}

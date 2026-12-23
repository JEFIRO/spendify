/// Os quatro estados de uma recomendação (critério 12).
///
/// `declined` não é falha: recusar é resposta. Um app que só registrasse
/// "aceita" e "feita" perderia a informação mais útil para a próxima conversa,
/// que é o que o cliente olhou e decidiu não fazer.
enum AdviceStatus { pending, accepted, declined, done }

extension AdviceStatusX on AdviceStatus {
  static AdviceStatus parse(String? v) => switch (v) {
        'accepted' => AdviceStatus.accepted,
        'declined' => AdviceStatus.declined,
        'done' => AdviceStatus.done,
        _ => AdviceStatus.pending,
      };

  String get wire => switch (this) {
        AdviceStatus.pending => 'pending',
        AdviceStatus.accepted => 'accepted',
        AdviceStatus.declined => 'declined',
        AdviceStatus.done => 'done',
      };

  /// Como o cliente lê o estado.
  String get rotulo => switch (this) {
        AdviceStatus.pending => 'Esperando você',
        AdviceStatus.accepted => 'Você topou',
        AdviceStatus.declined => 'Você dispensou',
        AdviceStatus.done => 'Feito',
      };

  /// Como o profissional lê o mesmo estado — é outra pessoa olhando.
  String get rotuloProfissional => switch (this) {
        AdviceStatus.pending => 'Esperando resposta',
        AdviceStatus.accepted => 'Aceita',
        AdviceStatus.declined => 'Dispensada',
        AdviceStatus.done => 'Feita',
      };

  bool get esperaDecisao => this == AdviceStatus.pending;
}

class Recommendation {
  final String? id;
  final String professionalId;
  final String clientId;
  final String title;
  final String? body;
  final AdviceStatus status;
  final String? clientNote;
  final DateTime? decidedAt;
  final DateTime createdAt;

  const Recommendation({
    this.id,
    required this.professionalId,
    required this.clientId,
    required this.title,
    this.body,
    required this.status,
    this.clientNote,
    this.decidedAt,
    required this.createdAt,
  });

  factory Recommendation.fromJson(Map<String, dynamic> j) => Recommendation(
        id: j['id'] as String?,
        professionalId: j['professional_id'] as String,
        clientId: j['client_id'] as String,
        title: j['title'] as String,
        body: j['body'] as String?,
        status: AdviceStatusX.parse(j['status'] as String?),
        clientNote: j['client_note'] as String?,
        decidedAt: j['decided_at'] == null
            ? null
            : DateTime.parse(j['decided_at'] as String),
        createdAt: DateTime.parse(j['created_at'] as String),
      );

  Recommendation copyWith({AdviceStatus? status, String? clientNote}) =>
      Recommendation(
        id: id,
        professionalId: professionalId,
        clientId: clientId,
        title: title,
        body: body,
        status: status ?? this.status,
        clientNote: clientNote ?? this.clientNote,
        decidedAt: decidedAt,
        createdAt: createdAt,
      );
}

class Meeting {
  final String? id;
  final String professionalId;
  final String clientId;
  final DateTime scheduledAt;
  final String? notes;
  final String? clientNotes;
  final String? externalLink;
  final String status;

  const Meeting({
    this.id,
    required this.professionalId,
    required this.clientId,
    required this.scheduledAt,
    this.notes,
    this.clientNotes,
    this.externalLink,
    required this.status,
  });

  factory Meeting.fromJson(Map<String, dynamic> j) => Meeting(
        id: j['id'] as String?,
        professionalId: j['professional_id'] as String,
        clientId: j['client_id'] as String,
        scheduledAt: DateTime.parse(j['scheduled_at'] as String).toLocal(),
        notes: j['notes'] as String?,
        clientNotes: j['client_notes'] as String?,
        externalLink: j['external_link'] as String?,
        status: (j['status'] as String?) ?? 'scheduled',
      );

  Meeting copyWith({String? status, String? clientNotes}) => Meeting(
        id: id,
        professionalId: professionalId,
        clientId: clientId,
        scheduledAt: scheduledAt,
        notes: notes,
        clientNotes: clientNotes ?? this.clientNotes,
        externalLink: externalLink,
        status: status ?? this.status,
      );

  bool get jaPassou => scheduledAt.isBefore(DateTime.now());
}

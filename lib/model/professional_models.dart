import 'package:spendify/model/month_closure_model.dart';

/// Resumo de um cliente no painel do profissional.
///
/// Vem da view `client_overview`, uma consulta só. Não carrega as anotações
/// privadas: aquilo é do profissional, não do cliente.
class ClientOverview {
  final String clientId;
  final String name;
  final String email;
  final double balance;
  final ClosureStatus closureStatus;
  final DateTime? submittedAt;
  final String? reviewNote;
  final double monthIncome;
  final double monthExpense;
  final double monthMargin;
  final double totalDebt;
  final double openInvoices;
  final int pendingCount;
  final DateTime? nextMeetingAt;
  final int pendingRecommendations;

  /// De que mês são o estado e os números daqui: o mais antigo que espera
  /// revisão ou, sem nenhum, o corrente. Quem escolhe é a view.
  final DateTime? closureMonth;

  const ClientOverview({
    required this.clientId,
    required this.name,
    required this.email,
    required this.balance,
    required this.closureStatus,
    this.submittedAt,
    this.reviewNote,
    required this.monthIncome,
    required this.monthExpense,
    required this.monthMargin,
    required this.totalDebt,
    required this.openInvoices,
    required this.pendingCount,
    this.nextMeetingAt,
    required this.pendingRecommendations,
    this.closureMonth,
  });

  factory ClientOverview.fromJson(Map<String, dynamic> j) => ClientOverview(
        clientId: j['client_id'] as String,
        name: (j['client_name'] as String?) ?? 'Sem nome',
        email: (j['client_email'] as String?) ?? '',
        balance: _num(j['balance']),
        closureStatus: ClosureStatus.parse(j['closure_status'] as String?),
        submittedAt: j['submitted_at'] == null
            ? null
            : DateTime.parse(j['submitted_at'] as String),
        reviewNote: j['review_note'] as String?,
        monthIncome: _num(j['month_income']),
        monthExpense: _num(j['month_expense']),
        monthMargin: _num(j['month_margin']),
        totalDebt: _num(j['total_debt']),
        openInvoices: _num(j['open_invoices']),
        pendingCount: (j['pending_count'] as num?)?.toInt() ?? 0,
        nextMeetingAt: j['next_meeting_at'] == null
            ? null
            : DateTime.parse(j['next_meeting_at'] as String).toLocal(),
        pendingRecommendations:
            (j['pending_recommendations'] as num?)?.toInt() ?? 0,
        closureMonth: j['closure_month'] == null
            ? null
            : DateTime.parse(j['closure_month'] as String),
      );

  static double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;

  /// O mês em revisão. Aprovar "o mês de hoje" não servia: um mês se encerra
  /// depois que acaba, e novembro enviado em dezembro nunca seria aprovado.
  DateTime get mes {
    final agora = DateTime.now();
    return closureMonth ?? DateTime(agora.year, agora.month);
  }

  bool get mesJaPassou {
    final agora = DateTime.now();
    return mes.isBefore(DateTime(agora.year, agora.month));
  }

  /// Está esperando o profissional olhar.
  bool get esperaRevisao => closureStatus == ClosureStatus.submitted;

  /// Gastou mais do que entrou no mês.
  bool get noVermelho => monthMargin < 0;
}

/// Anotação privada do profissional. O cliente não vê.
class ProfessionalNote {
  final String? id;
  final String professionalId;
  final String clientId;
  final String body;
  final DateTime createdAt;

  const ProfessionalNote({
    this.id,
    required this.professionalId,
    required this.clientId,
    required this.body,
    required this.createdAt,
  });

  factory ProfessionalNote.fromJson(Map<String, dynamic> j) => ProfessionalNote(
        id: j['id'] as String?,
        professionalId: j['professional_id'] as String,
        clientId: j['client_id'] as String,
        body: j['body'] as String,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

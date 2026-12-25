/// Movimentação financeira.
///
/// Os seis campos originais do Spendify continuam obrigatórios, para não
/// quebrar o código existente. Os campos do PRD entram como opcionais:
/// conta/cartão, forma de pagamento, origem, confirmação e parcelamento.
///
/// Convenções que o banco também impõe (0005_transactions_rewrite.sql):
///   * `type` é income, expense ou transfer.
///   * Transferência tem `transferGroupId` e `flow` ('in' ou 'out'); as duas
///     pernas compartilham o mesmo grupo e se anulam no total do mês.
///   * Compra no cartão tem `cardId` e NÃO tem `accountId` — ela não sai da
///     conta, entra na fatura.
class TransactionModel {
  final String? id;
  final String userId;
  final double amount;
  final String description;
  final String type;
  final String category;
  final DateTime date;

  final String? accountId;
  final String? cardId;
  final String? cardInvoiceId;
  final String? installmentPurchaseId;
  final String? recurrenceId;
  final String? debtId;

  /// cash | debit | credit | pix | boleto | transfer | other
  final String? paymentMethod;

  /// manual | sms | csv | audio | split | settlement | recurrence |
  /// installment | invoice_payment
  final String? source;

  /// pending | confirmed
  final String confirmationStatus;

  final int? installmentNumber;
  final int? installmentsTotal;
  final String? transferGroupId;

  /// 'in' ou 'out'; só em transferências.
  final String? flow;

  /// Detalhes que a tela de lançamento coleta (0021_entry_details.sql).
  ///
  /// `date` continua sendo a data que manda no mês. Estas duas ficam ao lado
  /// como registro do combinado e do que de fato aconteceu.
  final String? subcategory;
  final String? notes;
  final List<String> tags;
  final DateTime? dueDate;
  final DateTime? settledDate;

  /// Liga as linhas que nasceram de uma mesma divisão por categorias.
  ///
  /// Uma despesa dividida vira várias linhas — uma por categoria — porque é
  /// assim que o total do mês, o gráfico e o saldo continuam somando sem
  /// aprender nada novo. Isto é o que diz que elas são a mesma compra.
  final String? splitGroup;

  /// Ajustes por linha (0022_settlement.sql). Os quatro "considerar" nascem
  /// ligados: o normal é a movimentação contar em tudo.
  final bool isRefund;
  final bool autoSettle;
  final bool countInStats;
  final bool countInTotal;
  final bool countInBudget;
  final bool countInSavings;

  /// Quando esta linha nasceu de uma ocorrência que foi apagada para ser
  /// contabilizada noutro mês, aqui está a apagada inteira — é o que o
  /// desfazer repõe.
  final Map<String, dynamic>? settledFrom;

  /// A importação de planilha que trouxe a linha. Só vem preenchido em "A
  /// confirmar": as outras telas não perguntam.
  final String? importId;

  /// Quando a linha nasceu no banco. Só leitura: a tela de detalhes mostra
  /// como "Data lançamento".
  final DateTime? createdAt;

  const TransactionModel({
    this.id,
    required this.userId,
    required this.amount,
    required this.description,
    required this.type,
    required this.category,
    required this.date,
    this.accountId,
    this.cardId,
    this.cardInvoiceId,
    this.installmentPurchaseId,
    this.recurrenceId,
    this.debtId,
    this.paymentMethod,
    this.source,
    this.confirmationStatus = 'confirmed',
    this.installmentNumber,
    this.installmentsTotal,
    this.transferGroupId,
    this.flow,
    this.subcategory,
    this.notes,
    this.tags = const [],
    this.dueDate,
    this.settledDate,
    this.splitGroup,
    this.isRefund = false,
    this.autoSettle = false,
    this.countInStats = true,
    this.countInTotal = true,
    this.countInBudget = true,
    this.countInSavings = true,
    this.settledFrom,
    this.importId,
    this.createdAt,
  });

  bool get isTransfer => type == 'transfer';

  /// Tem de onde sair (ou onde entrar): conta ou cartão. Sem isso não se
  /// confirma nem efetiva, porque o valor entraria no mês sem mexer em saldo.
  bool get temDestino => accountId != null || cardId != null;

  /// Veio de uma conta fixa: tem uma série por trás.
  bool get ehFixa => recurrenceId != null;
  bool get isPending => confirmationStatus == 'pending';
  bool get isInstallment => installmentsTotal != null;

  /// Efeito no saldo, com sinal. Espelha a view transaction_effects.
  double get signedAmount {
    switch (type) {
      case 'income':
        return amount;
      case 'expense':
        return -amount;
      case 'transfer':
        return flow == 'in' ? amount : -amount;
      default:
        return 0;
    }
  }

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    return TransactionModel(
      id: json['id'] as String?,
      userId: json['user_id'] as String,
      amount: (json['amount'] as num).toDouble(),
      description: json['description'] as String? ?? '',
      type: json['type'] as String,
      date: DateTime.parse(json['date'] as String),
      category: json['category'] as String? ?? 'Outros',
      accountId: json['account_id'] as String?,
      cardId: json['card_id'] as String?,
      cardInvoiceId: json['card_invoice_id'] as String?,
      installmentPurchaseId: json['installment_purchase_id'] as String?,
      recurrenceId: json['recurrence_id'] as String?,
      debtId: json['debt_id'] as String?,
      paymentMethod: json['payment_method'] as String?,
      source: json['source'] as String?,
      confirmationStatus: json['confirmation_status'] as String? ?? 'confirmed',
      installmentNumber: (json['installment_number'] as num?)?.toInt(),
      installmentsTotal: (json['installments_total'] as num?)?.toInt(),
      transferGroupId: json['transfer_group_id'] as String?,
      flow: json['flow'] as String?,
      subcategory: json['subcategory'] as String?,
      notes: json['notes'] as String?,
      tags: (json['tags'] as List?)?.cast<String>() ?? const [],
      dueDate: _data(json['due_date']),
      settledDate: _data(json['settled_date']),
      splitGroup: json['split_group'] as String?,
      isRefund: json['is_refund'] as bool? ?? false,
      autoSettle: json['auto_settle'] as bool? ?? false,
      countInStats: json['count_in_stats'] as bool? ?? true,
      countInTotal: json['count_in_total'] as bool? ?? true,
      countInBudget: json['count_in_budget'] as bool? ?? true,
      countInSavings: json['count_in_savings'] as bool? ?? true,
      settledFrom: (json['settled_from'] as Map?)?.cast<String, dynamic>(),
      importId: json['import_id'] as String?,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String).toLocal(),
    );
  }

  /// Só manda o que não é nulo: o banco tem constraints que rejeitam
  /// combinações inválidas (flow em não-transferência, cartão junto com conta).
  Map<String, dynamic> toInsert() {
    final m = <String, dynamic>{
      'user_id': userId,
      'amount': amount,
      'description': description,
      'type': type,
      'category': category,
      'date': date.toIso8601String().split('T').first,
      'confirmation_status': confirmationStatus,
    };
    void put(String k, dynamic v) {
      if (v != null) m[k] = v;
    }

    put('account_id', accountId);
    put('card_id', cardId);
    put('card_invoice_id', cardInvoiceId);
    put('installment_purchase_id', installmentPurchaseId);
    put('recurrence_id', recurrenceId);
    put('debt_id', debtId);
    put('payment_method', paymentMethod);
    put('source', source);
    put('installment_number', installmentNumber);
    put('installments_total', installmentsTotal);
    put('transfer_group_id', transferGroupId);
    put('flow', flow);
    put('subcategory', subcategory);
    put('notes', notes);
    if (tags.isNotEmpty) m['tags'] = tags;
    put('due_date', _texto(dueDate));
    put('settled_date', _texto(settledDate));
    put('split_group', splitGroup);
    put('import_id', importId);
    // Os booleanos só viajam quando fogem do padrão: o banco já tem default.
    if (isRefund) m['is_refund'] = true;
    if (autoSettle) m['auto_settle'] = true;
    if (!countInStats) m['count_in_stats'] = false;
    if (!countInTotal) m['count_in_total'] = false;
    if (!countInBudget) m['count_in_budget'] = false;
    if (!countInSavings) m['count_in_savings'] = false;
    return m;
  }

  /// A linha como o banco a devolveria: é o formato em que uma mudança feita
  /// na tela circula antes de o servidor responder (model/wallet/mudanca.dart).
  /// Coluna ausente vale o mesmo que nula, e por isso as que não aceitam nulo
  /// vão sempre.
  Map<String, dynamic> toLinha() => {
        'id': id,
        ...toInsert(),
        'tags': tags,
        'is_refund': isRefund,
        'auto_settle': autoSettle,
        'count_in_stats': countInStats,
        'count_in_total': countInTotal,
        'count_in_budget': countInBudget,
        'count_in_savings': countInSavings,
        if (settledFrom != null) 'settled_from': settledFrom,
        if (createdAt != null)
          'created_at': createdAt!.toUtc().toIso8601String(),
      };

  /// Colunas `date` do Postgres chegam como 'aaaa-mm-dd'.
  static DateTime? _data(dynamic v) =>
      v == null ? null : DateTime.parse(v as String);

  static String? _texto(DateTime? d) => d?.toIso8601String().split('T').first;

  TransactionModel copyWith({
    String? id,
    double? amount,
    String? description,
    String? type,
    String? category,
    DateTime? date,
    String? accountId,
    String? cardId,
    String? cardInvoiceId,
    String? paymentMethod,
    String? source,
    String? confirmationStatus,
    int? installmentNumber,
    int? installmentsTotal,
    String? transferGroupId,
    String? flow,
  }) =>
      TransactionModel(
        id: id ?? this.id,
        userId: userId,
        amount: amount ?? this.amount,
        description: description ?? this.description,
        type: type ?? this.type,
        category: category ?? this.category,
        date: date ?? this.date,
        accountId: accountId ?? this.accountId,
        cardId: cardId ?? this.cardId,
        cardInvoiceId: cardInvoiceId ?? this.cardInvoiceId,
        installmentPurchaseId: installmentPurchaseId,
        recurrenceId: recurrenceId,
        debtId: debtId,
        paymentMethod: paymentMethod ?? this.paymentMethod,
        source: source ?? this.source,
        confirmationStatus: confirmationStatus ?? this.confirmationStatus,
        installmentNumber: installmentNumber ?? this.installmentNumber,
        installmentsTotal: installmentsTotal ?? this.installmentsTotal,
        transferGroupId: transferGroupId ?? this.transferGroupId,
        flow: flow ?? this.flow,
        subcategory: subcategory,
        notes: notes,
        tags: tags,
        dueDate: dueDate,
        settledDate: settledDate,
        splitGroup: splitGroup,
        isRefund: isRefund,
        autoSettle: autoSettle,
        countInStats: countInStats,
        countInTotal: countInTotal,
        countInBudget: countInBudget,
        countInSavings: countInSavings,
        settledFrom: settledFrom,
        importId: importId,
        createdAt: createdAt,
      );
}

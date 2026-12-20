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
  });

  bool get isTransfer => type == 'transfer';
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
    return m;
  }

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
      );
}

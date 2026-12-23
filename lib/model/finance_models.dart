// Modelos do núcleo financeiro do PRD.
// Espelham as tabelas criadas em supabase/migrations/0004_financial_core.sql.

import 'package:spendify/model/wallet/mudanca.dart';

double _d(dynamic v) => v == null ? 0.0 : (v as num).toDouble();
double? _dn(dynamic v) => v == null ? null : (v as num).toDouble();
int? _in(dynamic v) => v == null ? null : (v as num).toInt();
DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v as String);
String _ymd(DateTime d) => d.toIso8601String().split('T').first;

// ───────────────────────────────────────────────────────────── conta

enum AccountKind { checking, savings, cash, investment, other }

class AccountModel {
  final String? id;
  final String userId;
  final String name;
  final AccountKind kind;
  final double initialBalance;
  final bool archived;

  /// Vem da view account_balances; null quando o objeto foi montado localmente.
  final double? balance;

  /// O que o avatar precisa para mostrar o logo em vez das iniciais. São
  /// aditivos: quem monta um AccountModel à mão continua sem passar nada.
  final String? imageId;
  final String? imagePath;
  /// Hexadecimal, como a coluna guarda — a conversão é de quem desenha.
  final String? categoryColor;

  const AccountModel({
    this.id,
    required this.userId,
    required this.name,
    this.kind = AccountKind.checking,
    this.initialBalance = 0,
    this.archived = false,
    this.balance,
    this.imageId,
    this.imagePath,
    this.categoryColor,
  });

  factory AccountModel.fromJson(Map<String, dynamic> j) => AccountModel(
        id: j['id'] as String?,
        userId: j['user_id'] as String,
        name: j['name'] as String? ?? '',
        kind: AccountKind.values.firstWhere(
          (k) => k.name == (j['kind'] ?? 'checking'),
          orElse: () => AccountKind.other,
        ),
        initialBalance: _d(j['initial_balance']),
        archived: j['archived'] as bool? ?? false,
        balance: _dn(j['balance']),
        imageId: j['image_id'] as String?,
        imagePath: j['image_path'] as String?,
        categoryColor: j['category_color'] as String?,
      );

  /// O saldo que a view deu, somado do que mudou na tela depois da leitura.
  AccountModel comSaldo(Iterable<Mudanca> mudancas) {
    final delta = deltaEmConta(mudancas, conta: id);
    if (id == null || delta == 0) return this;
    return AccountModel(
      id: id,
      userId: userId,
      name: name,
      kind: kind,
      initialBalance: initialBalance,
      archived: archived,
      balance: (balance ?? 0) + delta,
      imageId: imageId,
      imagePath: imagePath,
      categoryColor: categoryColor,
    );
  }

  Map<String, dynamic> toInsert() => {
        'user_id': userId,
        'name': name,
        'kind': kind.name,
        'initial_balance': initialBalance,
        'archived': archived,
      };
}

// ───────────────────────────────────────────────────────────── cartão

class CardModel {
  final String? id;
  final String userId;
  final String name;
  final double? creditLimit;
  final int closingDay;
  final int dueDay;
  final String? paymentAccountId;
  final bool archived;

  /// Cor do cartão, em hexadecimal como a coluna guarda. Null cai na cor
  /// primária do tema — a conversão é de quem desenha.
  final String? colorHex;

  /// Logo do catálogo de bancos ou foto da galeria, como nas contas.
  final String? imageId;
  final String? imagePath;

  /// Só os quatro últimos dígitos. O número completo, a validade e o CVV não
  /// têm campo em lugar nenhum, de propósito.
  final String? last4;
  final String? notes;

  final bool isDefault;
  final bool showInSummary;
  final bool ignoreInTotals;
  final int sortOrder;

  const CardModel({
    this.id,
    required this.userId,
    required this.name,
    this.creditLimit,
    required this.closingDay,
    required this.dueDay,
    this.paymentAccountId,
    this.archived = false,
    this.colorHex,
    this.imageId,
    this.imagePath,
    this.last4,
    this.notes,
    this.isDefault = false,
    this.showInSummary = true,
    this.ignoreInTotals = false,
    this.sortOrder = 0,
  });

  factory CardModel.fromJson(Map<String, dynamic> j) => CardModel(
        id: j['id'] as String?,
        userId: j['user_id'] as String,
        name: j['name'] as String? ?? '',
        creditLimit: _dn(j['credit_limit']),
        closingDay: (j['closing_day'] as num).toInt(),
        dueDay: (j['due_day'] as num).toInt(),
        paymentAccountId: j['payment_account_id'] as String?,
        archived: j['archived'] as bool? ?? false,
        colorHex: j['color'] as String?,
        imageId: j['image_id'] as String?,
        imagePath: j['image_path'] as String?,
        last4: j['last4'] as String?,
        notes: j['notes'] as String?,
        isDefault: j['is_default'] as bool? ?? false,
        showInSummary: j['show_in_summary'] as bool? ?? true,
        ignoreInTotals: j['ignore_in_totals'] as bool? ?? false,
        sortOrder: _in(j['sort_order']) ?? 0,
      );

  Map<String, dynamic> toInsert() => {
        'user_id': userId,
        'name': name,
        'credit_limit': creditLimit,
        'closing_day': closingDay,
        'due_day': dueDay,
        'payment_account_id': paymentAccountId,
        'archived': archived,
        'color': colorHex,
        'image_id': imageId,
        'image_path': imagePath,
        'last4': _vazioViraNulo(last4),
        'notes': _vazioViraNulo(notes),
        'is_default': isDefault,
        'show_in_summary': showInSummary,
        'ignore_in_totals': ignoreInTotals,
        'sort_order': sortOrder,
      };

  CardModel copyWith({bool? archived, bool? isDefault, int? sortOrder}) =>
      CardModel(
        id: id,
        userId: userId,
        name: name,
        creditLimit: creditLimit,
        closingDay: closingDay,
        dueDay: dueDay,
        paymentAccountId: paymentAccountId,
        archived: archived ?? this.archived,
        colorHex: colorHex,
        imageId: imageId,
        imagePath: imagePath,
        last4: last4,
        notes: notes,
        isDefault: isDefault ?? this.isDefault,
        showInSummary: showInSummary,
        ignoreInTotals: ignoreInTotals,
        sortOrder: sortOrder ?? this.sortOrder,
      );

  static String? _vazioViraNulo(String? v) =>
      (v == null || v.trim().isEmpty) ? null : v.trim();
}

// ───────────────────────────────────────────────────────────── fatura

/// A mesma lista, com o dinheiro em espécie no fim.
///
/// Lançamento, meta e importação já abrem com a primeira conta escolhida. Como
/// todo cliente tem uma "Minha Carteira", sem isto ela tomaria o lugar do
/// banco, e um extrato importado cairia nela sem a pessoa perceber.
List<AccountModel> carteiraPorUltimo(List<AccountModel> contas) => [
      ...contas.where((c) => c.kind != AccountKind.cash),
      ...contas.where((c) => c.kind == AccountKind.cash),
    ];

enum InvoiceStatus { open, closed, paid }

class CardInvoiceModel {
  final String? id;
  final String userId;
  final String cardId;
  final DateTime referenceMonth;
  final DateTime closingDate;
  final DateTime dueDate;
  final InvoiceStatus status;

  /// Compras menos estornos desta fatura. Não inclui o saldo que veio da
  /// anterior: quem encadeia uma fatura na outra é `computeInvoice`.
  final double total;

  /// Quanto já foi pago dela (0035_cartoes_e_faturas.sql).
  final double paid;

  /// O mínimo que o banco imprimiu na fatura, quando o cliente informou.
  final double? minimumPayment;

  const CardInvoiceModel({
    this.id,
    required this.userId,
    required this.cardId,
    required this.referenceMonth,
    required this.closingDate,
    required this.dueDate,
    this.status = InvoiceStatus.open,
    this.total = 0,
    this.paid = 0,
    this.minimumPayment,
  });

  factory CardInvoiceModel.fromJson(Map<String, dynamic> j) => CardInvoiceModel(
        id: (j['id'] ?? j['invoice_id']) as String?,
        userId: j['user_id'] as String,
        cardId: j['card_id'] as String,
        referenceMonth: DateTime.parse(j['reference_month'] as String),
        closingDate: DateTime.parse(j['closing_date'] as String),
        dueDate: DateTime.parse(j['due_date'] as String),
        status: InvoiceStatus.values.firstWhere(
          (s) => s.name == (j['status'] ?? 'open'),
          orElse: () => InvoiceStatus.open,
        ),
        total: _d(j['total']),
        paid: _d(j['paid']),
        minimumPayment: _dn(j['minimum_payment']),
      );

  CardInvoiceModel comMinimo(double? valor) => CardInvoiceModel(
        id: id,
        userId: userId,
        cardId: cardId,
        referenceMonth: referenceMonth,
        closingDate: closingDate,
        dueDate: dueDate,
        status: status,
        total: total,
        paid: paid,
        minimumPayment: valor,
      );

  Map<String, dynamic> toInsert() => {
        'user_id': userId,
        'card_id': cardId,
        'reference_month': _ymd(referenceMonth),
        'closing_date': _ymd(closingDate),
        'due_date': _ymd(dueDate),
        'status': status.name,
      };
}

// ───────────────────────────────────────────────────────────── dívida

class DebtModel {
  final String? id;
  final String userId;
  final String name;
  final String creditor;
  final double originalAmount;
  final double remainingAmount;
  final double? installmentAmount;
  final int? installmentsTotal;
  final int installmentsPaid;
  final double? interestRate;
  final int? dueDay;
  final DateTime? startedOn;
  final String status;

  const DebtModel({
    this.id,
    required this.userId,
    required this.name,
    this.creditor = '',
    this.originalAmount = 0,
    this.remainingAmount = 0,
    this.installmentAmount,
    this.installmentsTotal,
    this.installmentsPaid = 0,
    this.interestRate,
    this.dueDay,
    this.startedOn,
    this.status = 'active',
  });

  factory DebtModel.fromJson(Map<String, dynamic> j) => DebtModel(
        id: j['id'] as String?,
        userId: j['user_id'] as String,
        name: j['name'] as String? ?? '',
        creditor: j['creditor'] as String? ?? '',
        originalAmount: _d(j['original_amount']),
        remainingAmount: _d(j['remaining_amount']),
        installmentAmount: _dn(j['installment_amount']),
        installmentsTotal: _in(j['installments_total']),
        installmentsPaid: _in(j['installments_paid']) ?? 0,
        interestRate: _dn(j['interest_rate']),
        dueDay: _in(j['due_day']),
        startedOn: _dt(j['started_on']),
        status: j['status'] as String? ?? 'active',
      );

  /// Como a dívida fica depois de pagar [valor].
  ///
  /// Nunca deixa o saldo devedor passar de zero: pagar mais do que falta quita,
  /// não vira crédito a favor.
  DebtModel comParcelaPaga(double valor) {
    final resta = (remainingAmount - valor).clamp(0.0, double.infinity);
    return DebtModel.fromJson({
      ...toInsert(),
      'id': id,
      'remaining_amount': resta,
      'installments_paid': installmentsPaid + 1,
      if (resta == 0) 'status': 'settled',
    });
  }

  Map<String, dynamic> toInsert() => {
        'user_id': userId,
        'name': name,
        'creditor': creditor,
        'original_amount': originalAmount,
        'remaining_amount': remainingAmount,
        'installment_amount': installmentAmount,
        'installments_total': installmentsTotal,
        'installments_paid': installmentsPaid,
        'interest_rate': interestRate,
        'due_day': dueDay,
        'started_on': startedOn == null ? null : _ymd(startedOn!),
        'status': status,
      };
}

// ───────────────────────────────────────────────────────────── recorrência

class RecurrenceModel {
  final String? id;
  final String userId;
  final String description;
  final double amount;
  final String type; // income | expense
  final String category;
  final String? accountId;
  final String? cardId;
  final int dayOfMonth;
  final DateTime startDate;
  final DateTime? endDate;
  final bool active;

  const RecurrenceModel({
    this.id,
    required this.userId,
    required this.description,
    required this.amount,
    required this.type,
    this.category = 'Outros',
    this.accountId,
    this.cardId,
    required this.dayOfMonth,
    required this.startDate,
    this.endDate,
    this.active = true,
  });

  factory RecurrenceModel.fromJson(Map<String, dynamic> j) => RecurrenceModel(
        id: j['id'] as String?,
        userId: j['user_id'] as String,
        description: j['description'] as String? ?? '',
        amount: _d(j['amount']),
        type: j['type'] as String,
        category: j['category'] as String? ?? 'Outros',
        accountId: j['account_id'] as String?,
        cardId: j['card_id'] as String?,
        dayOfMonth: (j['day_of_month'] as num).toInt(),
        startDate: DateTime.parse(j['start_date'] as String),
        endDate: _dt(j['end_date']),
        active: j['active'] as bool? ?? true,
      );

  Map<String, dynamic> toInsert() => {
        'user_id': userId,
        'description': description,
        'amount': amount,
        'type': type,
        'category': category,
        'account_id': accountId,
        'card_id': cardId,
        'day_of_month': dayOfMonth,
        'start_date': _ymd(startDate),
        'end_date': endDate == null ? null : _ymd(endDate!),
        'active': active,
      };
}

// ───────────────────────────────────────────────────── compra parcelada

class InstallmentPurchaseModel {
  final String? id;
  final String userId;
  final String description;
  final double totalAmount;
  final int installments;
  final DateTime firstDueDate;
  final String category;
  final String? cardId;
  final String? accountId;
  final DateTime purchasedOn;

  const InstallmentPurchaseModel({
    this.id,
    required this.userId,
    required this.description,
    required this.totalAmount,
    required this.installments,
    required this.firstDueDate,
    this.category = 'Outros',
    this.cardId,
    this.accountId,
    required this.purchasedOn,
  });

  /// Valor de cada parcela. O resto dos centavos vai na primeira, para que a
  /// soma das parcelas feche exatamente com o total da compra.
  double installmentAmount(int number) {
    final cents = (totalAmount * 100).round();
    final base = cents ~/ installments;
    final rest = cents - base * installments;
    final v = number == 1 ? base + rest : base;
    return v / 100.0;
  }

  factory InstallmentPurchaseModel.fromJson(Map<String, dynamic> j) =>
      InstallmentPurchaseModel(
        id: j['id'] as String?,
        userId: j['user_id'] as String,
        description: j['description'] as String? ?? '',
        totalAmount: _d(j['total_amount']),
        installments: (j['installments'] as num).toInt(),
        firstDueDate: DateTime.parse(j['first_due_date'] as String),
        category: j['category'] as String? ?? 'Outros',
        cardId: j['card_id'] as String?,
        accountId: j['account_id'] as String?,
        purchasedOn: DateTime.parse(j['purchased_on'] as String),
      );

  Map<String, dynamic> toInsert() => {
        'user_id': userId,
        'description': description,
        'total_amount': totalAmount,
        'installments': installments,
        'first_due_date': _ymd(firstDueDate),
        'category': category,
        'card_id': cardId,
        'account_id': accountId,
        'purchased_on': _ymd(purchasedOn),
      };
}

// ───────────────────────────────────────────────────────────── resumo

class MonthlySummary {
  final DateTime month;
  final double income;
  final double expense;
  final double margin;

  const MonthlySummary({
    required this.month,
    required this.income,
    required this.expense,
    required this.margin,
  });

  factory MonthlySummary.fromJson(Map<String, dynamic> j) => MonthlySummary(
        month: DateTime.parse(j['month'] as String),
        income: _d(j['income']),
        expense: _d(j['expense']),
        margin: _d(j['margin']),
      );
}

import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';

/// Acesso às entidades financeiras do PRD.
///
/// Toda chamada ao Supabase relacionada a contas, cartões, faturas, dívidas,
/// recorrências e parcelamentos passa por aqui. Os controllers não falam mais
/// direto com o banco: era assim que as regras acabavam espalhadas pela UI.
class FinanceRepository {
  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  // ─────────────────────────────────────────────────────────── contas

  Future<List<AccountModel>> accounts({bool includeArchived = false}) async {
    var q = supabaseC.from('accounts').select().eq('user_id', _uid);
    if (!includeArchived) q = q.eq('archived', false);
    final rows = await q.order('created_at');
    return carteiraPorUltimo(
        rows.map<AccountModel>((r) => AccountModel.fromJson(r)).toList());
  }

  /// Contas com o saldo já calculado pela view account_balances.
  Future<List<AccountModel>> accountsWithBalance() async {
    final rows = await supabaseC
        .from('account_balances')
        .select()
        .eq('user_id', _uid)
        .order('name');
    return carteiraPorUltimo(rows
        .map<AccountModel>((r) => AccountModel.fromJson({
              ...r,
              'id': r['account_id'],
              'archived': false,
            }))
        .toList());
  }

  Future<AccountModel> createAccount(AccountModel a) async {
    final row =
        await supabaseC.from('accounts').insert(a.toInsert()).select().single();
    return AccountModel.fromJson(row);
  }

  Future<void> archiveAccount(String id) =>
      supabaseC.from('accounts').update({'archived': true}).eq('id', id);

  // ─────────────────────────────────────────────────────────── cartões

  Future<List<CardModel>> cards({bool includeArchived = false}) async {
    var q = supabaseC.from('cards').select().eq('user_id', _uid);
    if (!includeArchived) q = q.eq('archived', false);
    final rows = await q.order('created_at');
    return rows.map<CardModel>((r) => CardModel.fromJson(r)).toList();
  }

  Future<CardModel> createCard(CardModel c) async {
    final row =
        await supabaseC.from('cards').insert(c.toInsert()).select().single();
    return CardModel.fromJson(row);
  }

  // ─────────────────────────────────────────────────────────── faturas

  /// Faturas com o acumulado, vindas da view card_invoice_totals.
  Future<List<CardInvoiceModel>> invoices({String? cardId}) async {
    var q = supabaseC.from('card_invoice_totals').select().eq('user_id', _uid);
    if (cardId != null) q = q.eq('card_id', cardId);
    final rows = await q.order('due_date', ascending: false);
    return rows
        .map<CardInvoiceModel>((r) => CardInvoiceModel.fromJson(r))
        .toList();
  }

  Future<List<CardInvoiceModel>> upcomingInvoices() async {
    final hoje = DateTime.now().toIso8601String().split('T').first;
    final rows = await supabaseC
        .from('card_invoice_totals')
        .select()
        .eq('user_id', _uid)
        .neq('status', 'paid')
        .gte('due_date', hoje)
        .order('due_date');
    return rows
        .map<CardInvoiceModel>((r) => CardInvoiceModel.fromJson(r))
        .toList();
  }

  /// Devolve a fatura aberta do cartão para a data da compra, criando-a se
  /// ainda não existir. É o que garante que toda compra no crédito cai em
  /// alguma fatura — e sempre na fatura certa, pela regra de fechamento.
  Future<CardInvoiceModel> invoiceForPurchase(
      CardModel card, DateTime purchaseDate) async {
    final ref = referenceMonthFor(card, purchaseDate);
    final existing = await supabaseC
        .from('card_invoices')
        .select()
        .eq('card_id', card.id!)
        .eq('reference_month', ref.toIso8601String().split('T').first)
        .maybeSingle();

    if (existing != null) return CardInvoiceModel.fromJson(existing);

    final invoice = CardInvoiceModel(
      userId: _uid,
      cardId: card.id!,
      referenceMonth: ref,
      closingDate: _dayIn(ref, card.closingDay),
      dueDate: _dueDateFor(card, ref),
    );
    final row = await supabaseC
        .from('card_invoices')
        .insert(invoice.toInsert())
        .select()
        .single();
    return CardInvoiceModel.fromJson(row);
  }

  /// Compra feita depois do fechamento entra na fatura do mês seguinte.
  static DateTime referenceMonthFor(CardModel card, DateTime purchase) {
    final primeiroDoMes = DateTime(purchase.year, purchase.month, 1);
    final fechamento = _dayIn(primeiroDoMes, card.closingDay);
    if (purchase.isAfter(fechamento)) {
      return DateTime(purchase.year, purchase.month + 1, 1);
    }
    return primeiroDoMes;
  }

  static DateTime _dueDateFor(CardModel card, DateTime referenceMonth) {
    // Vencimento depois do fechamento: se o dia de vencimento é menor ou igual
    // ao de fechamento, ele cai no mês seguinte.
    final base = card.dueDay > card.closingDay
        ? referenceMonth
        : DateTime(referenceMonth.year, referenceMonth.month + 1, 1);
    return _dayIn(base, card.dueDay);
  }

  /// Ajusta o dia ao tamanho do mês: dia 31 em fevereiro vira o último dia.
  static DateTime _dayIn(DateTime month, int day) {
    final ultimo = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, day > ultimo ? ultimo : day);
  }

  // ─────────────────────────────────────────────────────────── dívidas

  Future<List<DebtModel>> debts({bool onlyActive = true}) async {
    var q = supabaseC.from('debts').select().eq('user_id', _uid);
    if (onlyActive) q = q.eq('status', 'active');
    final rows = await q.order('created_at');
    return rows.map<DebtModel>((r) => DebtModel.fromJson(r)).toList();
  }

  Future<DebtModel> createDebt(DebtModel d) async {
    final row =
        await supabaseC.from('debts').insert(d.toInsert()).select().single();
    return DebtModel.fromJson(row);
  }

  // ───────────────────────────────────────────────────────── recorrências

  Future<List<RecurrenceModel>> recurrences({bool onlyActive = true}) async {
    var q = supabaseC.from('recurrences').select().eq('user_id', _uid);
    if (onlyActive) q = q.eq('active', true);
    final rows = await q.order('day_of_month');
    return rows
        .map<RecurrenceModel>((r) => RecurrenceModel.fromJson(r))
        .toList();
  }

  Future<RecurrenceModel> createRecurrence(RecurrenceModel r) async {
    final row = await supabaseC
        .from('recurrences')
        .insert(r.toInsert())
        .select()
        .single();
    return RecurrenceModel.fromJson(row);
  }

  Future<void> setRecurrenceActive(String id, bool ativa) =>
      supabaseC.from('recurrences').update({'active': ativa}).eq('id', id);

  /// Atualiza o molde que gera os meses que ainda não existem.
  ///
  /// Corrigir as ocorrências já criadas não basta: sem isto, o mês seguinte
  /// nasceria com os dados antigos.
  Future<void> updateRecurrence(String id, Map<String, dynamic> campos) async {
    if (campos.isEmpty) return;
    await supabaseC
        .from('recurrences')
        .update(campos)
        .eq('id', id)
        .eq('user_id', _uid);
  }

  // ───────────────────────────────────────────────────────────── saldo

  /// Saldo consolidado, derivado do ledger pela view user_balances.
  /// Substitui o campo users.balance, que podia ficar defasado.
  Future<double> totalBalance() async {
    final row = await supabaseC
        .from('user_balances')
        .select('balance')
        .eq('user_id', _uid)
        .maybeSingle();
    return ((row?['balance'] as num?) ?? 0).toDouble();
  }

  Future<List<MonthlySummary>> monthlySummaries({int months = 12}) async {
    final rows = await supabaseC
        .from('monthly_summary')
        .select()
        .eq('user_id', _uid)
        .order('month', ascending: false)
        .limit(months);
    return rows.map<MonthlySummary>((r) => MonthlySummary.fromJson(r)).toList();
  }
}

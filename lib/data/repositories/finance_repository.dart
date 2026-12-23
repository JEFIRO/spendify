import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/card_invoice.dart';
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

  /// Com o id já posto por quem chama, repetir não cadastra duas vezes.
  Future<void> createAccount(AccountModel a) => audited(
      'criar_conta_bancaria',
      () => supabaseC.from('accounts').upsert(
          {if (a.id != null) 'id': a.id, ...a.toInsert()},
          ignoreDuplicates: true));

  Future<void> archiveAccount(String id) =>
      audited('arquivar_conta', () => supabaseC.from('accounts').update({'archived': true}).eq('id', id));

  // ─────────────────────────────────────────────────────────── cartões

  Future<List<CardModel>> cards({bool includeArchived = false}) async {
    var q = supabaseC.from('cards').select().eq('user_id', _uid);
    if (!includeArchived) q = q.eq('archived', false);
    // `ascending` explícito: o padrão do cliente é decrescente, e a ordem que o
    // usuário arrastou apareceria de trás para a frente.
    final rows = await q
        .order('sort_order', ascending: true)
        .order('name', ascending: true);
    return rows.map<CardModel>((r) => CardModel.fromJson(r)).toList();
  }

  Future<CardModel?> card(String id) async {
    final row =
        await supabaseC.from('cards').select().eq('id', id).maybeSingle();
    return row == null ? null : CardModel.fromJson(row);
  }

  /// Com o id já posto por quem chama, repetir não cadastra duas vezes.
  Future<CardModel> createCard(CardModel c) => audited('criar_cartao', () async {
    final row = await supabaseC
        .from('cards')
        .upsert({if (c.id != null) 'id': c.id, ...c.toInsert()})
        .select()
        .single();
    return CardModel.fromJson(row);
  });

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

  /// A fatura de uma compra, criada se ainda não existir. É o que garante que
  /// toda compra no crédito cai em alguma fatura — e sempre na certa, pela
  /// regra de `cicloDaCompra`.
  Future<CardInvoiceModel> invoiceForPurchase(
          CardModel card, DateTime purchaseDate) async =>
      (await invoicesForPurchases(card, [purchaseDate])).values.single;

  /// O mesmo, para várias datas de uma vez (importação de SMS e planilha): lê
  /// as faturas do cartão uma vez só. A chave é o dia da compra.
  Future<Map<DateTime, CardInvoiceModel>> invoicesForPurchases(
      CardModel card, Iterable<DateTime> dates) async {
    final faturas = await _storedInvoices(card.id!);
    final saida = <DateTime, CardInvoiceModel>{};
    for (final dia in dates.map(soODia).toSet().toList()..sort()) {
      final ciclo = cicloDaCompra(card, dia, faturas: faturas);
      saida[dia] = await _ensure(card, ciclo, faturas);
    }
    return saida;
  }

  /// Uma fatura por parcela, em meses seguidos a partir da compra.
  Future<List<CardInvoiceModel>> invoicesForInstallments(
      CardModel card, DateTime purchase, int installments) async {
    final faturas = await _storedInvoices(card.id!);
    return [
      for (final c in ciclosDasParcelas(card, purchase, installments,
          faturas: faturas))
        await _ensure(card, c, faturas),
    ];
  }

  Future<CardInvoiceModel> ensureInvoice(
          CardModel card, CicloDaFatura ciclo) async =>
      _ensure(card, ciclo, await _storedInvoices(card.id!));

  Future<List<CardInvoiceModel>> _storedInvoices(String cardId) async {
    final rows =
        await supabaseC.from('card_invoices').select().eq('card_id', cardId);
    return rows
        .map<CardInvoiceModel>((r) => CardInvoiceModel.fromJson(r))
        .toList();
  }

  /// Acha a fatura do ciclo em [conhecidas] ou a cria, e a acrescenta à lista
  /// para a próxima compra do mesmo lote já a encontrar.
  Future<CardInvoiceModel> _ensure(CardModel card, CicloDaFatura ciclo,
      List<CardInvoiceModel> conhecidas) async {
    for (final f in conhecidas) {
      if (f.id == ciclo.faturaId ||
          (f.referenceMonth.year == ciclo.referencia.year &&
              f.referenceMonth.month == ciclo.referencia.month)) {
        return f;
      }
    }
    // `ignoreDuplicates` porque duas telas podem criar a mesma fatura ao mesmo
    // tempo; quem chega depois lê a que ficou.
    await supabaseC.from('card_invoices').upsert(
          CardInvoiceModel(
            userId: _uid,
            cardId: card.id!,
            referenceMonth: ciclo.referencia,
            closingDate: ciclo.fechamento,
            dueDate: ciclo.vencimento,
          ).toInsert(),
          onConflict: 'card_id,reference_month',
          ignoreDuplicates: true,
        );
    final row = await supabaseC
        .from('card_invoices')
        .select()
        .eq('card_id', card.id!)
        .eq('reference_month', ciclo.referencia.toIso8601String().split('T').first)
        .single();
    final criada = CardInvoiceModel.fromJson(row);
    conhecidas.add(criada);
    return criada;
  }

  // ─────────────────────────────────────────────────────────── dívidas

  Future<List<DebtModel>> debts({bool onlyActive = true}) async {
    var q = supabaseC.from('debts').select().eq('user_id', _uid);
    if (onlyActive) q = q.eq('status', 'active');
    final rows = await q.order('created_at');
    return rows.map<DebtModel>((r) => DebtModel.fromJson(r)).toList();
  }

  /// Com o id já posto por quem chama, repetir não cadastra duas vezes.
  Future<void> createDebt(DebtModel d) => audited(
      'criar_divida',
      () => supabaseC.from('debts').upsert(
          {if (d.id != null) 'id': d.id, ...d.toInsert()},
          ignoreDuplicates: true));

  // ───────────────────────────────────────────────────────── recorrências

  Future<List<RecurrenceModel>> recurrences({bool onlyActive = true}) async {
    var q = supabaseC.from('recurrences').select().eq('user_id', _uid);
    if (onlyActive) q = q.eq('active', true);
    final rows = await q.order('day_of_month');
    return rows
        .map<RecurrenceModel>((r) => RecurrenceModel.fromJson(r))
        .toList();
  }

  /// Com o id já posto por quem chama, repetir não cadastra duas vezes.
  Future<void> createRecurrence(RecurrenceModel r) => audited(
      'criar_conta_fixa',
      () => supabaseC.from('recurrences').upsert(
          {if (r.id != null) 'id': r.id, ...r.toInsert()},
          ignoreDuplicates: true));

  Future<void> setRecurrenceActive(String id, bool ativa) =>
      audited('ligar_conta_fixa', () => supabaseC.from('recurrences').update({'active': ativa}).eq('id', id));

  /// Atualiza o molde que gera os meses que ainda não existem.
  ///
  /// Corrigir as ocorrências já criadas não basta: sem isto, o mês seguinte
  /// nasceria com os dados antigos.
  Future<void> updateRecurrence(String id, Map<String, dynamic> campos) => audited('editar_conta_fixa', () async {
    if (campos.isEmpty) return;
    await supabaseC
        .from('recurrences')
        .update(campos)
        .eq('id', id)
        .eq('user_id', _uid);
  });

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

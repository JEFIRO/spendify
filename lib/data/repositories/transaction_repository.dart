import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:uuid/uuid.dart';

/// Escrita de movimentações e as regras financeiras do PRD.
///
/// As três regras que justificam esta camada existir:
///
///  1. **Transferência é neutra.** Não é receita nem despesa. Sai do saldo de
///     uma conta e entra em outra, mas não aparece no total do mês. A view
///     monthly_summary ignora type='transfer' justamente por isso.
///
///  2. **Pagar fatura não é despesa nova.** A despesa já foi contada na data de
///     cada compra. O pagamento é uma transferência que tira dinheiro da conta
///     e quita a fatura. Contar como despesa duplicaria o gasto do mês — é o
///     risco nº 4 do PRD.
///
///  3. **Parcelamento gera N compromissos.** R$ 1.200 em 6x vira seis
///     movimentações de R$ 200 nos meses correspondentes, não uma de R$ 1.200.
class TransactionRepository {
  final FinanceRepository _finance;
  final _uuid = const Uuid();

  TransactionRepository([FinanceRepository? finance])
      : _finance = finance ?? FinanceRepository();

  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  // ─────────────────────────────────────────────────────── leitura

  Future<List<TransactionModel>> list({
    DateTime? from,
    DateTime? to,
    int limit = 100,
    bool includePending = true,
  }) async {
    var q = supabaseC.from('transactions').select().eq('user_id', _uid);
    if (from != null) q = q.gte('date', _ymd(from));
    if (to != null) q = q.lte('date', _ymd(to));
    if (!includePending) q = q.eq('confirmation_status', 'confirmed');
    final rows = await q.order('date', ascending: false).limit(limit);
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  /// Movimentações de um tipo num mês, pela data que manda (`date`).
  /// Todas as movimentações do mês, de qualquer tipo.
  ///
  /// Existe separado de [doMes] porque aquele filtra por tipo, e o anexo do
  /// PDF precisa da lista inteira — receitas e despesas na mesma ordem
  /// cronológica em que aconteceram. [userId] serve ao profissional lendo o
  /// mês de um cliente vinculado; a RLS decide se ele pode.
  Future<List<TransactionModel>> todasDoMes({
    required DateTime mes,
    String? userId,
  }) async {
    final inicio = DateTime(mes.year, mes.month, 1);
    final fim = DateTime(mes.year, mes.month + 1, 0);
    final rows = await supabaseC
        .from('transactions')
        .select()
        .eq('user_id', userId ?? _uid)
        .gte('date', _ymd(inicio))
        .lte('date', _ymd(fim))
        .order('date', ascending: true);
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  Future<List<TransactionModel>> doMes({
    required DateTime mes,
    required String tipo,
  }) async {
    final inicio = DateTime(mes.year, mes.month, 1);
    final fim = DateTime(mes.year, mes.month + 1, 0);
    final rows = await supabaseC
        .from('transactions')
        .select()
        .eq('user_id', _uid)
        .eq('type', tipo)
        .gte('date', _ymd(inicio))
        .lte('date', _ymd(fim))
        .order('date', ascending: false);
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  /// O que venceu antes deste mês e ninguém efetivou. A lista as mostra por
  /// cima do mês corrente quando o cliente mantém "Sempre listar vencidas":
  /// uma conta esquecida não pode desaparecer só porque o mês virou.
  Future<List<TransactionModel>> vencidasAntesDe({
    required DateTime mes,
    required String tipo,
  }) async {
    final inicio = DateTime(mes.year, mes.month, 1);
    final rows = await supabaseC
        .from('transactions')
        .select()
        .eq('user_id', _uid)
        .eq('type', tipo)
        .eq('confirmation_status', 'pending')
        .lt('date', _ymd(inicio))
        .order('date', ascending: false)
        .limit(100);
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  /// Uma linha só, relida depois de efetivar ou editar.
  Future<TransactionModel?> byId(String id) async {
    final rows =
        await supabaseC.from('transactions').select().eq('id', id).limit(1);
    if (rows.isEmpty) return null;
    return TransactionModel.fromJson(rows.first);
  }

  /// As ocorrências de uma mesma série, da mais antiga para a mais nova.
  Future<List<TransactionModel>> daSerie(String recurrenceId) async {
    final rows = await supabaseC
        .from('transactions')
        .select()
        .eq('user_id', _uid)
        .eq('recurrence_id', recurrenceId)
        .order('date');
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  /// Campos que só a tela de lista e a de detalhes mexem.
  Future<void> marcar(String id, Map<String, dynamic> campos) => supabaseC
      .from('transactions')
      .update({...campos, 'updated_at': _now()}).eq('id', id);

  /// As tags que o cliente já usou, para a tela de lançamento oferecer as
  /// dele em vez de uma lista inventada. Sem tabela própria: elas vivem na
  /// coluna `tags` das próprias movimentações (0021_entry_details.sql).
  Future<List<String>> tagsUsadas({int limite = 400}) async {
    final rows = await supabaseC
        .from('transactions')
        .select('tags')
        .eq('user_id', _uid)
        .order('date', ascending: false)
        .limit(limite);
    final todas = <String>{};
    for (final r in rows) {
      final t = r['tags'];
      if (t is List) todas.addAll(t.cast<String>());
    }
    return todas.toList()..sort();
  }

  /// Movimentações esperando confirmação do cliente — vindas de recorrência,
  /// importação ou áudio. O PRD exige confirmação antes de valer.
  Future<List<TransactionModel>> pending() async {
    final rows = await supabaseC
        .from('transactions')
        .select()
        .eq('user_id', _uid)
        .eq('confirmation_status', 'pending')
        .order('date');
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  /// Movimentações de uma fatura, na ordem em que foram compradas.
  /// Só despesas entram — o pagamento da fatura é transferência e ficaria
  /// fora do extrato dela, que é o comportamento certo.
  Future<List<TransactionModel>> byInvoice(String invoiceId) async {
    final rows = await supabaseC
        .from('transactions')
        .select()
        .eq('user_id', _uid)
        .eq('card_invoice_id', invoiceId)
        .eq('type', 'expense')
        .order('date');
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

  // ─────────────────────────────────────────────────────── escrita simples

  Future<TransactionModel> add(TransactionModel t) async {
    final row = await supabaseC
        .from('transactions')
        .insert(t.toInsert())
        .select()
        .single();
    return TransactionModel.fromJson(row);
  }

  Future<void> confirm(String id) => supabaseC.from('transactions').update(
      {'confirmation_status': 'confirmed', 'updated_at': _now()}).eq('id', id);

  /// Ajusta uma movimentação antes de confirmá-la. O PRD pede confirmação
  /// **e ajuste** por ocorrência: a recorrência traz o valor do mês passado,
  /// o áudio e o SMS trazem o que o parser entendeu, e nada disso é
  /// necessariamente o que aconteceu.
  Future<void> adjust({
    required String id,
    double? amount,
    String? description,
    String? category,
    DateTime? date,
    String? accountId,
    String? cardId,
  }) async {
    final campos = <String, dynamic>{'updated_at': _now()};
    if (amount != null) campos['amount'] = amount;
    if (description != null) campos['description'] = description;
    if (category != null) campos['category'] = category;
    if (date != null) campos['date'] = _ymd(date);
    if (accountId != null) {
      campos['account_id'] = accountId;
      // Conta e cartão são excludentes: quem paga é um ou outro.
      campos['card_id'] = null;
    }
    if (cardId != null) {
      campos['card_id'] = cardId;
      campos['account_id'] = null;
    }
    await supabaseC.from('transactions').update(campos).eq('id', id);
  }

  Future<void> delete(String id) =>
      supabaseC.from('transactions').delete().eq('id', id);

  /// Apaga as duas pernas de uma transferência de uma vez.
  Future<void> deleteTransfer(String transferGroupId) => supabaseC
      .from('transactions')
      .delete()
      .eq('transfer_group_id', transferGroupId);

  // ─────────────────────────────────────────────────────── despesa no cartão

  /// Compra no crédito: despesa na data da compra, ligada à fatura certa.
  /// Não mexe no saldo de conta nenhuma — o dinheiro só sai quando a fatura
  /// for paga.
  Future<TransactionModel> addCardExpense({
    required CardModel card,
    required double amount,
    required String description,
    required String category,
    required DateTime date,
    String source = 'manual',
  }) async {
    final invoice = await _finance.invoiceForPurchase(card, date);
    return add(TransactionModel(
      userId: _uid,
      amount: amount,
      description: description,
      type: 'expense',
      category: category,
      date: date,
      cardId: card.id,
      cardInvoiceId: invoice.id,
      paymentMethod: 'credit',
      source: source,
    ));
  }

  // ─────────────────────────────────────────────────────── transferência

  /// Transferência entre contas próprias: duas pernas, mesmo grupo.
  /// Nenhuma das duas entra em receita ou despesa.
  Future<String> transferBetweenAccounts({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    required DateTime date,
    String description = 'Transferência',
  }) async {
    if (fromAccountId == toAccountId) {
      throw ArgumentError('Conta de origem e destino são a mesma');
    }
    if (amount <= 0) throw ArgumentError('Valor precisa ser maior que zero');

    final group = _uuid.v4();
    final base = {
      'user_id': _uid,
      'amount': amount,
      'description': description,
      'type': 'transfer',
      'category': 'Transferência',
      'date': _ymd(date),
      'transfer_group_id': group,
      'payment_method': 'transfer',
      'source': 'manual',
      'confirmation_status': 'confirmed',
    };

    await supabaseC.from('transactions').insert([
      {...base, 'account_id': fromAccountId, 'flow': 'out'},
      {...base, 'account_id': toAccountId, 'flow': 'in'},
    ]);
    return group;
  }

  /// Pagamento de fatura. Sai da conta, quita a fatura, **não** vira despesa.
  Future<void> payInvoice({
    required CardInvoiceModel invoice,
    required String fromAccountId,
    required double amount,
    DateTime? paidOn,
  }) async {
    final date = paidOn ?? DateTime.now();

    // Quita a fatura ANTES de lançar o pagamento, e só se ela ainda não
    // estiver paga. A própria linha da fatura vira a tranca: se duas telas
    // mandarem pagar, a segunda não encontra linha para atualizar e para
    // aqui, em vez de debitar a conta de novo.
    //
    // A guarda não confia no status que veio no objeto `invoice`: uma tela
    // pode estar segurando uma cópia velha — foi exatamente assim que um
    // pagamento saiu em dobro em teste. Quem decide é o banco.
    final quitou = await supabaseC
        .from('card_invoices')
        .update({'status': 'paid', 'paid_at': _now()})
        .eq('id', invoice.id!)
        .neq('status', 'paid')
        .select('id');

    if (quitou.isEmpty) {
      throw StateError('Esta fatura já está paga.');
    }

    try {
      await supabaseC.from('transactions').insert({
        'user_id': _uid,
        'amount': amount,
        'description': 'Pagamento de fatura',
        'type': 'transfer',
        'category': 'Transferência',
        'date': _ymd(date),
        'account_id': fromAccountId,
        'card_invoice_id': invoice.id,
        'transfer_group_id': _uuid.v4(),
        'flow': 'out',
        'payment_method': 'transfer',
        'source': 'invoice_payment',
        'confirmation_status': 'confirmed',
      });
    } catch (_) {
      // Devolve a fatura ao estado anterior: melhor ela voltar a aparecer
      // como aberta do que ficar quitada sem o dinheiro ter saído.
      await supabaseC
          .from('card_invoices')
          .update({'status': 'closed', 'paid_at': null}).eq('id', invoice.id!);
      rethrow;
    }
  }

  /// Pagamento de parcela de dívida.
  ///
  /// Diferente do pagamento de fatura: aqui a saída **é** despesa. A fatura
  /// já tinha virado despesa na data de cada compra, então pagá-la seria
  /// contar duas vezes. A dívida não — ela chegou pelo diagnóstico, como um
  /// passivo que já existia antes do app, e nunca passou pelo mês. Contar a
  /// parcela como despesa no mês em que ela sai é o que mostra ao cliente o
  /// peso real da dívida no orçamento dele.
  ///
  /// (Uma dívida que tenha nascido de uma compra já lançada aqui seria outro
  /// caso, e aí sim duplicaria. Hoje nada cria dívida desse jeito.)
  Future<void> payDebtInstallment({
    required DebtModel debt,
    required String fromAccountId,
    required double amount,
    DateTime? paidOn,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('O valor da parcela precisa ser maior que zero.');
    }
    final date = paidOn ?? DateTime.now();

    await add(TransactionModel(
      userId: _uid,
      amount: amount,
      description: 'Parcela — ${debt.name}',
      type: 'expense',
      category: 'Dívidas',
      date: date,
      accountId: fromAccountId,
      debtId: debt.id,
      paymentMethod: 'debit',
      source: 'debt_payment',
      confirmationStatus: 'confirmed',
    ));

    // Nunca deixa o saldo devedor passar de zero: pagar mais do que falta
    // quita, não vira crédito a favor.
    final resta = (debt.remainingAmount - amount).clamp(0.0, double.infinity);
    final pagas = debt.installmentsPaid + 1;

    await supabaseC.from('debts').update({
      'remaining_amount': resta,
      'installments_paid': pagas,
      // 'settled' é o vocabulário do schema; 'paid' não existe lá.
      if (resta == 0) 'status': 'settled',
    }).eq('id', debt.id!);
  }

  /// Contribuição para meta de poupança. Também é transferência: guardar
  /// dinheiro não é gastar. Se entrasse como despesa, inflaria o mês e a
  /// margem do cliente ficaria errada.
  Future<String> contributeToSavings({
    required String fromAccountId,
    String? savingsAccountId,
    required double amount,
    required DateTime date,
    String description = 'Contribuição para meta',
  }) async {
    if (savingsAccountId != null) {
      return transferBetweenAccounts(
        fromAccountId: fromAccountId,
        toAccountId: savingsAccountId,
        amount: amount,
        date: date,
        description: description,
      );
    }
    // Sem conta de poupança cadastrada, registra só a saída.
    final group = _uuid.v4();
    await supabaseC.from('transactions').insert({
      'user_id': _uid,
      'amount': amount,
      'description': description,
      'type': 'transfer',
      'category': 'Transferência',
      'date': _ymd(date),
      'account_id': fromAccountId,
      'transfer_group_id': group,
      'flow': 'out',
      'payment_method': 'transfer',
      'source': 'manual',
      'confirmation_status': 'confirmed',
    });
    return group;
  }

  // ─────────────────────────────────────────────────────── parcelamento

  /// Cria a compra parcelada e as N parcelas, uma por mês.
  ///
  /// A soma das parcelas fecha exatamente com o total: o resto dos centavos
  /// vai na primeira (ver [InstallmentPurchaseModel.installmentAmount]).
  /// Com cartão, cada parcela cai na fatura do seu próprio mês.
  Future<InstallmentPurchaseModel> createInstallmentPurchase({
    required String description,
    required double totalAmount,
    required int installments,
    required DateTime firstDueDate,
    required String category,
    CardModel? card,
    String? accountId,
    DateTime? purchasedOn,
  }) async {
    if (installments < 1) throw ArgumentError('Precisa de ao menos 1 parcela');
    if (card == null && accountId == null) {
      throw ArgumentError('Informe um cartão ou uma conta');
    }

    final header = InstallmentPurchaseModel(
      userId: _uid,
      description: description,
      totalAmount: totalAmount,
      installments: installments,
      firstDueDate: firstDueDate,
      category: category,
      cardId: card?.id,
      accountId: accountId,
      purchasedOn: purchasedOn ?? DateTime.now(),
    );

    final row = await supabaseC
        .from('installment_purchases')
        .insert(header.toInsert())
        .select()
        .single();
    final saved = InstallmentPurchaseModel.fromJson(row);

    final linhas = <Map<String, dynamic>>[];
    for (var n = 1; n <= installments; n++) {
      final vencimento = _addMonths(firstDueDate, n - 1);
      String? invoiceId;
      if (card != null) {
        invoiceId = (await _finance.invoiceForPurchase(card, vencimento)).id;
      }
      linhas.add({
        'user_id': _uid,
        'amount': saved.installmentAmount(n),
        'description': '$description ($n/$installments)',
        'type': 'expense',
        'category': category,
        'date': _ymd(vencimento),
        if (card != null) 'card_id': card.id,
        if (card != null) 'card_invoice_id': invoiceId,
        if (card == null) 'account_id': accountId,
        'installment_purchase_id': saved.id,
        'installment_number': n,
        'installments_total': installments,
        'payment_method': card != null ? 'credit' : 'debit',
        'source': 'installment',
        'confirmation_status': 'confirmed',
      });
    }
    await supabaseC.from('transactions').insert(linhas);
    return saved;
  }

  /// Apaga a compra e, por cascade no banco, todas as parcelas dela.
  Future<void> deleteInstallmentPurchase(String id) =>
      supabaseC.from('installment_purchases').delete().eq('id', id);

  // ─────────────────────────────────────────────────────── recorrência

  /// Gera a ocorrência do mês como **pendente**: o PRD quer que o cliente
  /// confirme ou ajuste cada uma antes de valer.
  Future<TransactionModel> materializeRecurrence(
    RecurrenceModel r,
    DateTime month,
  ) async {
    final dia = _dayIn(DateTime(month.year, month.month, 1), r.dayOfMonth);
    return add(TransactionModel(
      userId: _uid,
      amount: r.amount,
      description: r.description,
      type: r.type,
      category: r.category,
      date: dia,
      accountId: r.cardId == null ? r.accountId : null,
      cardId: r.cardId,
      recurrenceId: r.id,
      source: 'recurrence',
      confirmationStatus: 'pending',
    ));
  }

  // ─────────────────────────────────────────────────────── utilitários

  static String _ymd(DateTime d) => d.toIso8601String().split('T').first;
  static String _now() => DateTime.now().toUtc().toIso8601String();

  static DateTime _addMonths(DateTime d, int months) {
    final alvo = DateTime(d.year, d.month + months, 1);
    return _dayIn(alvo, d.day);
  }

  static DateTime _dayIn(DateTime month, int day) {
    final ultimo = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, day > ultimo ? ultimo : day);
  }
}

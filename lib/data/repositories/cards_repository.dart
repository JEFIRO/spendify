// Acesso aos cartões do módulo "Cartões".
//
// Mora ao lado de FinanceRepository pelo mesmo motivo que AccountsRepository:
// este traz o histórico inteiro que `faturasDoCartao` encadeia, coisa que o
// repositório financeiro geral não tem por que conhecer.

import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/livro_do_mes.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';

class CardsRepository {
  CardsRepository({FinanceRepository? finance, TransactionRepository? tx})
      : _finance = finance ?? FinanceRepository(),
        _tx = tx ?? TransactionRepository();

  final FinanceRepository _finance;
  final TransactionRepository _tx;

  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  /// Todos, inclusive os arquivados: a tela separa.
  Future<List<CardModel>> cartoes() => _finance.cards(includeArchived: true);

  Future<List<CardInvoiceModel>> faturas() => _finance.invoices();

  Future<List<AccountModel>> contas() => _finance.accountsWithBalance();

  /// Compras, estornos e pagamentos de todos os cartões, desde o começo: o
  /// saldo anterior de uma fatura depende de todas as que vieram antes.
  ///
  /// Só o que a conta da fatura e o extrato usam. Quem abre um lançamento relê a
  /// linha inteira.
  Future<List<TransactionModel>> movimentos() async => [
        for (final l in await paginado((de, ate) => supabaseC
            .from('transactions')
            .select('id, user_id, amount, description, type, category, date, '
                'created_at, account_id, card_id, card_invoice_id, '
                'installment_purchase_id, installment_number, '
                'installments_total, confirmation_status, flow')
            .eq('user_id', _uid)
            .or('card_id.not.is.null,card_invoice_id.not.is.null')
            .order('date', ascending: true)
            .order('id', ascending: true)
            .range(de, ate)))
          TransactionModel.fromJson(l),
      ];

  // ─────────────────────────────────────────────────────────── cartão

  Future<CardModel> criar(CardModel c) async {
    if (c.isDefault) await _desligarPadraoAtual();
    return _finance.createCard(c);
  }

  /// Grava as correções. Quando os dias mudam, as faturas abertas são refeitas
  /// ANTES do resto: é o passo que o banco pode recusar, e recusado ele não
  /// deixa o cartão pela metade.
  Future<void> atualizar(
    CardModel c, {
    required CardModel antes,
    required List<CardInvoiceModel> faturas,
    required List<TransactionModel> movimentos,
  }) => audited('editar_cartao', () async {
    final id = c.id;
    if (id == null) throw ArgumentError('Cartão sem id não pode ser atualizado');

    if (c.closingDay != antes.closingDay || c.dueDay != antes.dueDay) {
      final plano = replanejarFaturas(c,
          faturas: faturas, txs: movimentos, hoje: DateTime.now());
      await supabaseC.rpc('change_card_cycle', params: {
        'p_card_id': id,
        'p_closing_day': c.closingDay,
        'p_due_day': c.dueDay,
        'p_plan': [
          for (final p in plano)
            {
              'reference_month': _ymd(p.ciclo.referencia),
              'closing_date': _ymd(p.ciclo.fechamento),
              'due_date': _ymd(p.ciclo.vencimento),
              'transaction_ids': p.lancamentos,
            },
        ],
      });
    }

    if (c.isDefault && !c.archived) await _desligarPadraoAtual(exceto: id);
    await supabaseC
        .from('cards')
        .update(c.toInsert()..remove('user_id'))
        .eq('id', id);
  });

  Future<void> arquivar(String id) =>
      audited('arquivar_cartao', () => supabaseC
      .from('cards')
      .update({'archived': true, 'is_default': false}).eq('id', id));

  Future<void> desarquivar(String id) =>
      audited('desarquivar_cartao', () => supabaseC.from('cards').update({'archived': false}).eq('id', id));

  /// As compras ficam no histórico, sem o cartão (ver `delete_card`, 0035).
  Future<void> excluir(String id) =>
      audited('excluir_cartao', () => supabaseC.rpc('delete_card', params: {'p_card_id': id}));

  Future<void> reordenar(List<CardModel> naNovaOrdem) =>
      audited('reordenar_cartoes', () => Future.wait([
        for (var i = 0; i < naNovaOrdem.length; i++)
          if (naNovaOrdem[i] case final c when c.id != null && c.sortOrder != i)
            supabaseC.from('cards').update({'sort_order': i}).eq('id', c.id!),
      ]));

  Future<void> _desligarPadraoAtual({String? exceto}) async {
    var q = supabaseC
        .from('cards')
        .update({'is_default': false})
        .eq('user_id', _uid)
        .eq('is_default', true);
    if (exceto != null) q = q.neq('id', exceto);
    await q;
  }

  // ─────────────────────────────────────────────────────────── fatura

  /// O mínimo que veio impresso na fatura. Null apaga.
  Future<void> informarMinimo(FaturaDoCartao f, double? valor) => audited('informar_minimo', () async {
    final id = await _garantirFatura(f);
    await supabaseC
        .from('card_invoices')
        .update({'minimum_payment': valor}).eq('id', id);
  });

  Future<void> pagar({
    required String pagamentoId,
    required FaturaDoCartao fatura,
    required String contaId,
    required double valor,
    required DateTime data,
  }) => audited('pagar_fatura', () async => _tx.payInvoice(
        id: pagamentoId,
        invoiceId: await _garantirFatura(fatura),
        fromAccountId: contaId,
        amount: valor,
        paidOn: data,
      ));

  Future<void> desfazerPagamento(String pagamentoId) =>
      audited('desfazer_pagamento_da_fatura', () => _tx.undoInvoicePayment(pagamentoId));

  /// A fatura na tela pode ainda não ter linha no banco (só saldo que rolou, ou
  /// compra antiga sem fatura). Pagar exige que ela e as compras dela estejam
  /// gravadas, porque é o banco quem confere quanto falta.
  Future<String> _garantirFatura(FaturaDoCartao f) async {
    final id = f.ciclo.faturaId ??
        (await _finance.ensureInvoice(f.cartao, f.ciclo)).id!;
    final soltas = [
      for (final t in f.lancamentos)
        if (t.id != null && t.cardInvoiceId == null) t.id!,
    ];
    if (soltas.isNotEmpty) {
      await supabaseC
          .from('transactions')
          .update({'card_invoice_id': id}).inFilter('id', soltas);
    }
    return id;
  }

  static String _ymd(DateTime d) => d.toIso8601String().split('T').first;
}

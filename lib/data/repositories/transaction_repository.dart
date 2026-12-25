import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/livro_do_mes.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/card_invoice.dart' show soODia;
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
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

  /// As do mês, de um tipo só. O tipo se separa aqui: a consulta é a mesma da
  /// tela inicial, e quem vem de lá já a tem na mão.
  Future<List<TransactionModel>> doMes({
    required DateTime mes,
    required String tipo,
  }) async =>
      [
        for (final l in await LivroDoMes.linhasDe(mes))
          if (l['type'] == tipo) TransactionModel.fromJson(l),
      ];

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
        .select(LivroDoMes.colunas)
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
        await supabaseC
            .from('transactions')
            .select(LivroDoMes.colunas)
            .eq('id', id)
            .limit(1);
    if (rows.isEmpty) return null;
    return TransactionModel.fromJson(rows.first);
  }

  /// As ocorrências de uma mesma série, da mais antiga para a mais nova.
  Future<List<TransactionModel>> daSerie(String recurrenceId) async {
    final rows = await supabaseC
        .from('transactions')
        .select(LivroDoMes.colunas)
        .eq('user_id', _uid)
        .eq('recurrence_id', recurrenceId)
        .order('date');
    return rows
        .map<TransactionModel>((r) => TransactionModel.fromJson(r))
        .toList();
  }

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
    // Uma planilha grande passa das 1000 linhas que o banco devolve de uma vez.
    Future<List<Linha>> ler(String colunas) =>
        paginado((de, ate) => supabaseC
            .from('transactions')
            .select(colunas)
            .eq('user_id', _uid)
            .eq('confirmation_status', 'pending')
            .order('date')
            .order('id')
            .range(de, ate));
    List<Linha> rows;
    try {
      rows = await ler('${LivroDoMes.colunas}, import_id');
    } on PostgrestException catch (e) {
      // Banco que ainda não recebeu a 0045: a lista vale, só não há lotes.
      if (e.code != '42703') rethrow;
      rows = await ler(LivroDoMes.colunas);
    }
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

  /// Leva ao banco o que a tela já mostra: as linhas que nasceram, as que
  /// mudaram e as que saíram. Devolve cada uma como ficou, na mesma ordem.
  ///
  /// Repetir é inofensivo: o id das novas nasce no aparelho, e atualizar ou
  /// apagar duas vezes dá no mesmo. É o que permite tentar de novo quando a
  /// resposta se perde.
  Future<List<Linha?>> gravar(List<LinhaMudada> linhas,
      {bool desfazer = false}) {
    Future<List<Linha?>> corpo() => _gravar(linhas);
    if (linhas.every((l) => l.antes == null)) {
      return audited('salvar_lancamento', desfazer: desfazer, corpo);
    }
    if (linhas.every((l) => l.depois == null)) {
      return audited('excluir_lancamento', desfazer: desfazer, corpo);
    }
    return audited('editar_lancamento', desfazer: desfazer, corpo);
  }

  Future<List<Linha?>> _gravar(List<LinhaMudada> linhas) async {
    final ficaram = [for (final l in linhas) l.depois];

    final novas = [
      for (var i = 0; i < linhas.length; i++)
        if (linhas[i].antes == null) i,
    ];
    if (novas.isNotEmpty) {
      final prontas = await _comFaturas(
          [for (final i in novas) TransactionModel.fromJson(ficaram[i]!)]);
      for (var n = 0; n < novas.length; n++) {
        ficaram[novas[n]] = prontas[n].toLinha();
      }
      await _inserir([for (final i in novas) ficaram[i]!]);
    }

    // Uma mesma mudança em várias linhas é um pedido só.
    final iguais = <String, (Linha, List<int>)>{};
    for (var i = 0; i < linhas.length; i++) {
      final (antes, depois) = (linhas[i].antes, linhas[i].depois);
      if (antes == null || depois == null) continue;
      final campos = {
        for (final c in {...antes.keys, ...depois.keys})
          if (antes[c] != depois[c] &&
              jsonEncode(antes[c]) != jsonEncode(depois[c]))
            c: depois[c],
      };
      if (campos.isEmpty) continue;
      (iguais[jsonEncode(campos)] ??= (campos, [])).$2.add(i);
    }
    String id(int i) =>
        Mudancas.instancia.idNoServidor(linhas[i].ids.first);
    await Future.wait([
      for (final (campos, quais) in iguais.values)
        quais.length > _cabemNoEndereco &&
                campos.keys.every(_mudamEmMassa.contains)
            ? _emMassa([for (final i in quais) id(i)], campos)
            : supabaseC
                .from('transactions')
                .update({...campos, 'updated_at': _now()})
                .inFilter('id', [for (final i in quais) id(i)]),
    ]);
    for (final (campos, quais) in iguais.values) {
      final mudouDeFatura = !campos.containsKey('card_invoice_id') &&
          (campos.containsKey('date') || campos.containsKey('card_id'));
      for (final i in quais) {
        final semFatura = ficaram[i]!['card_id'] != null &&
            ficaram[i]!['card_invoice_id'] == null;
        if (mudouDeFatura || semFatura) {
          ficaram[i] = (await acertarFatura(id(i)))?.toLinha() ?? ficaram[i];
        }
      }
    }

    final saem = [
      for (var i = 0; i < linhas.length; i++)
        if (ficaram[i] == null) id(i),
    ];
    if (saem.length > _cabemNoEndereco) {
      await _emMassa(saem, null);
    } else if (saem.isNotEmpty) {
      await supabaseC.from('transactions').delete().inFilter('id', saem);
    }
    return ficaram;
  }

  /// Os ids vão no endereço do pedido, que tem tamanho máximo.
  static const _cabemNoEndereco = 100;
  static const _mudamEmMassa = {
    'confirmation_status', 'category', 'subcategory', 'settled_date', //
  };

  /// Muda todas ou nenhuma. [campos] nulo exclui.
  Future<void> _emMassa(List<String> ids, Linha? campos) => audited(
      'editar_lancamento',
      () => supabaseC.rpc('mudar_lancamentos',
          params: {'p_ids': ids, 'p_campos': campos}));

  Future<void> _inserir(List<Linha> linhas) async {
    try {
      await supabaseC.from('transactions').insert(linhas, defaultToNull: false);
    } on PostgrestException catch (e) {
      // A primeira tentativa chegou, e foi a resposta que se perdeu.
      if (e.code != '23505' || !e.message.contains('transactions_pkey')) {
        rethrow;
      }
    }
  }

  /// Grava uma movimentação. A de cartão sai daqui sempre com fatura: era um
  /// passo que cada tela precisava lembrar, e quem esquecia (a conta fixa no
  /// cartão) criava uma compra que não aparecia em fatura nenhuma.
  Future<TransactionModel> add(TransactionModel t) => audited('salvar_lancamento', () async {
    final row = await supabaseC
        .from('transactions')
        .insert((await _comFatura(t)).toInsert())
        .select()
        .single();
    return TransactionModel.fromJson(row);
  });

  /// Grava uma planilha inteira ou nada dela, como o lote [id]. Repetir com o
  /// mesmo id devolve o resultado da primeira vez.
  ///
  /// Cada linha leva as marcas que a identificam; a que o banco já tem fica de
  /// fora, a não ser que venha com `forcar`. [deFora] são as repetidas que nem
  /// saíram do aparelho.
  Future<({int importadas, int repetidas})> importarPlanilha({
    required String id,
    required String arquivo,
    required String modelo,
    required List<({TransactionModel t, Linha marcas})> linhas,
    int deFora = 0,
  }) =>
      audited('importar_lancamentos', () async {
        final prontas = await _comFaturas([for (final l in linhas) l.t]);
        final pedido = (
          id: id,
          arquivo: arquivo,
          modelo: modelo,
          linhas: prontas,
          marcas: [for (final l in linhas) l.marcas],
          deFora: deFora,
        );
        // Acima disto montar o texto para a tela. Abaixo, a viagem até a outra
        // isolate custaria mais que a conta.
        final Uint8List corpo;
        if (linhas.length > 500) {
          // Copiar as linhas para lá também custa: a tela respira antes.
          await Future<void>.delayed(Duration.zero);
          corpo = await compute(_corpoDaPlanilha, pedido);
        } else {
          corpo = _corpoDaPlanilha(pedido);
        }
        final r = await _rpcPronta('importar_planilha', corpo) as Map;
        return (
          importadas: r['importadas'] as int,
          repetidas: r['repetidas'] as int,
        );
      });

  /// Como `supabaseC.rpc`, com o corpo já escrito: o cliente do Supabase só
  /// aceita o mapa, e o transforma em texto na thread da tela.
  static Future<dynamic> _rpcPronta(String funcao, Uint8List corpo) async {
    final rest = supabaseC.rest;
    final pedido = http.Request('POST', Uri.parse('${rest.url}/rpc/$funcao'))
      ..headers.addAll({
        ...rest.headers,
        ...supabaseC.headers,
        'Content-Type': 'application/json',
      })
      ..bodyBytes = corpo;
    final r = await http.Response.fromStream(
        await rest.httpClient!.send(pedido));
    final texto = utf8.decode(r.bodyBytes, allowMalformed: true);
    if (r.statusCode < 300) return jsonDecode(texto);
    Object? erro;
    try {
      erro = jsonDecode(texto);
    } on FormatException {
      // Erro de fora do banco (o servidor no ar, por exemplo) não vem em JSON.
    }
    throw PostgrestException.fromJson(
      erro is Map<String, dynamic> ? erro : const {},
      message: texto,
      code: r.statusCode,
      details: r.reasonPhrase,
    );
  }

  /// Grava de uma vez o que veio de SMS.
  Future<void> importar(List<TransactionModel> linhas) => audited('importar_lancamentos', () async {
    if (linhas.isEmpty) return;
    await supabaseC.from('transactions').insert([
      for (final t in await _comFaturas(linhas)) t.toInsert(),
    ]);
  });

  /// As compras de cartão com a fatura de cada uma: uma leitura por cartão, e
  /// não por linha. A que já tem fatura fica com a dela.
  Future<List<TransactionModel>> _comFaturas(
      List<TransactionModel> linhas) async {
    bool falta(TransactionModel t) =>
        t.cardId != null && t.cardInvoiceId == null && !t.isTransfer;
    final faturas = <String, Map<DateTime, CardInvoiceModel>>{};
    for (final id in linhas.where(falta).map((t) => t.cardId!).toSet()) {
      final card = await _finance.card(id);
      if (card == null) throw StateError('Cartão não encontrado');
      faturas[id] = await _finance.invoicesForPurchases(card,
          linhas.where((t) => falta(t) && t.cardId == id).map((t) => t.date));
    }
    return [
      for (final t in linhas)
        falta(t)
            ? t.copyWith(cardInvoiceId: faturas[t.cardId]?[soODia(t.date)]?.id)
            : t,
    ];
  }

  Future<TransactionModel> _comFatura(TransactionModel t) async {
    if (t.cardId == null || t.cardInvoiceId != null || t.isTransfer) return t;
    final card = await _finance.card(t.cardId!);
    if (card == null) return t;
    final fatura = await _finance.invoiceForPurchase(card, t.date);
    return t.copyWith(cardInvoiceId: fatura.id);
  }

  /// Põe a movimentação na fatura que a data e o cartão dela pedem agora.
  /// Devolve a linha como ficou.
  ///
  /// Parcela é exceção: ela segue a fila do parcelamento, uma por fatura, e só
  /// troca de fatura se trocar de cartão.
  Future<TransactionModel?> acertarFatura(String id) async {
    final t = await byId(id);
    if (t == null || t.isTransfer) return t;

    String? certa;
    if (t.cardId != null) {
      final card = await _finance.card(t.cardId!);
      if (card == null) return t;
      if (t.isInstallment && t.cardInvoiceId != null) {
        final atual = await supabaseC
            .from('card_invoices')
            .select('card_id')
            .eq('id', t.cardInvoiceId!)
            .maybeSingle();
        if (atual?['card_id'] == t.cardId) return t;
      }
      certa = (await _finance.invoiceForPurchase(card, t.date)).id;
    }
    if (certa == t.cardInvoiceId) return t;
    final linha = await supabaseC
        .from('transactions')
        .update({'card_invoice_id': certa})
        .eq('id', id)
        .select()
        .single();
    return TransactionModel.fromJson(linha);
  }

  /// Apaga as duas pernas de uma transferência de uma vez.
  Future<void> deleteTransfer(String transferGroupId) =>
      audited('excluir_transferencia', () => supabaseC
      .from('transactions')
      .delete()
      .eq('transfer_group_id', transferGroupId));

  // ─────────────────────────────────────────────────────── transferência

  /// Transferência entre contas próprias: duas pernas, mesmo grupo, ainda por
  /// gravar. Nenhuma das duas entra em receita ou despesa.
  List<TransactionModel> pernasDaTransferencia({
    required String fromAccountId,
    required String toAccountId,
    required double amount,
    required DateTime date,
    String description = 'Transferência',
  }) {
    if (fromAccountId == toAccountId) {
      throw ArgumentError('Conta de origem e destino são a mesma');
    }
    if (amount <= 0) throw ArgumentError('Valor precisa ser maior que zero');

    final grupo = _uuid.v4();
    return [
      for (final (conta, flow) in [
        (fromAccountId, 'out'),
        (toAccountId, 'in'),
      ])
        TransactionModel(
          id: _uuid.v4(),
          userId: _uid,
          amount: amount,
          description: description,
          type: 'transfer',
          category: 'Transferência',
          date: date,
          accountId: conta,
          transferGroupId: grupo,
          flow: flow,
          paymentMethod: 'transfer',
          source: 'manual',
        ),
    ];
  }

  /// Pagamento de fatura, inteiro ou em parte. Sai da conta, abate a fatura e
  /// **não** vira despesa.
  ///
  /// Quem confere o valor é o banco (`pay_card_invoice`, 0035), com o cartão
  /// travado: uma tela pode estar segurando uma cópia velha da fatura, e foi
  /// assim que um pagamento saiu em dobro em teste. [id] é o do lançamento e
  /// nasce na tela, então repetir a mesma chamada não paga duas vezes.
  Future<void> payInvoice({
    required String id,
    required String invoiceId,
    required String fromAccountId,
    required double amount,
    DateTime? paidOn,
  }) =>
      audited('pagar_fatura', () => supabaseC.rpc('pay_card_invoice', params: {
        'p_id': id,
        'p_invoice_id': invoiceId,
        'p_account_id': fromAccountId,
        'p_amount': amount,
        'p_date': _ymd(paidOn ?? DateTime.now()),
      }));

  /// Desfaz um pagamento. O saldo da conta e o da fatura são derivados dele, e
  /// voltam os dois juntos.
  Future<void> undoInvoicePayment(String id) =>
      audited('desfazer_pagamento_da_fatura', () => supabaseC.rpc('undo_invoice_payment', params: {'p_id': id}));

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
  ///
  /// [id] é o do lançamento e nasce na tela, então repetir a mesma chamada não
  /// paga duas vezes.
  Future<void> payDebtInstallment({
    required String id,
    required DebtModel debt,
    required String fromAccountId,
    required double amount,
    DateTime? paidOn,
  }) => audited('pagar_divida', () async {
    if (amount <= 0) {
      throw ArgumentError('O valor da parcela precisa ser maior que zero.');
    }
    final (linha, jaPaga) = await (
      supabaseC.from('debts').select().eq('id', debt.id!).single(),
      supabaseC.from('transactions').select('id').eq('id', id).maybeSingle(),
    ).wait;
    final noBanco = DebtModel.fromJson(linha);
    // A tentativa anterior foi até o fim; só a resposta se perdeu.
    if (jaPaga != null && noBanco.installmentsPaid != debt.installmentsPaid) {
      return;
    }
    if (jaPaga == null) {
      await _inserir([
        TransactionModel(
          id: id,
          userId: _uid,
          amount: amount,
          description: 'Parcela — ${debt.name}',
          type: 'expense',
          category: 'Dívidas',
          date: paidOn ?? DateTime.now(),
          accountId: fromAccountId,
          debtId: debt.id,
          paymentMethod: 'debit',
          source: 'debt_payment',
          confirmationStatus: 'confirmed',
        ).toLinha(),
      ]);
    }

    final depois = noBanco.comParcelaPaga(amount);
    await supabaseC.from('debts').update({
      'remaining_amount': depois.remainingAmount,
      'installments_paid': depois.installmentsPaid,
      // 'settled' é o vocabulário do schema; 'paid' não existe lá.
      if (depois.remainingAmount == 0) 'status': 'settled',
    }).eq('id', debt.id!);
  });

  /// Contribuição para meta de poupança, ainda por gravar. Também é
  /// transferência: guardar dinheiro não é gastar. Se entrasse como despesa,
  /// inflaria o mês e a margem do cliente ficaria errada.
  List<TransactionModel> contribuicaoParaMeta({
    required String fromAccountId,
    String? savingsAccountId,
    required double amount,
    required DateTime date,
    String description = 'Contribuição para meta',
  }) {
    if (savingsAccountId != null) {
      return pernasDaTransferencia(
        fromAccountId: fromAccountId,
        toAccountId: savingsAccountId,
        amount: amount,
        date: date,
        description: description,
      );
    }
    // Sem conta de poupança cadastrada, registra só a saída.
    return [
      TransactionModel(
        id: _uuid.v4(),
        userId: _uid,
        amount: amount,
        description: description,
        type: 'transfer',
        category: 'Transferência',
        date: date,
        accountId: fromAccountId,
        transferGroupId: _uuid.v4(),
        flow: 'out',
        paymentMethod: 'transfer',
        source: 'manual',
      ),
    ];
  }

  // ─────────────────────────────────────────────────────── parcelamento

  /// As parcelas de [compra], uma por mês, ainda por gravar.
  ///
  /// A soma das parcelas fecha exatamente com o total: o resto dos centavos
  /// vai na primeira (ver [InstallmentPurchaseModel.installmentAmount]).
  List<TransactionModel> parcelasDe(InstallmentPurchaseModel compra) => [
        for (var n = 1; n <= compra.installments; n++)
          TransactionModel(
            id: _uuid.v4(),
            userId: compra.userId,
            amount: compra.installmentAmount(n),
            description: '${compra.description} ($n/${compra.installments})',
            type: 'expense',
            category: compra.category,
            date: _addMonths(compra.firstDueDate, n - 1),
            cardId: compra.cardId,
            accountId: compra.cardId == null ? compra.accountId : null,
            installmentPurchaseId: compra.id,
            installmentNumber: n,
            installmentsTotal: compra.installments,
            paymentMethod: compra.cardId == null ? 'debit' : 'credit',
            source: 'installment',
          ),
      ];

  /// Grava a compra parcelada e as [parcelas] dela. Com cartão, cada parcela cai
  /// na fatura do seu próprio mês. Repetir com os mesmos ids não duplica nada.
  Future<List<Linha?>> gravarParcelada(
    InstallmentPurchaseModel compra,
    List<TransactionModel> parcelas, {
    CardModel? cartao,
  }) => audited('comprar_parcelado', () async {
    await supabaseC.from('installment_purchases').upsert(
        {'id': compra.id, ...compra.toInsert()},
        ignoreDuplicates: true);
    final faturas = cartao == null
        ? null
        : await _finance.invoicesForInstallments(
            cartao, compra.firstDueDate, compra.installments);
    return gravar([
      for (final (i, p) in parcelas.indexed)
        LinhaMudada(depois: {
          ...p.toLinha(),
          if (faturas != null) 'card_invoice_id': faturas[i].id,
        }),
    ]);
  });

  /// Apaga a compra e, por cascade no banco, todas as parcelas dela.
  Future<void> deleteInstallmentPurchase(String id) =>
      audited('excluir_parcelamento', () => supabaseC.from('installment_purchases').delete().eq('id', id));

  // ─────────────────────────────────────────────────────── recorrência

  /// Gera a ocorrência do mês como **pendente**: o PRD quer que o cliente
  /// confirme ou ajuste cada uma antes de valer.
  Future<TransactionModel> materializeRecurrence(
    RecurrenceModel r,
    DateTime month,
  ) =>
      add(ocorrenciaDe(r, month));

  /// A ocorrência de [r] no mês de [month], com id próprio, ainda por gravar.
  TransactionModel ocorrenciaDe(RecurrenceModel r, DateTime month) =>
      TransactionModel(
        id: _uuid.v4(),
        userId: _uid,
        amount: r.amount,
        description: r.description,
        type: r.type,
        category: r.category,
        date: _dayIn(DateTime(month.year, month.month, 1), r.dayOfMonth),
        accountId: r.cardId == null ? r.accountId : null,
        cardId: r.cardId,
        recurrenceId: r.id,
        source: 'recurrence',
        confirmationStatus: 'pending',
      );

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

/// O corpo de `importar_planilha`. Corre noutra isolate: só dados entram e saem.
Uint8List _corpoDaPlanilha(
        ({
          String id,
          String arquivo,
          String modelo,
          List<TransactionModel> linhas,
          List<Linha> marcas,
          int deFora,
        }) p) =>
    JsonUtf8Encoder().convert({
      'p_id': p.id,
      'p_arquivo': p.arquivo,
      'p_modelo': p.modelo,
      'p_linhas': [
        for (final (i, t) in p.linhas.indexed)
          {...t.toInsert(), ...p.marcas[i]}
            ..remove('user_id')
            ..remove('source'),
      ],
      'p_fora': p.deFora,
    }) as Uint8List;

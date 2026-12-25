// Movimentações esperando confirmação.
//
// É a porta por onde tudo que o app adivinhou precisa passar: recorrência,
// áudio, CSV e SMS criam linha pendente, e o PRD exige que o cliente
// confirme — e possa ajustar — antes de ela valer. Nada aqui entra no saldo
// nem no mês enquanto estiver pendente.

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class PendingController extends GetxController with LeDoBanco {
  final _tx = TransactionRepository();
  final _finance = FinanceRepository();

  final RxList<TransactionModel> pendentes = <TransactionModel>[].obs;
  final RxList<AccountModel> contas = <AccountModel>[].obs;
  final RxList<CardModel> cartoes = <CardModel>[].obs;

  @override
  final RxBool carregando = false.obs;

  int get quantidade => pendentes.length;

  /// De que importação veio cada linha. Guardado à parte: a linha que volta de uma
  /// gravação não traz isso, e ela sairia do lote sem ninguém mandar.
  final _loteDe = <String, String>{};

  List<TransactionModel> doLote(String? lote) => lote == null
      ? pendentes
      : pendentes.where((t) => _loteDe[t.id] == lote).toList();

  /// Quanto está em jogo, se tudo for confirmado como está.
  static double saidasDe(List<TransactionModel> l) => l
      .where((t) => t.type == 'expense')
      .fold<double>(0, (s, t) => s + t.amount);

  static double entradasDe(List<TransactionModel> l) => l
      .where((t) => t.type == 'income')
      .fold<double>(0, (s, t) => s + t.amount);

  /// O que veio do banco e de quando é. As listas acima são isto com o que o
  /// cliente já mudou na tela por cima.
  var _lidas = (const <TransactionModel>[], 0);
  var _contasLidas = (const <AccountModel>[], 0);
  Worker? _mudancas;

  @override
  void onInit() {
    super.onInit();
    _mudancas = Mudancas.instancia.aoMudar(refazer);
    carregar();
  }

  @override
  void onClose() {
    _mudancas?.dispose();
    super.onClose();
  }

  void refazer() {
    final antes = pendentes.length;
    var lista = comMudancas(
      _lidas.$1,
      Mudancas.instancia.depoisDe(_lidas.$2),
      id: (t) => t.id,
      de: TransactionModel.fromJson,
      cabe: (l) => l['confirmation_status'] == 'pending',
    );
    // O que voltou à espera entra na ordem da data, como o banco devolve.
    if (lista.length > antes) {
      mergeSort(lista = [...lista],
          compare: (a, b) => b.date.compareTo(a.date));
    }
    pendentes.assignAll(lista);
    final mudancas = Mudancas.instancia.depoisDe(_contasLidas.$2);
    contas.assignAll(_contasLidas.$1.map((c) => c.comSaldo(mudancas)));
  }

  @override
  Future<Mostrar> ler() async {
    final (lidas, contasLidas, cartoes) = await (
      datado(_tx.pending),
      datado(_finance.accountsWithBalance),
      _finance.cards(),
    ).wait;
    return () {
      _lidas = lidas;
      _loteDe.addAll({
        for (final t in lidas.$1)
          if (t.importId case final lote?) t.id!: lote,
      });
      _contasLidas = contasLidas;
      this.cartoes.assignAll(cartoes);
      refazer();
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não foi possível carregar.');

  /// Uma pendente sem conta nem cartão não pode ser confirmada: ela entraria
  /// no mês sem sair de lugar nenhum, e o saldo pararia de bater. Foi
  /// exatamente esse o bug do lançamento solto.
  bool temDestino(TransactionModel t) => t.temDestino;

  bool confirmar(BuildContext context, TransactionModel t) {
    if (t.id == null) return false;
    if (!temDestino(t)) {
      CustomToast.errorToast(
        'Falta o destino',
        'Diga de qual conta ou cartão isso sai antes de confirmar.',
      );
      return false;
    }
    final linhas = [_com(t, _confirmada)];
    return mudarNaHora(
      context,
      'situação',
      linhas,
      gravar: () => _gravarConfirmadas(linhas),
      feito: '"${t.description}" confirmada',
      falhou: 'Não deu para confirmar.',
    );
  }

  /// Confirma as que já têm destino, e diz quantas ficaram para trás. Sem
  /// [quais], a lista inteira.
  void confirmarTodas(BuildContext context, [List<TransactionModel>? quais]) {
    final lista = quais ?? pendentes;
    final prontas = lista.where(temDestino).toList();
    final semDestino = lista.length - prontas.length;

    if (prontas.isEmpty) {
      CustomToast.errorToast('Nada a confirmar',
          'Nenhuma delas tem conta ou cartão definido ainda.');
      return;
    }

    final linhas = [for (final t in prontas) _com(t, _confirmada)];
    mudarNaHora(
      context,
      'situação',
      linhas,
      gravar: () => _gravarConfirmadas(linhas),
      feito: semDestino == 0
          ? '${prontas.length} movimentação(ões) confirmada(s)'
          : '${prontas.length} confirmada(s); $semDestino sem conta ou '
              'cartão ficaram esperando',
      falhou: 'Não deu para confirmar.',
    );
  }

  void ajustar(
    BuildContext context, {
    required TransactionModel t,
    double? valor,
    String? descricao,
    String? categoria,
    DateTime? data,
    String? contaId,
    String? cartaoId,
  }) {
    if (t.id == null) return;
    final linhas = [
      _com(t, {
        if (valor != null) 'amount': valor,
        if (descricao != null) 'description': descricao,
        if (categoria != null) 'category': categoria,
        if (data != null) 'date': diaNoBanco(data),
        // Conta e cartão são excludentes: quem paga é um ou outro.
        if (contaId != null) ...{
          'account_id': contaId,
          'card_id': null,
          'payment_method': t.isTransfer ? 'transfer' : 'debit',
        },
        if (cartaoId != null) ...{
          'card_id': cartaoId,
          'account_id': null,
          'payment_method': 'credit',
        },
      }),
    ];
    mudarNaHora(
      context,
      'corrigir',
      linhas,
      gravar: () => audited('ajustar_lancamento', () => _tx.gravar(linhas)),
      feito: 'Ajustada',
      falhou: 'Não deu para salvar o ajuste.',
    );
  }

  /// A mesma categoria para várias de uma vez.
  void mudarCategoria(
      BuildContext context, List<TransactionModel> quais, String categoria) {
    final linhas = [
      for (final t in quais)
        // A subcategoria era da categoria antiga.
        _com(t, {'category': categoria, 'subcategory': null}),
    ];
    mudarNaHora(
      context,
      'corrigir',
      linhas,
      gravar: () => audited('ajustar_lancamento', () => _tx.gravar(linhas)),
      feito: quais.length == 1
          ? 'Categoria mudada'
          : 'Categoria mudada em ${quais.length}',
      falhou: 'Não deu para mudar a categoria.',
    );
  }

  void descartarVarias(BuildContext context, List<TransactionModel> quais) {
    mudarNaHora(
      context,
      'excluir',
      [for (final t in quais) LinhaMudada(antes: t.toLinha())],
      feito: quais.length == 1
          ? 'Descartada'
          : '${quais.length} descartadas',
      falhou: 'Não deu para descartar.',
    );
  }

  void descartar(BuildContext context, TransactionModel t) {
    if (t.id == null) return;
    mudarNaHora(
      context,
      'excluir',
      [LinhaMudada(antes: t.toLinha())],
      feito: 'Descartada',
      falhou: 'Não deu para descartar.',
    );
  }

  static const _confirmada = {'confirmation_status': 'confirmed'};

  Future<List<Linha?>> _gravarConfirmadas(List<LinhaMudada> linhas) =>
      audited('confirmar_lancamento', () => _tx.gravar(linhas));

  static LinhaMudada _com(TransactionModel t, Linha campos) => LinhaMudada(
        antes: t.toLinha(),
        depois: corrigida(t.toLinha(), campos),
      );

  /// De onde a linha veio, em palavras que o cliente entende.
  String origem(TransactionModel t) => switch (t.source) {
        'recurrence' => 'Conta fixa',
        'audio' => 'Ditado',
        'sms' => 'SMS do banco',
        'csv' => 'Planilha importada',
        'installment' => 'Parcelamento',
        'invoice_payment' => 'Pagamento de fatura',
        'debt_payment' => 'Parcela de dívida',
        'split' => 'Conta dividida',
        _ => 'Lançamento',
      };
}

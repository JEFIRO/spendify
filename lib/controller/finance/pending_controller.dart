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
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class PendingController extends GetxController {
  final _tx = TransactionRepository();
  final _finance = FinanceRepository();

  final RxList<TransactionModel> pendentes = <TransactionModel>[].obs;
  final RxList<AccountModel> contas = <AccountModel>[].obs;
  final RxList<CardModel> cartoes = <CardModel>[].obs;

  final RxBool carregando = false.obs;

  int get quantidade => pendentes.length;

  /// Quanto está em jogo, se tudo for confirmado como está.
  double get totalSaidas => pendentes
      .where((t) => t.type == 'expense')
      .fold<double>(0, (s, t) => s + t.amount);

  double get totalEntradas => pendentes
      .where((t) => t.type == 'income')
      .fold<double>(0, (s, t) => s + t.amount);

  /// O que veio do banco e de quando é. As listas acima são isto com o que o
  /// cliente já mudou na tela por cima.
  var _lidas = const <TransactionModel>[];
  var _contasLidas = const <AccountModel>[];
  var _lidoEm = 0;
  Worker? _mudancas;

  @override
  void onInit() {
    super.onInit();
    _mudancas = ever(Mudancas.instancia.versao, (_) => _refazer());
    carregar();
  }

  @override
  void onClose() {
    _mudancas?.dispose();
    super.onClose();
  }

  void _refazer() {
    final mudancas = Mudancas.instancia.depoisDe(_lidoEm);
    final antes = pendentes.length;
    var lista = comMudancas(
      _lidas,
      mudancas,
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
    contas.assignAll(_contasLidas.map((c) => c.comSaldo(mudancas)));
  }

  Future<void> carregar() async {
    carregando.value = true;
    final em = Mudancas.instancia.agora();
    try {
      final r = await Future.wait([
        _tx.pending(),
        _finance.accountsWithBalance(),
        _finance.cards(),
      ]);
      _lidas = r[0] as List<TransactionModel>;
      _contasLidas = r[1] as List<AccountModel>;
      _lidoEm = em;
      cartoes.value = r[2] as List<CardModel>;
      _refazer();
    } catch (e) {
      debugPrint('PendingController: falha ao carregar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível carregar.');
    } finally {
      carregando.value = false;
    }
  }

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

  /// Confirma todas as que já têm destino, e diz quantas ficaram para trás.
  void confirmarTodas(BuildContext context) {
    final prontas = pendentes.where(temDestino).toList();
    final semDestino = pendentes.length - prontas.length;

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
          'payment_method': 'debit',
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

// Movimentações esperando confirmação.
//
// É a porta por onde tudo que o app adivinhou precisa passar: recorrência,
// áudio, CSV e SMS criam linha pendente, e o PRD exige que o cliente
// confirme — e possa ajustar — antes de ela valer. Nada aqui entra no saldo
// nem no mês enquanto estiver pendente.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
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

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final r = await Future.wait([
        _tx.pending(),
        _finance.accountsWithBalance(),
        _finance.cards(),
      ]);
      pendentes.value = r[0] as List<TransactionModel>;
      contas.value = r[1] as List<AccountModel>;
      cartoes.value = r[2] as List<CardModel>;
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
  bool temDestino(TransactionModel t) =>
      t.accountId != null || t.cardId != null;

  Future<bool> confirmar(TransactionModel t) async {
    if (t.id == null) return false;
    if (!temDestino(t)) {
      CustomToast.errorToast(
        'Falta o destino',
        'Diga de qual conta ou cartão isso sai antes de confirmar.',
      );
      return false;
    }
    try {
      await _tx.confirm(t.id!);
      await carregar();
      return true;
    } catch (e) {
      debugPrint('PendingController: falha ao confirmar — $e');
      CustomToast.errorToast('Erro ao confirmar', e.toString());
      return false;
    }
  }

  /// Confirma todas as que já têm destino, e diz quantas ficaram para trás.
  Future<void> confirmarTodas() async {
    final prontas = pendentes.where(temDestino).toList();
    final semDestino = pendentes.length - prontas.length;

    if (prontas.isEmpty) {
      CustomToast.errorToast('Nada a confirmar',
          'Nenhuma delas tem conta ou cartão definido ainda.');
      return;
    }

    try {
      for (final t in prontas) {
        if (t.id != null) await _tx.confirm(t.id!);
      }
      await carregar();
      CustomToast.successToast(
        'Confirmadas',
        semDestino == 0
            ? '${prontas.length} movimentação(ões) confirmada(s).'
            : '${prontas.length} confirmada(s); $semDestino sem destino '
                'ficaram esperando.',
      );
    } catch (e) {
      debugPrint('PendingController: falha ao confirmar todas — $e');
      CustomToast.errorToast('Erro ao confirmar', e.toString());
    }
  }

  Future<void> ajustar({
    required TransactionModel t,
    double? valor,
    String? descricao,
    String? categoria,
    DateTime? data,
    String? contaId,
    String? cartaoId,
  }) async {
    if (t.id == null) return;
    try {
      await _tx.adjust(
        id: t.id!,
        amount: valor,
        description: descricao,
        category: categoria,
        date: data,
        accountId: contaId,
        cardId: cartaoId,
      );
      await carregar();
      CustomToast.successToast('Pronto', 'Ajustado.');
    } catch (e) {
      debugPrint('PendingController: falha ao ajustar — $e');
      CustomToast.errorToast('Erro ao ajustar', e.toString());
    }
  }

  Future<void> descartar(TransactionModel t) async {
    if (t.id == null) return;
    try {
      await _tx.delete(t.id!);
      await carregar();
      CustomToast.successToast('Descartada', 'A movimentação foi removida.');
    } catch (e) {
      debugPrint('PendingController: falha ao descartar — $e');
      CustomToast.errorToast('Erro ao descartar', e.toString());
    }
  }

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

// Cartões e faturas — itens 3 e 4 das Semanas 3-4.
//
// O pagamento de fatura é o ponto sensível: ele sai da conta mas NÃO é
// despesa, porque a despesa já foi contada na data de cada compra. Contar
// de novo dobraria o mês. A regra está em TransactionRepository.payInvoice
// e é provada em supabase/tests/0003_write_rules.sql.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class CardsController extends GetxController {
  final _repo = FinanceRepository();
  final _tx = TransactionRepository();

  final RxList<CardModel> cartoes = <CardModel>[].obs;
  final RxList<CardInvoiceModel> faturas = <CardInvoiceModel>[].obs;
  final RxList<AccountModel> contas = <AccountModel>[].obs;
  final RxList<TransactionModel> movimentosDaFatura = <TransactionModel>[].obs;

  final RxBool carregando = false.obs;
  final RxBool salvando = false.obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final resultados = await Future.wait([
        _repo.cards(),
        _repo.invoices(),
        _repo.accountsWithBalance(),
      ]);
      cartoes.value = resultados[0] as List<CardModel>;
      faturas.value = resultados[1] as List<CardInvoiceModel>;
      contas.value = resultados[2] as List<AccountModel>;
    } catch (e) {
      debugPrint('CardsController: falha ao carregar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível carregar os cartões.');
    } finally {
      carregando.value = false;
    }
  }

  /// Faturas de um cartão, da mais recente para a mais antiga.
  List<CardInvoiceModel> faturasDe(String cardId) =>
      faturas.where((f) => f.cardId == cardId).toList();

  /// A fatura que ainda não foi paga e vence primeiro. É o número que o
  /// cliente quer ver no card do cartão.
  CardInvoiceModel? faturaAtualDe(String cardId) {
    final abertas = faturas
        .where((f) => f.cardId == cardId && f.status != InvoiceStatus.paid)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return abertas.isEmpty ? null : abertas.first;
  }

  Future<void> criarCartao({
    required String nome,
    double? limite,
    required int fechamento,
    required int vencimento,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null || nome.trim().isEmpty) return;

    salvando.value = true;
    try {
      await _repo.createCard(CardModel(
        userId: userId,
        name: nome.trim(),
        creditLimit: limite,
        closingDay: fechamento,
        dueDay: vencimento,
      ));
      await carregar();
      CustomToast.successToast('Pronto', 'Cartão cadastrado.');
    } catch (e) {
      debugPrint('CardsController: falha ao criar cartão — $e');
      CustomToast.errorToast('Erro', 'Não foi possível cadastrar o cartão.');
    } finally {
      salvando.value = false;
    }
  }

  Future<void> abrirFatura(CardInvoiceModel fatura) async {
    if (fatura.id == null) return;
    movimentosDaFatura.clear();
    try {
      movimentosDaFatura.value = await _tx.byInvoice(fatura.id!);
    } catch (e) {
      debugPrint('CardsController: falha ao abrir fatura — $e');
      CustomToast.errorToast('Erro', 'Não foi possível abrir a fatura.');
    }
  }

  Future<bool> pagarFatura({
    required CardInvoiceModel fatura,
    required String contaId,
    required double valor,
  }) async {
    if (valor <= 0) {
      CustomToast.errorToast('Não deu', 'O valor precisa ser maior que zero.');
      return false;
    }
    salvando.value = true;
    try {
      await _tx.payInvoice(
        invoice: fatura,
        fromAccountId: contaId,
        amount: valor,
      );
      await carregar();
      CustomToast.successToast('Pronto', 'Fatura paga.');
      return true;
    } on StateError catch (e) {
      // O banco barrou: a fatura já estava quitada. Recarrega para a tela
      // parar de oferecer o pagamento.
      await carregar();
      CustomToast.errorToast('Não deu', e.message);
      return false;
    } catch (e) {
      debugPrint('CardsController: falha ao pagar fatura — $e');
      CustomToast.errorToast('Erro', 'Não foi possível registrar o pagamento.');
      return false;
    } finally {
      salvando.value = false;
    }
  }
}

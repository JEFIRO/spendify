// Contas do cliente — item 1 das Semanas 3-4.
//
// O saldo nunca é somado aqui: vem pronto da view account_balances, que o
// deriva do ledger. É o que impede o número da tela de divergir do extrato.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class AccountsController extends GetxController {
  final _repo = FinanceRepository();

  final RxList<AccountModel> contas = <AccountModel>[].obs;
  final RxBool carregando = false.obs;
  final RxBool salvando = false.obs;

  double get saldoTotal =>
      contas.fold<double>(0, (soma, c) => soma + (c.balance ?? 0));

  /// Como a view respondeu, e de quando é.
  var _lidas = const <AccountModel>[];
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
    contas.assignAll(_lidas.map((c) => c.comSaldo(mudancas)));
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final (lidas, em) = await datado(_repo.accountsWithBalance);
      _lidas = lidas;
      _lidoEm = em;
      _refazer();
    } catch (e) {
      debugPrint('AccountsController: falha ao carregar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível carregar as contas.');
    } finally {
      carregando.value = false;
    }
  }

  Future<void> criar({
    required String nome,
    required AccountKind tipo,
    required double saldoInicial,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null || nome.trim().isEmpty) return;

    salvando.value = true;
    try {
      await _repo.createAccount(AccountModel(
        userId: userId,
        name: nome.trim(),
        kind: tipo,
        initialBalance: saldoInicial,
      ));
      await carregar();
      CustomToast.successToast('Pronto', 'Conta criada.');
    } catch (e) {
      debugPrint('AccountsController: falha ao criar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível criar a conta.');
    } finally {
      salvando.value = false;
    }
  }

  /// Arquiva em vez de apagar. As movimentações continuam apontando para a
  /// conta, então apagá-la deixaria o extrato sem origem — e o saldo
  /// histórico sem explicação.
  Future<void> arquivar(AccountModel conta) async {
    if (conta.id == null) return;
    try {
      await _repo.archiveAccount(conta.id!);
      await carregar();
      CustomToast.successToast('Pronto', '${conta.name} foi arquivada.');
    } catch (e) {
      debugPrint('AccountsController: falha ao arquivar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível arquivar.');
    }
  }
}

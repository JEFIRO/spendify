// Dívidas e recorrências — o que já está comprometido antes do mês começar.
//
// As duas andam juntas na cabeça do cliente: é o dinheiro que vai sair de
// qualquer jeito. Por isso um controller só, com o total comprometido por
// mês, que é o número que o diagnóstico precisa.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class CommitmentsController extends GetxController {
  final _repo = FinanceRepository();
  final _tx = TransactionRepository();

  final RxList<DebtModel> dividas = <DebtModel>[].obs;
  final RxList<RecurrenceModel> recorrencias = <RecurrenceModel>[].obs;
  final RxList<AccountModel> contas = <AccountModel>[].obs;

  final RxBool carregando = false.obs;
  final RxBool salvando = false.obs;

  /// Quanto ainda se deve, somado.
  double get totalDevido =>
      dividas.fold<double>(0, (s, d) => s + d.remainingAmount);

  /// Quanto sai por mês em parcelas de dívida.
  double get parcelasPorMes => dividas.fold<double>(
      0, (s, d) => s + (d.installmentAmount ?? 0));

  /// Saídas fixas por mês, sem contar dívida.
  double get recorrentesPorMes => recorrencias
      .where((r) => r.active && r.type == 'expense')
      .fold<double>(0, (s, r) => s + r.amount);

  /// Entradas fixas por mês.
  double get entradasPorMes => recorrencias
      .where((r) => r.active && r.type == 'income')
      .fold<double>(0, (s, r) => s + r.amount);

  /// O que já está comprometido antes de o mês começar.
  double get comprometidoPorMes => parcelasPorMes + recorrentesPorMes;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final r = await Future.wait([
        _repo.debts(onlyActive: false),
        _repo.recurrences(onlyActive: false),
        _repo.accountsWithBalance(),
      ]);
      dividas.value = r[0] as List<DebtModel>;
      recorrencias.value = r[1] as List<RecurrenceModel>;
      contas.value = r[2] as List<AccountModel>;
    } catch (e) {
      debugPrint('CommitmentsController: falha ao carregar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível carregar.');
    } finally {
      carregando.value = false;
    }
  }

  // ── dívidas ───────────────────────────────────────────────────────────

  Future<void> criarDivida({
    required String nome,
    required String credor,
    required double total,
    double? parcela,
    int? parcelas,
    double? juros,
    int? diaDoVencimento,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null || nome.trim().isEmpty) return;

    salvando.value = true;
    try {
      await _repo.createDebt(DebtModel(
        userId: userId,
        name: nome.trim(),
        creditor: credor.trim().isEmpty ? nome.trim() : credor.trim(),
        originalAmount: total,
        // Uma dívida cadastrada no diagnóstico começa devendo tudo: o que
        // já foi pago antes do app não está registrado em lugar nenhum.
        remainingAmount: total,
        installmentAmount: parcela,
        installmentsTotal: parcelas,
        interestRate: juros,
        dueDay: diaDoVencimento,
        startedOn: DateTime.now(),
      ));
      await carregar();
      CustomToast.successToast('Pronto', 'Dívida cadastrada.');
    } catch (e) {
      debugPrint('CommitmentsController: falha ao criar dívida — $e');
      CustomToast.errorToast('Erro', 'Não foi possível cadastrar.');
    } finally {
      salvando.value = false;
    }
  }

  Future<bool> pagarParcela({
    required DebtModel divida,
    required String contaId,
    required double valor,
  }) async {
    salvando.value = true;
    try {
      await _tx.payDebtInstallment(
        debt: divida,
        fromAccountId: contaId,
        amount: valor,
      );
      await carregar();
      CustomToast.successToast('Pronto', 'Parcela registrada.');
      return true;
    } on ArgumentError catch (e) {
      CustomToast.errorToast('Não deu', e.message.toString());
      return false;
    } catch (e) {
      // Mostra o erro real na tela. Rodando pelo Android Studio o debugPrint
      // não chega no logcat, então um toast genérico aqui deixa quem está
      // testando sem informação nenhuma.
      debugPrint('CommitmentsController: falha ao pagar parcela — $e');
      CustomToast.errorToast('Erro ao registrar', e.toString());
      return false;
    } finally {
      salvando.value = false;
    }
  }

  // ── recorrências ──────────────────────────────────────────────────────

  Future<void> criarRecorrencia({
    required String descricao,
    required double valor,
    required String tipo,
    required String categoria,
    required int diaDoMes,
    String? contaId,
  }) async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null || descricao.trim().isEmpty) return;

    salvando.value = true;
    try {
      await _repo.createRecurrence(RecurrenceModel(
        userId: userId,
        description: descricao.trim(),
        amount: valor,
        type: tipo,
        category: categoria,
        dayOfMonth: diaDoMes,
        accountId: contaId,
        startDate: DateTime.now(),
      ));
      await carregar();
      CustomToast.successToast('Pronto', 'Recorrência cadastrada.');
    } catch (e) {
      debugPrint('CommitmentsController: falha ao criar recorrência — $e');
      CustomToast.errorToast('Erro', 'Não foi possível cadastrar.');
    } finally {
      salvando.value = false;
    }
  }

  /// Pausar em vez de apagar: a recorrência que parou de valer ainda
  /// explica os lançamentos que ela gerou no passado.
  Future<void> alternarAtiva(RecurrenceModel r) async {
    if (r.id == null) return;
    void mostrar(RecurrenceModel como) {
      final i = recorrencias.indexWhere((x) => x.id == r.id);
      if (i >= 0) recorrencias[i] = como;
    }

    mostrar(RecurrenceModel.fromJson(
        {...r.toInsert(), 'id': r.id, 'active': !r.active}));
    try {
      await _repo.setRecurrenceActive(r.id!, !r.active);
    } catch (e) {
      debugPrint('CommitmentsController: falha ao pausar — $e');
      mostrar(r);
      CustomToast.errorToast('Erro', 'Não foi possível alterar.');
    }
  }

  /// Lança a recorrência no mês atual, como pendente. O PRD exige que o
  /// cliente confirme antes de a movimentação valer.
  void lancarNoMes(BuildContext context, RecurrenceModel r) => mudarNaHora(
        context,
        'salvar',
        [
          LinhaMudada(depois: _tx.ocorrenciaDe(r, DateTime.now()).toLinha()),
        ],
        feito: 'Lançada como pendente, esperando sua confirmação',
        falhou: 'Não foi possível lançar.',
      );
}

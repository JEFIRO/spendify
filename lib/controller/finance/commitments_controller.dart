// Dívidas e recorrências — o que já está comprometido antes do mês começar.
//
// As duas andam juntas na cabeça do cliente: é o dinheiro que vai sair de
// qualquer jeito. Por isso um controller só, com o total comprometido por
// mês, que é o número que o diagnóstico precisa.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class CommitmentsController extends GetxController with LeDoBanco {
  final _repo = FinanceRepository();
  final _tx = TransactionRepository();

  final RxList<DebtModel> dividas = <DebtModel>[].obs;
  final RxList<RecurrenceModel> recorrencias = <RecurrenceModel>[].obs;
  final RxList<AccountModel> contas = <AccountModel>[].obs;

  @override
  final RxBool carregando = false.obs;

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

  @override
  Future<Mostrar> ler() async {
    final (dividas, recorrencias, contas) = await (
      _repo.debts(onlyActive: false),
      _repo.recurrences(onlyActive: false),
      _repo.accountsWithBalance(),
    ).wait;
    return () {
      this.dividas.assignAll(dividas);
      this.recorrencias.assignAll(recorrencias);
      this.contas.assignAll(contas);
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não foi possível carregar.');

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

    final nova = DebtModel(
      id: const Uuid().v4(),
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
    );
    await mudar(
      dividas,
      (atual) => [nova, ...atual],
      gravar: () => _repo.createDebt(nova),
      falhou: 'Não foi possível cadastrar a dívida.',
      deu: () => CustomToast.successToast('Pronto', 'Dívida cadastrada.'),
    );
  }

  Future<bool> pagarParcela({
    required DebtModel divida,
    required String contaId,
    required double valor,
  }) async {
    if (valor <= 0) {
      CustomToast.errorToast(
          'Não deu', 'O valor da parcela precisa ser maior que zero.');
      return false;
    }
    final id = const Uuid().v4();
    return mudar(
      dividas,
      (atual) => [
        for (final d in atual) d.id == divida.id ? d.comParcelaPaga(valor) : d,
      ],
      gravar: () => _tx.payDebtInstallment(
        id: id,
        debt: divida,
        fromAccountId: contaId,
        amount: valor,
      ),
      falhou: 'Não foi possível registrar a parcela.',
      deu: () => CustomToast.successToast('Pronto', 'Parcela registrada.'),
    );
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

    final nova = RecurrenceModel(
      id: const Uuid().v4(),
      userId: userId,
      description: descricao.trim(),
      amount: valor,
      type: tipo,
      category: categoria,
      dayOfMonth: diaDoMes,
      accountId: contaId,
      startDate: DateTime.now(),
    );
    await mudar(
      recorrencias,
      // Na ordem em que o banco devolve.
      (atual) => [...atual, nova]
        ..sort((a, b) => b.dayOfMonth.compareTo(a.dayOfMonth)),
      gravar: () => _repo.createRecurrence(nova),
      falhou: 'Não foi possível cadastrar a conta fixa.',
      deu: () => CustomToast.successToast('Pronto', 'Recorrência cadastrada.'),
    );
  }

  /// Pausar em vez de apagar: a recorrência que parou de valer ainda
  /// explica os lançamentos que ela gerou no passado.
  Future<void> alternarAtiva(RecurrenceModel r) async {
    if (r.id == null) return;
    final outra = RecurrenceModel.fromJson(
        {...r.toInsert(), 'id': r.id, 'active': !r.active});
    await mudar(
      recorrencias,
      (atual) => [for (final x in atual) x.id == r.id ? outra : x],
      gravar: () => _repo.setRecurrenceActive(r.id!, !r.active),
      falhou: 'Não foi possível alterar a conta fixa.',
    );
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

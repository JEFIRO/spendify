// Wizard de diagnóstico financeiro inicial — item 7 das Semanas 1-2.
//
// O onboarding cobre ocupação, orçamento e categorias. Este wizard cobre o
// resto do que o PRD pede: renda, contas, cartões, dívidas, recorrências e
// objetivo. Os campos de renda e a marca de conclusão vivem em
// supabase/migrations/0009_diagnosis.sql.
//
// Tudo é guardado como rascunho local e gravado de uma vez só no fim. Assim
// quem desiste no meio não deixa meia dúzia de contas órfãs no banco.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/widgets/bottom_navigation.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class ContaRascunho {
  String nome;
  AccountKind tipo;
  double saldo;
  ContaRascunho({required this.nome, this.tipo = AccountKind.checking, this.saldo = 0});
}

class CartaoRascunho {
  String nome;
  double? limite;
  int fechamento;
  int vencimento;
  CartaoRascunho({
    required this.nome,
    this.limite,
    this.fechamento = 1,
    this.vencimento = 10,
  });
}

class DividaRascunho {
  String nome;
  String credor;
  double restante;
  double? parcela;
  int? parcelas;
  DividaRascunho({
    required this.nome,
    this.credor = '',
    this.restante = 0,
    this.parcela,
    this.parcelas,
  });
}

class RecorrenciaRascunho {
  String descricao;
  double valor;
  String tipo; // 'expense' | 'income'
  String categoria;
  int dia;
  RecorrenciaRascunho({
    required this.descricao,
    required this.valor,
    this.tipo = 'expense',
    this.categoria = 'Contas',
    this.dia = 5,
  });
}

class DiagnosisController extends GetxController {
  final PageController pageController = PageController();
  final _repo = FinanceRepository();

  final RxInt currentStep = 0.obs;
  static const int totalSteps = 6;

  // ── Passo 1 — renda ────────────────────────────────────────────────────
  /// 'fixed', 'variable' ou 'mixed'.
  final RxString tipoRenda = 'fixed'.obs;
  final TextEditingController rendaFixaController = TextEditingController();
  final TextEditingController rendaVariavelController = TextEditingController();

  // ── Passos 2 a 5 — rascunhos ───────────────────────────────────────────
  final RxList<ContaRascunho> contas = <ContaRascunho>[].obs;
  final RxList<CartaoRascunho> cartoes = <CartaoRascunho>[].obs;
  final RxList<DividaRascunho> dividas = <DividaRascunho>[].obs;
  final RxList<RecorrenciaRascunho> recorrencias = <RecorrenciaRascunho>[].obs;

  // ── Passo 6 — objetivo ─────────────────────────────────────────────────
  final TextEditingController objetivoNomeController = TextEditingController();
  final TextEditingController objetivoValorController = TextEditingController();
  final Rxn<DateTime> objetivoData = Rxn<DateTime>();

  final RxBool isSaving = false.obs;

  /// O id de cada rascunho, o mesmo em toda tentativa: se uma falhar no meio,
  /// salvar de novo não cadastra outra vez o que já entrou.
  final _ids = Expando<String>();
  String _idDe(Object rascunho) => _ids[rascunho] ??= const Uuid().v4();

  @override
  void onClose() {
    pageController.dispose();
    rendaFixaController.dispose();
    rendaVariavelController.dispose();
    objetivoNomeController.dispose();
    objetivoValorController.dispose();
    super.onClose();
  }

  /// Aceita "3.500,00" e "3500.00" — o teclado do cliente não é previsível.
  static double parseValor(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return 0;
    final ultimaVirgula = s.lastIndexOf(',');
    final ultimoPonto = s.lastIndexOf('.');
    if (ultimaVirgula > ultimoPonto) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else if (ultimoPonto > ultimaVirgula) {
      s = s.replaceAll(',', '');
    }
    return double.tryParse(s) ?? 0;
  }

  double get rendaFixa => parseValor(rendaFixaController.text);
  double get rendaVariavel => parseValor(rendaVariavelController.text);

  /// Espelha a constraint user_profiles_income_coerente_check. Sem isso o
  /// banco recusaria o upsert no fim do wizard e o cliente veria um erro
  /// genérico depois de preencher seis telas.
  bool get rendaValida {
    switch (tipoRenda.value) {
      case 'fixed':
        return rendaFixa > 0;
      case 'variable':
        return rendaVariavel > 0;
      default:
        return rendaFixa + rendaVariavel > 0;
    }
  }

  void selecionarTipoRenda(String t) => tipoRenda.value = t;

  void adicionarConta(ContaRascunho c) => contas.add(c);
  void removerConta(int i) => contas.removeAt(i);
  void adicionarCartao(CartaoRascunho c) => cartoes.add(c);
  void removerCartao(int i) => cartoes.removeAt(i);
  void adicionarDivida(DividaRascunho d) => dividas.add(d);
  void removerDivida(int i) => dividas.removeAt(i);
  void adicionarRecorrencia(RecorrenciaRascunho r) => recorrencias.add(r);
  void removerRecorrencia(int i) => recorrencias.removeAt(i);

  void nextStep() {
    if (currentStep.value == 0 && !rendaValida) {
      CustomToast.errorToast('Falta a renda', 'Informe pelo menos um valor de renda.');
      return;
    }
    if (currentStep.value < totalSteps - 1) {
      currentStep.value++;
      pageController.animateToPage(
        currentStep.value,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      salvar();
    }
  }

  void previousStep() {
    if (currentStep.value == 0) return;
    currentStep.value--;
    pageController.animateToPage(
      currentStep.value,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  /// Sai sem marcar o diagnóstico como concluído, de propósito: assim o app
  /// pode voltar a oferecê-lo depois, em vez de dar o cliente por diagnosticado.
  void pular() => Get.offAll(() => const BottomNav());

  Future<void> salvar() => audited('salvar_diagnostico', () async {
    if (!rendaValida) {
      currentStep.value = 0;
      pageController.jumpToPage(0);
      CustomToast.errorToast('Falta a renda', 'Informe pelo menos um valor de renda.');
      return;
    }

    isSaving.value = true;
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) {
        Get.offAllNamed(Routes.LOGIN);
        return;
      }

      final nomeObjetivo = objetivoNomeController.text.trim();
      final valorObjetivo = parseValor(objetivoValorController.text);

      // Nada aqui depende do que outro gravou: sai tudo de uma vez.
      await Future.wait([
        supabaseC.from('user_profiles').upsert({
          'user_id': userId,
          'income_kind': tipoRenda.value,
          'income_fixed': rendaFixa,
          'income_variable': rendaVariavel,
          'diagnosis_complete': true,
          'diagnosis_completed_at': DateTime.now().toIso8601String(),
        }),
        for (final c in contas)
          _repo.createAccount(AccountModel(
            id: _idDe(c),
            userId: userId,
            name: c.nome,
            kind: c.tipo,
            initialBalance: c.saldo,
          )),
        for (final c in cartoes)
          _repo.createCard(CardModel(
            id: _idDe(c),
            userId: userId,
            name: c.nome,
            creditLimit: c.limite,
            closingDay: c.fechamento,
            dueDay: c.vencimento,
          )),
        for (final d in dividas)
          _repo.createDebt(DebtModel(
            id: _idDe(d),
            userId: userId,
            name: d.nome,
            creditor: d.credor,
            originalAmount: d.restante,
            remainingAmount: d.restante,
            installmentAmount: d.parcela,
            installmentsTotal: d.parcelas,
          )),
        for (final r in recorrencias)
          _repo.createRecurrence(RecurrenceModel(
            id: _idDe(r),
            userId: userId,
            description: r.descricao,
            amount: r.valor,
            type: r.tipo,
            category: r.categoria,
            dayOfMonth: r.dia,
            startDate: DateTime.now(),
          )),
        if (nomeObjetivo.isNotEmpty && valorObjetivo > 0)
          supabaseC.from('savings_goals').upsert({
            'id': _idDe(objetivoData),
            'user_id': userId,
            'name': nomeObjetivo,
            'target_amount': valorObjetivo,
            'target_date': objetivoData.value?.toIso8601String(),
          }, ignoreDuplicates: true),
      ]);

      Get.offAll(() => const BottomNav());
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('Diagnóstico: falha ao salvar — $e');
      CustomToast.errorToast('Erro', 'Não foi possível salvar o diagnóstico.');
    } finally {
      isSaving.value = false;
    }
  });
}

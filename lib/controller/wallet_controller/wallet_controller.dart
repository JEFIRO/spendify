import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/fila_de_operacoes.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class TransactionController extends GetxController {
  final amountController = TextEditingController();
  var selectedCategory = ''.obs;
  final titleController = TextEditingController();
  final selectedType = 'income'.obs;
  var selectedDate = DateTime.now().toIso8601String().obs;
  final homeC = Get.find<HomeController>();

  // ── forma de pagamento ─────────────────────────────────────────────────
  // Sem isso a movimentação nasce solta: não entra em saldo de conta
  // nenhuma e nunca cai em fatura. É o que liga a tela ao ledger.
  final _finance = FinanceRepository();
  final _txRepo = TransactionRepository();

  final RxList<AccountModel> contas = <AccountModel>[].obs;
  final RxList<CardModel> cartoes = <CardModel>[].obs;

  /// null = conta (débito/dinheiro). Preenchido = compra no crédito.
  final Rxn<String> cartaoEscolhido = Rxn<String>();
  /// Em quantas vezes. 1 = à vista. Só vale no crédito: parcelar no débito
  /// não existe — o dinheiro sai todo de uma vez.
  final RxInt parcelas = 1.obs;
  final Rxn<String> contaEscolhida = Rxn<String>();

  bool get noCredito => cartaoEscolhido.value != null;

  Future<void> carregarFormasDePagamento() async {
    try {
      final r = await Future.wait([
        _finance.accountsWithBalance(),
        _finance.cards(),
      ]);
      contas.value = r[0] as List<AccountModel>;
      cartoes.value = r[1] as List<CardModel>;
      // A primeira conta vira o padrão: é o caso comum, e evita que o
      // cliente precise escolher algo em todo lançamento.
      if (contaEscolhida.value == null && contas.isNotEmpty) {
        contaEscolhida.value = contas.first.id;
      }
    } catch (e) {
      debugPrint('TransactionController: formas de pagamento — $e');
    }
  }

  void escolherConta(String? id) {
    contaEscolhida.value = id;
    cartaoEscolhido.value = null;
    parcelas.value = 1;
  }

  void escolherCartao(String id) {
    cartaoEscolhido.value = id;
  }

  @override
  void dispose() {
    super.dispose();
    amountController.dispose();
    titleController.dispose();
  }

  /// Salva o que está no formulário. O lançamento entra nas telas, a folha
  /// fecha, e a gravação corre por trás (acao_imediata.dart).
  void addResource() {
    if (amountController.text.isEmpty) {
      CustomToast.errorToast('Erro', 'Informe o valor');
      return;
    }
    if (titleController.text.isEmpty) {
      CustomToast.errorToast('Erro', 'Informe uma descrição');
      return;
    }
    if (selectedCategory.value.isEmpty) {
      CustomToast.errorToast('Erro', 'Escolha uma categoria');
      return;
    }
    final amount = double.tryParse(amountController.text);
    if (amount == null) {
      CustomToast.errorToast('Erro', 'Informe um valor válido');
      return;
    }
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null) {
      CustomToast.errorToast('Erro', 'Você não está conectado');
      return;
    }

    final tipo = selectedType.value;
    final categoria = selectedCategory.value;
    final data = DateTime.parse(selectedDate.value);

    // Compra no crédito segue pelo repositório, que resolve em qual
    // fatura ela cai pela regra de fechamento do cartão. Despesa no
    // crédito NÃO sai da conta agora — sai quando a fatura for paga.
    final cartaoId = tipo == 'expense' ? cartaoEscolhido.value : null;
    final cartao = cartoes.firstWhereOrNull((c) => c.id == cartaoId);
    if (cartaoId != null && cartao == null) {
      CustomToast.errorToast('Erro', 'Cartão não encontrado.');
      return;
    }

    // Parcelado: cada parcela cai na fatura do seu próprio mês, e o rateio dos
    // centavos é do modelo.
    final compra = cartao == null || parcelas.value < 2
        ? null
        : InstallmentPurchaseModel(
            id: const Uuid().v4(),
            userId: userId,
            description: titleController.text,
            totalAmount: amount,
            installments: parcelas.value,
            firstDueDate: data,
            category: categoria,
            cardId: cartao.id,
            purchasedOn: data,
          );
    final novos = compra != null
        ? _txRepo.parcelasDe(compra)
        : [
            TransactionModel(
              id: const Uuid().v4(),
              userId: userId,
              amount: amount,
              description: titleController.text,
              type: tipo,
              category: categoria,
              date: data,
              cardId: cartao?.id,
              // Sem account_id a movimentação não move saldo nenhum.
              accountId: cartao == null ? contaEscolhida.value : null,
              paymentMethod: cartao != null
                  ? 'credit'
                  : (contaEscolhida.value == null ? null : 'debit'),
              source: cartao == null ? null : 'manual',
            ),
          ];
    final linhas = [for (final t in novos) LinhaMudada(depois: t.toLinha())];

    agirNaHora(
      Get.context!,
      operacao: Operacao(
        'salvar',
        linhas: linhas,
        gravar: () async {
          final ficaram = compra == null
              ? await _txRepo.gravar(linhas)
              : await _txRepo.gravarParcelada(compra, novos, cartao: cartao);
          _depoisDeLancar(tipo, categoria, amount);
          return ficaram;
        },
      ),
      feito: 'Lançamento salvo',
      falhou: 'Não foi possível salvar o lançamento',
      desfazer: () => Operacao(
        'desfazer',
        linhas: [for (final l in linhas) l.inversa],
        gravar: () async {
          if (compra != null) {
            await _txRepo.deleteInstallmentPurchase(compra.id!);
            return null;
          }
          return _txRepo.gravar([for (final l in linhas) l.inversa]);
        },
      ),
    );

    resetForm();
    selectedType.value = 'income'; // Reset to default
    Get.back();
  }

  /// Os avisos que saem de um lançamento novo, depois que ele está gravado.
  void _depoisDeLancar(String tipo, String categoria, double amount) {
    homeC.atualizarAvisos();

    // Check spending goals if this was an expense
    if (tipo == 'expense') {
      final goalsC = Get.find<GoalsController>();
      goalsC.checkAndAlert(amount);

      // Check monthly budget threshold crossings
      final budget = homeC.monthlyBudget.value;
      if (budget > 0) {
        final now = DateTime.now();
        final monthStart = DateTime(now.year, now.month, 1);
        final monthSpent = homeC.allTransactions.where((t) {
          final d = DateTime.tryParse(t['date'] ?? '');
          return d != null && !d.isBefore(monthStart) && t['type'] == 'expense';
        }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        final prevSpent = monthSpent - amount;
        final sym = homeC.currencySymbol.value;

        if (prevSpent / budget < 1.0 && monthSpent / budget >= 1.0) {
          NotificationService.showBudgetAlert(
            title: 'Orçamento do mês estourado!',
            body:
                'Você passou do orçamento do mês, de $sym${budget.toStringAsFixed(0)}.',
          );
        } else if (prevSpent / budget < 0.8 && monthSpent / budget >= 0.8) {
          NotificationService.showBudgetAlert(
            title: '80% do orçamento do mês já foi',
            body:
                'Restam $sym${(budget - monthSpent).toStringAsFixed(0)} até o fim do mês.',
          );
        }
      }
    }

    // Reset log reminder — fires in 3 days if no new transaction is logged
    NotificationService.rescheduleLogReminder();

    // Spend spike detection
    _checkSpendSpike(tipo, categoria);

    // Under-budget milestone (last 2 days of month)
    _checkUnderBudgetMilestone();
  }

  void resetForm() {
    amountController.clear();
    titleController.clear();
    selectedCategory.value = '';
    selectedDate.value = DateTime.now().toIso8601String();
  }

  /// A linha inteira de um lançamento. As listas destas telas só trazem o que
  /// mostram, e o "Desfazer" devolve ao banco tudo que a linha tinha.
  ///
  /// Quem vai excluir ou corrigir pede antes de precisar: de um mês que não está
  /// em memória, ela vem do banco.
  Future<Linha?> linhaInteira(String id) async {
    if (Get.isRegistered<SelectedMonthController>()) {
      final doMes = Get.find<SelectedMonthController>().linhaDe(id);
      if (doMes != null) return doMes;
    }
    try {
      final (lida, em) =
          await datado(() => _txRepo.byId(Mudancas.instancia.idNoServidor(id)));
      return lida == null
          ? null
          : seguir(lida.toLinha(), Mudancas.instancia.depoisDe(em));
    } catch (e) {
      debugPrint('TransactionController: a linha não veio — $e');
      return null;
    }
  }

  Future<void> deleteTransaction(Future<Linha?> linha) async {
    final antes = await linha;
    if (antes == null) {
      CustomToast.errorToast('Erro', 'Não foi possível excluir o lançamento');
      return;
    }
    mudarNaHora(
      Get.context!,
      'excluir',
      [LinhaMudada(antes: antes)],
      feito: 'Lançamento excluído',
      falhou: 'Não foi possível excluir o lançamento',
    );
  }

  Future<void> updateTransaction(Future<Linha?> linha) async {
    final campos = {
      'amount': double.tryParse(amountController.text) ?? 0.0,
      'description': titleController.text,
      'category': selectedCategory.value,
      'type': selectedType.value,
      'date': diaNoBanco(DateTime.parse(selectedDate.value)),
    };
    final antes = await linha;
    if (antes == null) {
      CustomToast.errorToast('Erro', 'Não foi possível atualizar o lançamento');
      return;
    }
    mudarNaHora(
      Get.context!,
      'corrigir',
      [LinhaMudada(antes: antes, depois: corrigida(antes, campos))],
      feito: 'Lançamento atualizado',
      falhou: 'Não foi possível atualizar o lançamento',
    );
    Get.back(result: true);
  }

  void _checkSpendSpike(String txType, String category) {
    if (txType != 'expense') return;
    try {
      final txs = homeC.allTransactions;
      final sym = homeC.currencySymbol.value;
      if (category.isEmpty) return;

      final now = DateTime.now();
      final startOfWeek = DateTime(now.year, now.month, now.day - now.weekday + 1);

      double thisWeek = txs.where((t) {
        final d = t['parsedDate'] as DateTime?;
        return d != null &&
            !d.isBefore(startOfWeek) &&
            t['type'] == 'expense' &&
            t['category'] == category;
      }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));

      // Average weekly spend in this category over the previous 4 weeks
      double totalPast4 = 0;
      for (int w = 1; w <= 4; w++) {
        final wStart = startOfWeek.subtract(Duration(days: 7 * w));
        final wEnd = startOfWeek.subtract(Duration(days: 7 * (w - 1)));
        totalPast4 += txs.where((t) {
          final d = t['parsedDate'] as DateTime?;
          return d != null &&
              !d.isBefore(wStart) &&
              d.isBefore(wEnd) &&
              t['type'] == 'expense' &&
              t['category'] == category;
        }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));
      }
      final avg = totalPast4 / 4;

      // Alert only when average is meaningful and this week is 50%+ above it
      if (avg > 100 && thisWeek > avg * 1.5) {
        NotificationService.showSpendSpike(
          category: category,
          thisWeek: thisWeek,
          avgWeek: avg,
          sym: sym,
        );
      }
    } catch (e) {
      debugPrint('_checkSpendSpike error: $e');
    }
  }

  void _checkUnderBudgetMilestone() {
    try {
      final budget = homeC.monthlyBudget.value;
      if (budget <= 0) return;

      final now = DateTime.now();
      final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      if (now.day < daysInMonth - 1) return; // Only last 2 days of month

      final monthStart = DateTime(now.year, now.month, 1);
      final monthSpent = homeC.allTransactions.where((t) {
        final d = t['parsedDate'] as DateTime?;
        return d != null && !d.isBefore(monthStart) && t['type'] == 'expense';
      }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));

      if (monthSpent >= budget) return;

      final sym = homeC.currencySymbol.value;
      final saved = budget - monthSpent;
      NotificationService.showMilestone(
        'Dentro do orçamento! 🎉',
        'Você ficou $sym${saved.toStringAsFixed(0)} abaixo do orçamento. Mandou bem!',
      );
    } catch (e) {
      debugPrint('_checkUnderBudgetMilestone error: $e');
    }
  }
}

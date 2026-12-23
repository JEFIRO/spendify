import 'dart:async';

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/services/sair_da_conta.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/livro_do_mes.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/categories_model.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/services/widget_service.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/services/prd_alerts_service.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/privacy_repository.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/config/formatters.dart';

class HomeController extends GetxController with LeDoBanco {
  var userEmail = ''.obs;
  var userName = ''.obs;
  var totalBalance = 0.0.obs;

  /// Quantos lançamentos o cliente tem ao todo. Nulo até a primeira contagem.
  final totalDeLancamentos = RxnInt();
  RxDouble newBalance = RxDouble(0.0);
  var imageUrl = ''.obs;
  var transactions = <Map<String, dynamic>>[].obs;
  var allTransactions =
      <Map<String, dynamic>>[].obs; // All transactions without pagination limit
  var transactionsList = <TransactionModel>[].obs;
  var incomeTransactions = <Map<String, dynamic>>[];
  var expenseTransactions = <Map<String, dynamic>>[];

  var currencySymbol = 'R\$'.obs;
  var monthlyBudget = 0.0.obs;
  var selectedCategories = <String>[].obs;
  var occupation = ''.obs;

  final isLoading = true.obs;
  @override
  RxBool get carregando => isLoading;
  var totalExpense = 0.0.obs;
  var totalIncome = 0.0.obs;
  var selectedFilter = 'weekly'.obs;

  var selectedChip = ''.obs;
  var isSelected = false.obs;
  List<Map<String, dynamic>> chartData = [];

  // pagination variables
  var currentPage = 1;
  var itemsPerPage = 10;

  // Add these variables at the class level if not already present
  var groupedTransactions = <String, List<Map<String, dynamic>>>{}.obs;
  var limit = 10.obs; // Default limit

  // Add this variable
  var selectedYear = DateTime.now().year.obs;

  // Cache computed values
  final _transactionsByYear = <int, List<Map<String, dynamic>>>{};
  final _transactionsByMonth = <String, List<Map<String, dynamic>>>{};
  RxBool isAmountVisible = true.obs;
  var currentPeriodName = ''.obs;
  var previousPeriodName = ''.obs;

  /// O que veio do banco e de quando é. As listas, os totais e o saldo acima
  /// são isto com o que o cliente já mudou na tela por cima.
  var _todosLidos = (const <Linha>[], 0);
  var _saldoLido = (0.0, 0);
  Worker? _mudancas;

  late final _perfil = LeituraDeTela(_lerPerfil);
  late final _saldo = LeituraDeTela(_lerSaldo);
  late final _contagem = LeituraDeTela(_contar);
  Timer? _avisos;

  @override
  void onClose() {
    _mudancas?.dispose();
    _avisos?.cancel();
    _perfil.encerrar();
    _saldo.encerrar();
    _contagem.encerrar();
    clearCache();
    super.onClose();
  }

  @override
  void onInit() {
    super.onInit();
    _mudancas = Mudancas.instancia.aoMudar(_refazer);
    // Os avisos somam o orçamento, o saldo e os lançamentos: esperam os três.
    Future.wait([getProfile(), carregar(), atualizarSaldo()])
        .then((_) {
      if (isClosed) return;
      // Agendar são dezenas de idas ao Android, na mesma linha que desenha a
      // tela. Ninguém espera por isso: fica para depois da abertura.
      _avisos = Timer(const Duration(seconds: 4), atualizarAvisos);
    });
  }

  Future<void> getProfile() => _perfil.rodar();

  /// Uma consulta só para o Início e para "Editar preferências": a segunda tela
  /// abre com a resposta que a primeira já tem.
  static Future<
      Map<String,
          dynamic>?> preferenciasDe(String userId) => supabaseC
      .from('user_profiles')
      .select(
          'currency_symbol, monthly_budget, selected_categories, occupation')
      .eq('user_id', userId)
      .maybeSingle();

  Future<void> _lerPerfil() async {
    try {
      final id = supabaseC.auth.currentUser?.id;
      if (id == null) {
        CustomToast.errorToast("Erro", 'Usuário não encontrado');
        return;
      }
      final (usuario, preferencias) = await (
        supabaseC
            .from('users')
            .select('name, email')
            .eq('id', id)
            .maybeSingle(),
        preferenciasDe(id),
      ).wait;
      if (LeituraDeTela.superada) return;

      if (usuario == null) {
        CustomToast.errorToast("Erro", 'Não foi possível carregar seu perfil');
        return;
      }
      userEmail.value = usuario['email'];
      userName.value = usuario['name'];
      if (preferencias != null) {
        if (preferencias['currency_symbol'] != null) {
          currencySymbol.value = preferencias['currency_symbol'] as String;
        }
        monthlyBudget.value =
            (preferencias['monthly_budget'] as num?)?.toDouble() ?? 0.0;
        selectedCategories.value =
            List<String>.from(preferencias['selected_categories'] ?? []);
        occupation.value = preferencias['occupation'] as String? ?? '';
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('name', usuario['name']);
      await prefs.setString('email', usuario['email']);
    } catch (e) {
      debugPrint('HomeController: falha ao ler o perfil — $e');
      LeituraDeTela.falhou();
    }
  }

  /// A regra mora em sair_da_conta.dart: o painel do profissional precisa
  /// da mesma saída, e lá não há HomeController.
  Future<void> signOut() => sairDaConta();

  Future<void> getTransactions() => carregar();

  /// Todos os lançamentos, só com o que Relatórios, Metas e a busca somam. Quem
  /// abre um deles relê a linha inteira.
  @override
  Future<Mostrar> ler() async {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    final lidos = await datado(() async => _comDataLida(
          await paginado((de, ate) => supabaseC
              .from('transactions')
              .select('id, date, type, amount, category, description')
              .eq('user_id', id)
              .order('date', ascending: false)
              .order('created_at', ascending: false)
              .order('id', ascending: true)
              .range(de, ate)),
        ));
    return () {
      _todosLidos = lidos;
      _mostrarTodos();
    };
  }

  @override
  void aoFalhar(Object erro) => CustomToast.errorToast(
      "Erro", "Não foi possível carregar os lançamentos");

  @override
  void conferir() {
    super.conferir();
    _perfil.conferir();
    _saldo.conferir();
  }

  static List<Linha> _comDataLida(List<Linha> linhas) => [
        for (final l in linhas)
          if (DateTime.tryParse('${l['date']}') case final DateTime data)
            l..['parsedDate'] = data,
      ];

  /// O dia da linha, já lido na carga: os filtros passam por todas.
  static DateTime _dia(Linha l) =>
      l['parsedDate'] as DateTime? ?? DateTime.parse('${l['date']}');

  /// [lidas] com o que mudou depois de [em], da mais nova para a mais antiga.
  static List<Linha> _comMudancas(List<Linha> lidas, int em) {
    final lista = comMudancas(
      lidas,
      Mudancas.instancia.depoisDe(em),
      id: (l) => l['id'] as String?,
      de: (l) => {...l, 'parsedDate': DateTime.parse('${l['date']}')},
      cabe: (_) => true,
    );
    if (!identical(lista, lidas)) {
      mergeSort(lista,
          compare: (a, b) => (b['parsedDate'] as DateTime)
              .compareTo(a['parsedDate'] as DateTime));
    }
    return lista;
  }

  static double _soma(Iterable<Linha> linhas, String tipo) => linhas
      .where((l) => l['type'] == tipo)
      .fold(0, (soma, l) => soma + ((l['amount'] as num?)?.toDouble() ?? 0));

  void _refazer() {
    _mostrarTodos();
    _mostrarSaldo();
  }

  void _mostrarTodos() {
    final (lidos, em) = _todosLidos;
    if (em == 0) return;
    final todos = _comMudancas(lidos, em);
    allTransactions.value = todos;
    totalIncome.value = _soma(todos, 'income');
    totalExpense.value = _soma(todos, 'expense');
    _mostrarPagina();
  }

  void _mostrarPagina() {
    transactions.value = allTransactions.take(limit.value).toList();
    groupedTransactions.value = groupTransactionsByMonth();
    incomeTransactions =
        transactions.where((l) => l['type'] == 'income').toList();
    expenseTransactions =
        transactions.where((l) => l['type'] == 'expense').toList();
  }

  void _mostrarSaldo() {
    final (saldo, em) = _saldoLido;
    if (em == 0) return;
    totalBalance.value =
        saldo + deltaEmConta(Mudancas.instancia.depoisDe(em));
  }

  var filteredTransactions = <Map<String, dynamic>>[].obs;

  // Method to filter transactions based on date
  void filterTransactions(String date) {
    selectedFilter.value = date;

    try {
      // First filter by year
      var yearFiltered = allTransactions.where((transaction) {
        final transDate = _dia(transaction);
        return transDate.year == selectedYear.value;
      }).toList();

      switch (date) {
        case 'weekly':
          // Get current month's data instead of just the week
          final now = DateTime.now();
          final startOfMonth = DateTime(now.year, now.month, 1);
          final endOfMonth = DateTime(now.year, now.month + 1, 0);

          filteredTransactions.value = yearFiltered.where((transaction) {
            final transDate = _dia(transaction);
            return transDate
                    .isAfter(startOfMonth.subtract(const Duration(days: 1))) &&
                transDate.isBefore(endOfMonth.add(const Duration(days: 1)));
          }).toList();
          break;

        case 'monthly':
          // Show all transactions for the selected year
          filteredTransactions.value = yearFiltered;
          break;

        default:
          filteredTransactions.value = yearFiltered;
          break;
      }

      // Sort transactions by date
      filteredTransactions.sort((a, b) => _dia(b).compareTo(_dia(a)));
    } catch (e) {
      debugPrint('Error filtering transactions: $e');
      filteredTransactions.value = [];
    }
  }

  // Clear cache when transactions are updated
  void clearCache() {
    _transactionsByYear.clear();
    _transactionsByMonth.clear();
  }

  var filteredTransactionsByCategoryList = <Map<String, dynamic>>[].obs;

  // Method to filter transactions based on category
  void filterTransactionsByCategory(String category) {
    isSelected.value = true;
    selectedChip.value = category;
    filteredTransactionsByCategoryList.assignAll(transactions
        .where((transaction) => transaction['category'] == category)
        .toList());
  }

  // Method to get the start of the current week (Monday)
  static DateTime getMondayOfCurrentWeek() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day - now.weekday + 1);
  }

  // Method to format a DateTime object to a specific format
  static String formatDate(DateTime dateTime, String format) {
    final formatter = DateFormat(format, Fmt.locale);
    return formatter.format(dateTime);
  }

  // Function to parse and format date time string
  String formatDateTime(String dateTimeString) {
    final dateTime =
        DateTime.parse(dateTimeString); // Parse the date time string
    return Fmt.fullDate(dateTime);
  }

  // Function to get the category icon based on the category name
  IconData getCategoryIcon(
      String category, List<CategoriesModel> categoryList) {
    var matchingCategory = categoryList.firstWhere(
      (element) => element.name == category,
      orElse: () =>
          CategoriesModel(name: category, icon: PhosphorIconsLight.tag),
    );

    return matchingCategory.icon;
  }

  // Get category-wise income/expense data
  Map<String, double> calculateTotalsByCategory() {
    Map<String, double> categoryTotals = {};

    for (var transaction in allTransactions) {
      // Filter by selected year
      final date = _dia(transaction);
      if (date.year != selectedYear.value) continue;

      String category = transaction['category'];
      double amount = ((transaction['amount'] as num?)?.toDouble() ?? 0.0);

      if (category.isEmpty) continue;
      categoryTotals[category] = (categoryTotals[category] ?? 0) + amount;
    }

    return categoryTotals;
  }

  Map<String, List<Map<String, dynamic>>> groupTransactionsByMonth() {
    final Map<String, List<Map<String, dynamic>>> monthlyTransactions = {};

    for (var transaction in transactions) {
      final parsedDate = transaction['parsedDate'];
      if (parsedDate != null) {
        String month = Fmt.fullMonthYear(parsedDate);
        monthlyTransactions.putIfAbsent(month, () => []);
        monthlyTransactions[month]!.add(transaction);
      }
    }

    debugPrint('Grouped ${monthlyTransactions.length} months of transactions');
    return monthlyTransactions;
  }

  // Add a method to load more transactions
  void loadMore() {
    limit.value += 10; // Increase limit by 10
    _mostrarPagina();
  }

  // Method to filter transactions by month
  void filterTransactionsByMonth(String monthYear) {
    try {
      final parts = monthYear.split(' ');
      final month = Fmt.parseMonthAbbr(parts[0]);
      final year = int.parse(parts[1]);

      final startOfMonth = DateTime(year, month, 1);
      final endOfMonth = DateTime(year, month + 1, 0);

      filteredTransactions.value = transactions.where((transaction) {
        final transDate = _dia(transaction);
        return transDate
                .isAfter(startOfMonth.subtract(const Duration(days: 1))) &&
            transDate.isBefore(endOfMonth.add(const Duration(days: 1)));
      }).toList();

      // Sort transactions by date
      filteredTransactions.sort((a, b) => _dia(b).compareTo(_dia(a)));
    } catch (e) {
      debugPrint('Error filtering transactions by month: $e');
      filteredTransactions.value = [];
    }
  }

  /// Relê o saldo consolidado da view user_balances.
  ///
  /// Antes isso era o campo users.balance, somado a cada lançamento. Com
  /// contas, cartões e transferências esse número ficava errado: bastava uma
  /// edição ou exclusão para dessincronizar. Agora é derivado do ledger.
  ///
  /// É o único jeito de mudar `totalBalance` a partir do banco. Receitas menos
  /// despesas não serve: ignora o saldo inicial e as transferências, e soma o
  /// que ainda está pendente.
  ///
  /// Se a leitura falhar, fica o último valor. Zero seria mentira.
  Future<void> atualizarSaldo() => _saldo.rodar();

  Future<void> _lerSaldo() async {
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) return;
      final (row, em) = await datado(() => supabaseC
          .from('user_balances')
          .select('balance')
          .eq('user_id', userId)
          .maybeSingle());
      if (LeituraDeTela.superada) return;
      _saldoLido = (((row?['balance'] as num?) ?? 0).toDouble(), em);
      _mostrarSaldo();
    } catch (e) {
      debugPrint('HomeController: falha ao ler user_balances — $e');
      LeituraDeTela.falhou();
    }
  }

  /// Conta os lançamentos no banco. `transactions` não serve para isso: ela só
  /// tem a página que a home carregou, de 10 em 10.
  Future<void> contarLancamentos() => _contagem.rodar();

  Future<void> _contar() async {
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) return;
      final quantos = await supabaseC
          .from('transactions')
          .count()
          .eq('user_id', userId);
      if (!LeituraDeTela.superada) totalDeLancamentos.value = quantos;
    } catch (e) {
      debugPrint('HomeController: falha ao contar lançamentos — $e');
      LeituraDeTela.falhou();
    }
  }

  Future<void> fetchTotalBalanceData() async {
    await Future.wait([carregar(), atualizarSaldo()]);
    atualizarAvisos();
  }

  /// Leva o que está em memória para o widget do Android e para os avisos
  /// agendados.
  void atualizarAvisos() {
    // Compute this month's spending for the widget
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthSpent = _soma(
        allTransactions.where(
            (t) => !(t['parsedDate'] as DateTime).isBefore(monthStart)),
        'expense');

    WidgetService.update(
      balance: totalBalance.value,
      monthSpent: monthSpent,
      monthlyBudget: monthlyBudget.value,
      currencySymbol: currencySymbol.value,
      userName: userName.value,
    );

    // Fire-and-forget de propósito: agendar aviso não segura a home.
    unawaited(_scheduleSmartNotifications(allTransactions, monthSpent));
  }

  void toggleVisibility() {
    isAmountVisible.value = !isAmountVisible.value;
  }

  Map<String, Map<String, double>> calculateMonthlyTotals() {
    final Map<String, Map<String, double>> monthlyTotals = {};

    for (var transaction in allTransactions) {
      final date = _dia(transaction);
      // Filter by selected year
      if (date.year != selectedYear.value) continue;
      final monthKey = Fmt.monthYear(date);

      if (!monthlyTotals.containsKey(monthKey)) {
        monthlyTotals[monthKey] = {
          'income': 0.0,
          'expense': 0.0,
          'savings': 0.0,
        };
      }

      if (transaction['type'] == 'income') {
        monthlyTotals[monthKey]!['income'] =
            (monthlyTotals[monthKey]!['income'] ?? 0.0) +
                ((transaction['amount'] as num?)?.toDouble() ?? 0.0);
      } else if (transaction['type'] == 'expense') {
        monthlyTotals[monthKey]!['expense'] =
            (monthlyTotals[monthKey]!['expense'] ?? 0.0) +
                ((transaction['amount'] as num?)?.toDouble() ?? 0.0);
      }

      // Calculate savings
      monthlyTotals[monthKey]!['savings'] =
          (monthlyTotals[monthKey]!['income'] ?? 0.0) -
              (monthlyTotals[monthKey]!['expense'] ?? 0.0);
    }

    return monthlyTotals;
  }

// Calculate income percentage change compared to previous period
  double calculateIncomeChange() {
    Map<String, dynamic> currentPeriodIncome = getCurrentPeriodIncome();
    Map<String, dynamic> previousPeriodIncome = getPreviousPeriodIncome();

    double currentIncome = currentPeriodIncome['amount'] ?? 0.0;
    double previousIncome = previousPeriodIncome['amount'] ?? 0.0;

    if (previousIncome == 0) {
      return currentIncome > 0
          ? 100.0
          : 0.0; // If previous was 0 and current is > 0, it's a 100% increase
    }

    return ((currentIncome - previousIncome) / previousIncome) * 100;
  }

  double calculateExpenseChange() {
    Map<String, dynamic> currentPeriodExpense = getCurrentPeriodExpense();
    Map<String, dynamic> previousPeriodExpense = getPreviousPeriodExpense();

    double currentExpense = currentPeriodExpense['amount'] ?? 0.0;
    double previousExpense = previousPeriodExpense['amount'] ?? 0.0;

    if (previousExpense == 0) {
      return currentExpense > 0 ? 100.0 : 0.0;
    }

    return ((currentExpense - previousExpense) / previousExpense) * 100;
  }

  double calculateSavingsChange() {
    Map<String, dynamic> currentPeriodIncome = getCurrentPeriodIncome();
    Map<String, dynamic> previousPeriodIncome = getPreviousPeriodIncome();
    Map<String, dynamic> currentPeriodExpense = getCurrentPeriodExpense();
    Map<String, dynamic> previousPeriodExpense = getPreviousPeriodExpense();

    double currentSavings = (currentPeriodIncome['amount'] ?? 0.0) -
        (currentPeriodExpense['amount'] ?? 0.0);
    double previousSavings = (previousPeriodIncome['amount'] ?? 0.0) -
        (previousPeriodExpense['amount'] ?? 0.0);

    if (previousSavings == 0) {
      return currentSavings > 0 ? 100.0 : 0.0;
    }

    return ((currentSavings - previousSavings) / previousSavings.abs()) * 100;
  }

// Get current period income based on selected filter
// Get current period income based on selected filter
  Map<String, dynamic> getCurrentPeriodIncome() {
    DateTime now = DateTime.now();
    double amount = 0.0; // Ensure amount is a double
    String periodName = '';

    switch (selectedFilter.value) {
      case 'weekly':
        // Current week
        final startOfWeek =
            DateTime(now.year, now.month, now.day - now.weekday + 1);
        final endOfWeek = startOfWeek.add(const Duration(days: 6));
        periodName = 'Esta semana';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'income' &&
              date.isAfter(startOfWeek.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfWeek.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      case 'monthly':
        // Current month
        final startOfMonth = DateTime(now.year, now.month, 1);
        final endOfMonth = DateTime(now.year, now.month + 1, 0);
        periodName = 'Este mês';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'income' &&
              date.isAfter(startOfMonth.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfMonth.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      default:
        // Current year
        final startOfYear = DateTime(now.year, 1, 1);
        final endOfYear = DateTime(now.year, 12, 31);
        periodName = 'Este ano';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'income' &&
              date.isAfter(startOfYear.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfYear.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;
    }

    return {'period': periodName, 'amount': amount};
  }

// Get previous period income based on selected filter
  Map<String, dynamic> getPreviousPeriodIncome() {
    DateTime now = DateTime.now();
    double amount = 0.0;
    String periodName = '';

    switch (selectedFilter.value) {
      case 'weekly':
        final startOfLastWeek =
            DateTime(now.year, now.month, now.day - now.weekday + 1 - 7);
        final endOfLastWeek = startOfLastWeek.add(const Duration(days: 6));
        periodName = 'Semana passada';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'income' &&
              date.isAfter(startOfLastWeek.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfLastWeek.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      case 'monthly':
        final startOfLastMonth = DateTime(now.year, now.month - 1, 1);
        final endOfLastMonth = DateTime(now.year, now.month, 0);
        periodName = 'Mês passado';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'income' &&
              date.isAfter(
                  startOfLastMonth.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfLastMonth.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      default:
        final startOfLastYear = DateTime(now.year - 1, 1, 1);
        final endOfLastYear = DateTime(now.year - 1, 12, 31);
        periodName = 'Ano passado';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'income' &&
              date.isAfter(startOfLastYear.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfLastYear.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;
    }

    return {'period': periodName, 'amount': amount};
  }

// Get current period expense based on selected filter
  Map<String, dynamic> getCurrentPeriodExpense() {
    DateTime now = DateTime.now();
    double amount = 0.0;
    String periodName = '';

    switch (selectedFilter.value) {
      case 'weekly':
        final startOfWeek =
            DateTime(now.year, now.month, now.day - now.weekday + 1);
        final endOfWeek = startOfWeek.add(const Duration(days: 6));
        periodName = 'Esta semana';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'expense' &&
              date.isAfter(startOfWeek.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfWeek.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      case 'monthly':
        final startOfMonth = DateTime(now.year, now.month, 1);
        final endOfMonth = DateTime(now.year, now.month + 1, 0);
        periodName = 'Este mês';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'expense' &&
              date.isAfter(startOfMonth.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfMonth.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      default:
        final startOfYear = DateTime(now.year, 1, 1);
        final endOfYear = DateTime(now.year, 12, 31);
        periodName = 'Este ano';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'expense' &&
              date.isAfter(startOfYear.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfYear.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;
    }

    return {'period': periodName, 'amount': amount};
  }

// Get previous period expense based on selected filter
  Map<String, dynamic> getPreviousPeriodExpense() {
    DateTime now = DateTime.now();
    double amount = 0.0;
    String periodName = '';

    switch (selectedFilter.value) {
      case 'weekly':
        final startOfLastWeek =
            DateTime(now.year, now.month, now.day - now.weekday + 1 - 7);
        final endOfLastWeek = startOfLastWeek.add(const Duration(days: 6));
        periodName = 'Semana passada';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'expense' &&
              date.isAfter(startOfLastWeek.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfLastWeek.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      case 'monthly':
        final startOfLastMonth = DateTime(now.year, now.month - 1, 1);
        final endOfLastMonth = DateTime(now.year, now.month, 0);
        periodName = 'Mês passado';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'expense' &&
              date.isAfter(
                  startOfLastMonth.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfLastMonth.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;

      default:
        final startOfLastYear = DateTime(now.year - 1, 1, 1);
        final endOfLastYear = DateTime(now.year - 1, 12, 31);
        periodName = 'Ano passado';

        amount = allTransactions.where((t) {
          final date = DateTime.parse(t['date']);
          return t['type'] == 'expense' &&
              date.isAfter(startOfLastYear.subtract(const Duration(days: 1))) &&
              date.isBefore(endOfLastYear.add(const Duration(days: 1)));
        }).fold(
            0.0, (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));
        break;
    }

    return {'period': periodName, 'amount': amount};
  }

// Get filtered data for the income vs expense chart
  List<Map<String, dynamic>> getFilteredIncomeExpenseData() {
    switch (selectedFilter.value) {
      case 'weekly':
        return getWeeklyIncomeExpenseData();
      case 'monthly':
        return getMonthlyIncomeExpenseData();
      default:
        return getYearlyIncomeExpenseData();
    }
  }

// Get weekly income/expense data
  List<Map<String, dynamic>> getWeeklyIncomeExpenseData() {
    List<Map<String, dynamic>> result = [];
    final days = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
    final now = DateTime.now();
    final startOfWeek =
        DateTime(now.year, now.month, now.day - now.weekday + 1);

    for (int i = 0; i < 7; i++) {
      final day = startOfWeek.add(Duration(days: i));
      final dayName = days[i];

      // Filter transactions for this day
      final dayTransactions = allTransactions.where((t) {
        final date = DateTime.parse(t['date']);
        return date.year == day.year &&
            date.month == day.month &&
            date.day == day.day;
      }).toList();

      // Calculate income and expense for this day
      double dayIncome = dayTransactions
          .where((t) => t['type'] == 'income')
          .fold(0.0,
              (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));

      double dayExpense = dayTransactions
          .where((t) => t['type'] == 'expense')
          .fold(0.0,
              (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));

      result.add({
        'period': dayName,
        'income': dayIncome,
        'expense': dayExpense,
      });
    }

    return result;
  }

// Get monthly income/expense data
  List<Map<String, dynamic>> getMonthlyIncomeExpenseData() {
    List<Map<String, dynamic>> result = [];
    final months = [
      'Jan',
      'Fev',
      'Mar',
      'Abr',
      'Mai',
      'Jun',
      'Jul',
      'Ago',
      'Set',
      'Out',
      'Nov',
      'Dez'
    ];
    final year = selectedYear.value;

    for (int month = 1; month <= 12; month++) {
      final monthName = months[month - 1];
      final startOfMonth = DateTime(year, month, 1);
      final endOfMonth = DateTime(year, month + 1, 0);

      // Filter transactions for this month
      final monthTransactions = allTransactions.where((t) {
        final date = DateTime.parse(t['date']);
        return date.isAfter(startOfMonth.subtract(const Duration(days: 1))) &&
            date.isBefore(endOfMonth.add(const Duration(days: 1)));
      }).toList();

      // Calculate income and expense for this month
      double monthIncome = monthTransactions
          .where((t) => t['type'] == 'income')
          .fold(0.0,
              (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));

      double monthExpense = monthTransactions
          .where((t) => t['type'] == 'expense')
          .fold(0.0,
              (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));

      result.add({
        'period': monthName,
        'income': monthIncome,
        'expense': monthExpense,
      });
    }

    return result;
  }

// Get yearly income/expense data
  List<Map<String, dynamic>> getYearlyIncomeExpenseData() {
    List<Map<String, dynamic>> result = [];
    final int currentYear = selectedYear.value;

    // Show last 5 years
    for (int i = 0; i < 5; i++) {
      int year = currentYear - i;
      final startOfYear = DateTime(year, 1, 1);
      final endOfYear = DateTime(year, 12, 31);

      // Filter transactions for this year
      final yearTransactions = allTransactions.where((t) {
        final date = DateTime.parse(t['date']);
        return date.isAfter(startOfYear.subtract(const Duration(days: 1))) &&
            date.isBefore(endOfYear.add(const Duration(days: 1)));
      }).toList();

      // Calculate income and expense for this year
      double yearIncome = yearTransactions
          .where((t) => t['type'] == 'income')
          .fold(0.0,
              (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));

      double yearExpense = yearTransactions
          .where((t) => t['type'] == 'expense')
          .fold(0.0,
              (sum, t) => sum + ((t['amount'] as num?)?.toDouble() ?? 0.0));

      result.add({
        'period': year.toString(),
        'income': yearIncome,
        'expense': yearExpense,
      });
    }

    return result;
  }

  Future<void> _scheduleSmartNotifications(
    List<Map<String, dynamic>> txs,
    double thisMonthSpent,
  ) async {
    try {
      final now = DateTime.now();
      final sym = currencySymbol.value;

      // ── Week data ──────────────────────────────────────────────────────────
      final startOfWeek =
          DateTime(now.year, now.month, now.day - now.weekday + 1);
      final startOfLastWeek = startOfWeek.subtract(const Duration(days: 7));

      double thisWeekSpent = txs.where((t) {
        final d = t['parsedDate'] as DateTime?;
        return d != null && !d.isBefore(startOfWeek) && t['type'] == 'expense';
      }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));

      double lastWeekSpent = txs.where((t) {
        final d = t['parsedDate'] as DateTime?;
        return d != null &&
            !d.isBefore(startOfLastWeek) &&
            d.isBefore(startOfWeek) &&
            t['type'] == 'expense';
      }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));

      // Top category this week
      final catWeekSpend = <String, double>{};
      for (final t in txs) {
        final d = t['parsedDate'] as DateTime?;
        if (d == null || d.isBefore(startOfWeek) || t['type'] != 'expense')
          continue;
        final cat = t['category'] as String? ?? '';
        if (cat.isNotEmpty)
          catWeekSpend[cat] = (catWeekSpend[cat] ?? 0) +
              ((t['amount'] as num?)?.toDouble() ?? 0);
      }
      final topWeekCat = catWeekSpend.isNotEmpty
          ? catWeekSpend.entries.reduce((a, b) => a.value > b.value ? a : b).key
          : '';

      // ── Month data ─────────────────────────────────────────────────────────
      final monthStart = DateTime(now.year, now.month, 1);

      double thisMonthIncome = txs.where((t) {
        final d = t['parsedDate'] as DateTime?;
        return d != null && !d.isBefore(monthStart) && t['type'] == 'income';
      }).fold(0.0, (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0));

      final catMonthSpend = <String, double>{};
      for (final t in txs) {
        final d = t['parsedDate'] as DateTime?;
        if (d == null || d.isBefore(monthStart) || t['type'] != 'expense')
          continue;
        final cat = t['category'] as String? ?? '';
        if (cat.isNotEmpty)
          catMonthSpend[cat] = (catMonthSpend[cat] ?? 0) +
              ((t['amount'] as num?)?.toDouble() ?? 0);
      }
      final topMonthCat = catMonthSpend.isNotEmpty
          ? catMonthSpend.entries
              .reduce((a, b) => a.value > b.value ? a : b)
              .key
          : '';

      // ── Schedule digest & recap ────────────────────────────────────────────
      NotificationService.scheduleWeeklyDigest(
        thisWeekSpent: thisWeekSpent,
        lastWeekSpent: lastWeekSpent,
        topCategory: topWeekCat,
        sym: sym,
      );

      NotificationService.scheduleMonthlyRecap(
        totalSpent: thisMonthSpent,
        totalIncome: thisMonthIncome,
        topCategory: topMonthCat,
        sym: sym,
        currentMonth: now.month,
        currentYear: now.year,
      );

      // ── Daily safe-to-spend (only if budget is set) ────────────────────────
      if (monthlyBudget.value > 0) {
        final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
        final remainingDays = (daysInMonth - now.day + 1).clamp(1, daysInMonth);
        final remaining = monthlyBudget.value - thisMonthSpent;
        final safePerDay = remaining > 0 ? remaining / remainingDays : 0.0;
        NotificationService.scheduleDailySafeToSpend(
            safeAmount: safePerDay, sym: sym);
      }

      // ── Avisos do acompanhamento (seção 6 do PRD) ──────────────────────────
      await _agendarAvisosDoPrd();
    } catch (e) {
      debugPrint('_scheduleSmartNotifications error: $e');
    }
  }

  /// Reagenda os avisos do PRD a partir do estado atual.
  ///
  /// Roda junto com os outros agendamentos porque é o mesmo momento: o app
  /// acabou de carregar os dados do mês. Reagendar sempre não duplica nada —
  /// os ids vêm do evento, então o mesmo vencimento sobrescreve o aviso
  /// anterior em vez de somar um segundo.
  ///
  /// Nunca lança: um aviso que não pôde ser agendado não pode impedir a home
  /// de abrir.
  /// Quando os avisos foram reagendados pela última vez.
  ///
  /// `onInit` chama `fetchTotalBalanceData`, e `getTransactions` chama de
  /// novo — então toda abertura reagendava tudo duas vezes. Não duplicava
  /// aviso nenhum, porque o id vem do evento e substitui, mas eram duas
  /// idas ao banco e dois agendamentos à toa no aparelho fraco.
  ///
  /// O guard fica aqui e não no fluxo do saldo: reordenar aquele caminho
  /// mexeria em quem lê `totalBalance`, e isso é bem maior que o problema.
  DateTime? _ultimoAgendamento;

  Future<void> _agendarAvisosDoPrd() async {
    final agora = DateTime.now();
    final ultimo = _ultimoAgendamento;
    if (ultimo != null && agora.difference(ultimo) < const Duration(minutes: 5)) {
      return;
    }
    _ultimoAgendamento = agora;

    try {
      final repo = FinanceRepository();
      final uid = supabaseC.auth.currentUser?.id;
      if (uid == null) return;

      final (prefs, cartoes, faturas, recorrencias) = await (
        const PrivacyRepository().preferencias(),
        repo.cards(),
        repo.upcomingInvoices(),
        repo.recurrences(),
      ).wait;

      final avisos = PrdAlertsService.calcular(
        agora: DateTime.now(),
        prefs: {
          for (final k in PrivacyController.alertas.keys) k: prefs[k] == true,
        },
        cartoes: cartoes,
        faturas: faturas,
        recorrencias: recorrencias,
      );

      await PrdAlertsService.aplicar(avisos);
      debugPrint('avisos do PRD agendados: ${avisos.length}');
    } catch (e) {
      debugPrint('_agendarAvisosDoPrd: $e');
    }
  }
}

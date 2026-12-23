import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/sms_controller/sms_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/services/sms_parser_service.dart';
import 'package:spendify/utils/utils.dart';
import 'package:spendify/main.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/finance/card_import.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/cards/card_visual.dart';

class SmsImportScreen extends StatefulWidget {
  const SmsImportScreen({super.key});

  @override
  State<SmsImportScreen> createState() => _SmsImportScreenState();
}

class _SmsImportScreenState extends State<SmsImportScreen> {
  final _smsCtrl = Get.put(SmsController());
  final _txCtrl = Get.find<TransactionController>();
  bool _importing = false;

  // Em qual conta o que veio do SMS caiu. Sem isso a movimentação entra sem
  // sair de lugar nenhum e o saldo para de bater — era o bug desta tela.
  List<AccountModel> _contas = [];
  String? _contaId;

  // A compra que cita o final de um cartão vai para ele sozinha. O escolhido
  // aqui vale para as que não citam nenhum.
  List<CardModel> _cartoes = [];
  String? _cartaoId;

  CardModel? _cartaoDe(SmsTransaction tx) => cartaoDoSms(
        tx.rawMessage,
        despesa: tx.type == 'expense',
        cartoes: _cartoes,
        escolhido: _cartoes.firstWhereOrNull((c) => c.id == _cartaoId),
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _smsCtrl.scanSms());
    _leitura.rodar();
  }

  late final _leitura = LeituraDeTela(_carregarContas);

  Future<void> _carregarContas() async {
    try {
      final (contas, cartoes) = await (
        FinanceRepository().accountsWithBalance(),
        FinanceRepository().cards(),
      ).wait;
      if (!mounted || LeituraDeTela.superada) return;
      setState(() {
        _contas = contas;
        _cartoes = cartoes;
        // A lista pode chegar de novo: a escolha da pessoa fica.
        if (!contas.any((c) => c.id == _contaId)) {
          _contaId = contas.isEmpty ? null : contas.first.id;
        }
      });
    } catch (e) {
      debugPrint('SmsImportScreen: falha ao carregar contas — $e');
      LeituraDeTela.falhou();
    }
  }

  @override
  void dispose() {
    _leitura.encerrar();
    super.dispose();
  }

  Future<void> _importSelected() async {
    final selected =
        _smsCtrl.detectedTransactions.where((t) => t.isSelected).toList();
    if (selected.isEmpty) return;

    setState(() => _importing = true);

    final currentUser = supabaseC.auth.currentUser;
    if (currentUser == null) {
      setState(() => _importing = false);
      return;
    }

    try {
      final homeC = Get.find<HomeController>();

      // Build a set of existing transaction keys from Supabase to prevent duplicates
      // even after app reinstall / clearing SharedPreferences.
      final existingKeys = <String>{};
      for (final t in homeC.allTransactions) {
        final d = DateTime.tryParse(t['date'] ?? '');
        if (d == null) continue;
        final dateStr =
            '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
        existingKeys.add(
            '${t['amount']}|${(t['description'] as String? ?? '').toLowerCase().trim()}|$dateStr');
      }

      // Filter out any that already exist in Supabase
      final toInsert = selected.where((tx) {
        final d = tx.date;
        final dateStr =
            '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
        final key = '${tx.amount}|${tx.merchant.toLowerCase().trim()}|$dateStr';
        return !existingKeys.contains(key);
      }).toList();

      if (toInsert.isEmpty) {
        await _smsCtrl.markAsImported(selected);
        _smsCtrl.removeImported(selected);
        setState(() => _importing = false);
        Get.snackbar('Em dia', 'Todos os selecionados já foram importados.',
            snackPosition: SnackPosition.BOTTOM,
            margin: const EdgeInsets.all(16),
            borderRadius: 12);
        return;
      }

      // Entra como PENDENTE, nunca confirmada.
      //
      // O PRD exige que o cliente confirme o que o app adivinhou antes de
      // valer, e isto aqui é adivinhação: o parser leu um SMS do banco. Antes
      // estas linhas entravam confirmadas e sem account_id — contavam no mês
      // sem sair de conta nenhuma, o mesmo lançamento solto corrigido na
      // despesa manual. Quem decide agora é a tela "A confirmar".
      await audited('importar_sms', () async {
      await TransactionRepository().importar([
        for (final tx in toInsert)
          () {
            final cartao = _cartaoDe(tx);
            // Com um cartão escolhido para o resto, o que não é compra no
            // crédito espera sem destino em vez de cair numa conta qualquer.
            final conta =
                cartao != null || _cartaoId != null ? null : _contaId;
            return TransactionModel(
              userId: currentUser.id,
              amount: tx.amount,
              description: tx.merchant,
              type: tx.type,
              category: tx.category,
              date: tx.date,
              accountId: conta,
              cardId: cartao?.id,
              paymentMethod: cartao != null
                  ? 'credit'
                  : conta == null
                      ? null
                      : 'debit',
              source: 'sms',
              confirmationStatus: 'pending',
            );
          }(),
      ]);

      // Saldo é derivado do ledger (view user_balances); nada a gravar aqui.

      await _smsCtrl.markAsImported(selected);
      });
      _smsCtrl.removeImported(selected);

      await homeC.fetchTotalBalanceData();
      await homeC.getTransactions();

      if (_smsCtrl.detectedTransactions.isEmpty) Get.back();

      final count = toInsert.length;
      Get.snackbar(
        'Esperando você',
        count == 1
            ? '1 movimentação foi para "A confirmar". Nada entrou no saldo ainda.'
            : '$count movimentações foram para "A confirmar". Nada entrou no '
                'saldo ainda.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColor.income,
        colorText: Colors.white,
        margin: const EdgeInsets.all(16),
        borderRadius: 12,
        duration: const Duration(seconds: 3),
      );
    } catch (e) {
      Get.snackbar('Erro', 'Falha ao importar: $e',
          snackPosition: SnackPosition.BOTTOM,
          margin: const EdgeInsets.all(16),
          borderRadius: 12);
    } finally {
      setState(() => _importing = false);
      _txCtrl.resetForm();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final cardBg = isDark ? AppColor.darkCard : const Color(0xFFF9F9F9);
    final border = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);

    if (!Platform.isAndroid) {
      return _NotAvailableScreen(
          isDark: isDark, textPrimary: textPrimary, textMuted: textMuted);
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(
            children: [
              // ── Header ──────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: PhosphorIcon(PhosphorIconsLight.arrowLeft,
                          color: textPrimary, size: 20),
                      onPressed: Get.back,
                    ),
                    Expanded(
                      child: Text(
                        'Lançamentos por SMS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Obx(() {
                      final hasAny = _smsCtrl.detectedTransactions.isNotEmpty;
                      if (!hasAny) return const SizedBox(width: 48);
                      final allSelected = _smsCtrl.detectedTransactions
                          .every((t) => t.isSelected);
                      return TextButton(
                        onPressed: allSelected
                            ? _smsCtrl.deselectAll
                            : _smsCtrl.selectAll,
                        child: Text(
                          allSelected ? 'Nenhum' : 'Todos',
                          style: const TextStyle(
                            color: AppColor.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),

              // ── Subtitle ─────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Obx(() {
                  final count = _smsCtrl.detectedTransactions.length;
                  return Text(
                    count > 0
                        ? 'Encontrei $count lançamentos nos últimos 30 dias. Escolha quais importar.'
                        : 'Procurando mensagens de banco e pagamento na sua caixa de SMS…',
                    style: TextStyle(color: textMuted, fontSize: 13),
                    textAlign: TextAlign.center,
                  );
                }),
              ),

              // ── Content ───────────────────────────────────────────────────
              Expanded(
                child: Obx(() {
                  if (_smsCtrl.isLoading.value) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                            color: AppColor.primary,
                            strokeWidth: 2,
                          ),
                          const SizedBox(height: 16),
                          Text('Lendo as mensagens…',
                              style: TextStyle(color: textMuted, fontSize: 14)),
                        ],
                      ),
                    );
                  }

                  if (_smsCtrl.errorMessage.isNotEmpty &&
                      _smsCtrl.detectedTransactions.isEmpty) {
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PhosphorIcon(
                              _smsCtrl.hasPermission.value
                                  ? PhosphorIconsLight.chatCircleDots
                                  : PhosphorIconsLight.lock,
                              color: textMuted,
                              size: 48,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _smsCtrl.errorMessage.value,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: textMuted, fontSize: 14),
                            ),
                            const SizedBox(height: 24),
                            GestureDetector(
                              onTap: _smsCtrl.scanSms,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 24, vertical: 12),
                                decoration: BoxDecoration(
                                  color: AppColor.primary,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'Tentar de novo',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  // Pull-to-refresh to re-scan for new SMS
                  return RefreshIndicator(
                    onRefresh: _smsCtrl.scanSms,
                    color: AppColor.primary,
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _smsCtrl.detectedTransactions.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final tx = _smsCtrl.detectedTransactions[i];
                        return _SmsTransactionCard(
                          tx: tx,
                          cartao: _cartaoDe(tx),
                          isDark: isDark,
                          cardBg: cardBg,
                          border: border,
                          textPrimary: textPrimary,
                          textMuted: textMuted,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _smsCtrl.toggleSelection(i);
                          },
                          onCategoryChange: (newCat) {
                            // FIX: was a dead `!=` comparison — now correctly
                            // replaces the item in the observable list
                            final updated = SmsTransaction(
                              rawMessage: tx.rawMessage,
                              amount: tx.amount,
                              type: tx.type,
                              merchant: tx.merchant,
                              category: newCat,
                              date: tx.date,
                              isSelected: tx.isSelected,
                            );
                            _smsCtrl.detectedTransactions[i] = updated;
                          },
                        );
                      },
                    ),
                  );
                }),
              ),

              // ── Import button ─────────────────────────────────────────────
              Obx(() {
                final count = _smsCtrl.selectedCount;
                if (_smsCtrl.detectedTransactions.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_contas.isNotEmpty || _cartoes.isNotEmpty)
                        DropdownButtonFormField<String>(
                          // Outra lista, outro campo: ele guarda a escolha
                          // sozinho, e ela pode não estar mais entre as opções.
                          key: ValueKey(Object.hashAll([
                            for (final c in _contas) c.id,
                            for (final c in _cartoes) c.id,
                          ])),
                          isExpanded: true,
                          initialValue: _cartaoId != null
                              ? 'k:$_cartaoId'
                              : _contaId == null
                                  ? null
                                  : 'c:$_contaId',
                          decoration: InputDecoration(
                            labelText: _cartoes.isEmpty
                                ? 'Caiu em qual conta'
                                : 'Caiu em qual conta ou cartão',
                            isDense: true,
                          ),
                          items: [
                            for (final a in _contas)
                              DropdownMenuItem(
                                value: 'c:${a.id}',
                                child: RotuloDaConta(conta: a),
                              ),
                            for (final c in _cartoes)
                              DropdownMenuItem(
                                value: 'k:${c.id}',
                                child: RotuloDoCartao(cartao: c),
                              ),
                          ],
                          onChanged: (v) => setState(() {
                            if (v == null) return;
                            final id = v.substring(2);
                            _cartaoId = v.startsWith('k:') ? id : null;
                            if (v.startsWith('c:')) _contaId = id;
                          }),
                        ),
                      if (_cartoes.any((c) => c.last4 != null))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Compra que cita o final de um cartão seu vai para '
                            'ele, seja qual for a escolha acima.',
                            style: TextStyle(
                                fontSize: 12, height: 1.4, color: textMuted),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        _contas.isEmpty
                            ? 'Sem conta cadastrada, isto vai para "A confirmar" '
                                'esperando que você diga de onde saiu.'
                            : 'Nada entra no saldo agora: vai para "A confirmar" '
                                'para você conferir antes de valer.',
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.color
                                ?.withValues(alpha: 0.7)),
                      ),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap:
                            (count == 0 || _importing) ? null : _importSelected,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: (count == 0 || _importing) ? 0.4 : 1.0,
                          child: Container(
                            width: double.infinity,
                            height: 52,
                            decoration: BoxDecoration(
                              color: AppColor.primary,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: _importing
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          color: Colors.white, strokeWidth: 2),
                                    )
                                  : Text(
                                      count == 0
                                          ? 'Selecione o que importar'
                                          : 'Enviar $count para conferir',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Individual SMS transaction card

class _SmsTransactionCard extends StatelessWidget {
  final SmsTransaction tx;
  final CardModel? cartao;
  final bool isDark;
  final Color cardBg;
  final Color border;
  final Color textPrimary;
  final Color textMuted;
  final VoidCallback onTap;
  final ValueChanged<String> onCategoryChange;

  const _SmsTransactionCard({
    required this.tx,
    required this.cartao,
    required this.isDark,
    required this.cardBg,
    required this.border,
    required this.textPrimary,
    required this.textMuted,
    required this.onTap,
    required this.onCategoryChange,
  });

  static List<String> get _allCategories =>
      categoryList.map((c) => c.name).toList();

  @override
  Widget build(BuildContext context) {
    final isExpense = tx.type == 'expense';
    final accentColor = isExpense ? AppColor.expense : AppColor.income;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tx.isSelected ? accentColor.withValues(alpha: 0.06) : cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: tx.isSelected ? accentColor.withValues(alpha: 0.4) : border,
            width: tx.isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Checkbox
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: tx.isSelected
                    ? accentColor
                    : (isDark
                        ? AppColor.darkElevated
                        : const Color(0xFFE4E4E7)),
                shape: BoxShape.circle,
              ),
              child: tx.isSelected
                  ? const Icon(Icons.check, color: Colors.white, size: 13)
                  : null,
            ),
            const SizedBox(width: 12),

            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tx.merchant,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${isExpense ? '-' : '+'}${Get.find<HomeController>().currencySymbol.value}${tx.amount.toStringAsFixed(tx.amount.truncateToDouble() == tx.amount ? 0 : 2)}',
                        style: TextStyle(
                          color: accentColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      // Category picker
                      GestureDetector(
                        onTap: () => _pickCategory(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColor.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            tx.category,
                            style: const TextStyle(
                              color: AppColor.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: cartao == null
                              ? null
                              : Text(
                                  cartao!.last4 == null
                                      ? cartao!.name
                                      : '${cartao!.name}, final '
                                          '${cartao!.last4}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      TextStyle(color: textMuted, fontSize: 12),
                                ),
                        ),
                      ),
                      Text(
                        Fmt.dayMonth(tx.date),
                        style: TextStyle(color: textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _pickCategory(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColor.darkElevated : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          ..._allCategories.map(
            (cat) => ListTile(
              title: Text(
                cat,
                style: TextStyle(
                  color:
                      isDark ? AppColor.textPrimary : const Color(0xFF09090B),
                  fontSize: 14,
                ),
              ),
              trailing: cat == tx.category
                  ? const Icon(Icons.check, color: AppColor.primary, size: 18)
                  : null,
              onTap: () {
                Navigator.pop(context);
                onCategoryChange(cat);
              },
              dense: true,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// iOS / not-available placeholder

class _NotAvailableScreen extends StatelessWidget {
  final bool isDark;
  final Color textPrimary;
  final Color textMuted;

  const _NotAvailableScreen({
    required this.isDark,
    required this.textPrimary,
    required this.textMuted,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: isDark ? AppColor.darkBg : Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: PhosphorIcon(PhosphorIconsLight.arrowLeft,
                        color: textPrimary, size: 20),
                    onPressed: Get.back,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PhosphorIcon(PhosphorIconsLight.prohibit,
                          color: textMuted, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'A leitura de SMS não está disponível no iOS.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textMuted,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'A Apple não libera acesso às mensagens. Use o ditado por voz ou o lançamento manual.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: textMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

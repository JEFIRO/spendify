import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/wallet_controller/wallet_controller.dart';
import 'package:spendify/services/voice_parser_service.dart';
import 'package:spendify/utils/utils.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/config/feature_flags.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/model/finance/card_import.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/sms_parser_service.dart';
import 'package:spendify/view/shared/na_frente.dart';
import 'package:spendify/view/wallet/aceite_de_audio.dart';

/// Ouve uma frase e devolve o que foi dito. Nulo quando a pessoa desistiu, não
/// aceitou o uso do áudio ou contou uma compra que não aconteceu.
///
/// Sem permissão de microfone, ou sem serviço de voz no aparelho, a folha
/// deixa escrever a frase.
Future<String?> ouvirLancamento() async {
  if (!await pedirAceiteDeAudio()) return null;

  final speech = SpeechToText();
  final voiceText = ''.obs;
  final isListening = false.obs;
  var disponivel = false;
  try {
    disponivel = await speech.initialize();
  } catch (_) {
    disponivel = false;
  }
  final relogio = Stopwatch()..start();
  final comPermissao = disponivel || await speech.hasPermission;
  unawaited(AuditLogger.permissao('microfone', comPermissao));

  final isDark = Get.isDarkMode;
  final terminou = await Get.bottomSheet<bool>(
    disponivel
        ? _VoiceSheet(
            speech: speech,
            voiceText: voiceText,
            isListening: isListening,
            isDark: isDark)
        : _TextInputSheet(voiceText: voiceText, isDark: isDark),
    backgroundColor: isDark ? AppColor.darkElevated : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    isScrollControlled: true,
  );
  if (speech.isListening) await speech.stop();

  final text = voiceText.value.trim();
  // Só se funcionou e quanto levou. O texto não passa por aqui.
  AuditLogger.registrar('importacao',
      ok: text.isNotEmpty,
      ms: relogio.elapsedMilliseconds,
      dados: {
        'fonte': 'audio',
        if (text.isEmpty)
          'motivo': !comPermissao
              ? 'sem_permissao'
              : !disponivel
                  ? 'indisponivel'
                  : switch (speech.lastError?.errorMsg) {
                      'error_network' || 'error_network_timeout' => 'sem_rede',
                      'error_speech_timeout' || 'error_no_match' => 'sem_fala',
                      null => terminou == true ? 'sem_fala' : 'cancelado',
                      _ => 'outro',
                    },
      });
  if (text.isEmpty) {
    if (terminou == true) {
      Get.snackbar('Não ouvi nada', 'Tente de novo ou lance à mão pelo "+".',
          snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(12));
    }
    return null;
  }
  if (SmsParserService.compraNaoAconteceu(text)) {
    Get.snackbar('Nada foi preenchido',
        'Compra recusada ou não concluída não vira lançamento.',
        snackPosition: SnackPosition.TOP, margin: const EdgeInsets.all(12));
    return null;
  }
  return text;
}

class AddTransactionScreen extends StatefulWidget {
  final String initialType;
  final Map<String, dynamic>? transaction; // non-null = edit mode
  const AddTransactionScreen({
    super.key,
    this.initialType = 'expense',
    this.transaction,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final controller = Get.find<TransactionController>();
  late final _isExpense = (widget.initialType == 'expense').obs;
  final _amount = ''.obs;
  final _noteFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  bool _noteVisible = false;
  bool _noteAutofocus =
      false; // true only when user explicitly taps "Add a note"

  Future<void> _startVoiceInput() async {
    final text = await ouvirLancamento();
    if (text == null || !mounted) return;

    final result = VoiceParserService.parse(semFinalDoCartao(text));
    final cartao = result.type == 'expense'
        ? cartaoDaCompra(text, controller.cartoes)
        : null;
    if (cartao != null) controller.escolherCartao(cartao.id!);

    if (result.amount != null) {
      final amtStr = result.amount! % 1 == 0
          ? result.amount!.toInt().toString()
          : result.amount!.toString();
      _amount.value = amtStr;
      controller.amountController.text = amtStr;
    }
    if (result.category != null) {
      controller.selectedCategory.value = result.category!;
      // Warn if confidence is below 60% so the user knows to double-check
      if ((result.categoryConfidence ?? 1.0) < 0.6) {
        Future.microtask(() => Get.snackbar(
              'Confira a categoria',
              'Entendi "${result.category}" — toque em outra se estiver errado',
              snackPosition: SnackPosition.TOP,
              duration: const Duration(seconds: 3),
              backgroundColor: AppColor.darkCard,
              colorText: AppColor.textPrimary,
              margin: const EdgeInsets.all(12),
              borderRadius: 12,
              icon: const PhosphorIcon(
                PhosphorIconsLight.warningCircle,
                color: AppColor.warning,
                size: 20,
              ),
            ));
      }
    }
    if (result.description != null && result.description!.isNotEmpty) {
      controller.titleController.text = result.description!;
      setState(() => _noteVisible = true);
    }
    _setType(result.type == 'expense');

    // Guarda o que foi dito e o que o app entendeu, para a tela mostrar.
    //
    // O PRD pede confirmação com todos os campos editáveis, e isto é o
    // formulário — o cliente revisa tudo antes de salvar. Faltava a outra
    // metade: dizer de onde vieram os valores já preenchidos. Sem isso ele
    // confirma sem saber o que conferir, e a confirmação vira carimbo.
    setState(() {
      _fraseDitada = text;
      _veioDoDitado = {
        if (result.amount != null) 'valor',
        if (result.category != null) 'categoria',
        if (result.description != null && result.description!.isNotEmpty)
          'descrição',
        if (cartao != null) 'cartão',
      };
    });
  }

  /// A frase que o cliente ditou, e quais campos o parser preencheu.
  /// Nenhum áudio é guardado: o speech_to_text transcreve em streaming e só
  /// este texto sobrevive, na memória da tela.
  String? _fraseDitada;
  Set<String> _veioDoDitado = const {};

  bool get _isEditMode => widget.transaction != null;
  late final Future<Linha?> _linha =
      controller.linhaInteira(widget.transaction!['id'].toString());

  static List<_Cat> get _cats => categoryList
      .map((c) => _Cat(
          c.name, c.icon as PhosphorIconData, AppColor.categoryColor(c.name)))
      .toList();

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    if (tx != null) {
      _linha;
      // Edit mode — pre-fill from existing transaction
      final type = tx['type'] as String? ?? 'expense';
      controller.selectedType.value = type;
      _isExpense.value = type == 'expense';
      final amt = tx['amount']?.toString() ?? '';
      _amount.value = amt;
      controller.amountController.text = amt;
      controller.selectedCategory.value = tx['category'] as String? ?? '';
      controller.selectedDate.value =
          tx['date'] as String? ?? DateTime.now().toIso8601String();
      final note = tx['description'] as String? ?? '';
      controller.titleController.text = note;
      if (note.isNotEmpty) _noteVisible = true;
    } else {
      controller.resetForm();
      controller.selectedType.value = widget.initialType;
    }
    _noteFocus.addListener(() => setState(() {}));
    controller.carregarFormasDePagamento();
  }

  @override
  void dispose() {
    _amountFocus.dispose();
    _noteFocus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _tapKey(String key) {
    HapticFeedback.lightImpact();
    final tc = controller.amountController;
    final text = tc.text;
    final sel = tc.selection;

    final hasValidSel = sel.isValid && sel.baseOffset >= 0;
    final start = hasValidSel ? sel.start : text.length;
    final end = hasValidSel ? sel.end : text.length;

    if (key == '⌫') {
      if (start == end) {
        if (start > 0) {
          final newText = text.substring(0, start - 1) + text.substring(start);
          tc.value = TextEditingValue(
            text: newText,
            selection: TextSelection.collapsed(offset: start - 1),
          );
        }
      } else {
        final newText = text.substring(0, start) + text.substring(end);
        tc.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: start),
        );
      }
    } else if (key == '.') {
      if (!text.contains('.')) {
        final String newText;
        final int newOffset;
        if (text.isEmpty) {
          newText = '0.';
          newOffset = 2;
        } else {
          newText = text.substring(0, start) + '.' + text.substring(end);
          newOffset = start + 1;
        }
        tc.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newOffset),
        );
      }
    } else {
      final prefix = text.substring(0, start);
      final suffix = text.substring(end);
      final combined = prefix + suffix;
      if (text == '0' && start == 1 && end == 1) {
        tc.value = TextEditingValue(
          text: key,
          selection: TextSelection.collapsed(offset: 1),
        );
      } else {
        final parts = combined.split('.');
        if (parts[0].length < 10) {
          tc.value = TextEditingValue(
            text: prefix + key + suffix,
            selection: TextSelection.collapsed(offset: start + 1),
          );
        }
      }
    }
    _amount.value = tc.text;
  }

  void _setType(bool isExpense) {
    HapticFeedback.selectionClick();
    _isExpense.value = isExpense;
    controller.selectedType.value = isExpense ? 'expense' : 'income';
  }

  void _submit() {
    HapticFeedback.mediumImpact();
    if (_isEditMode) {
      controller.updateTransaction(_linha);
      return;
    }
    // Auto-fill note with category if empty
    if (controller.titleController.text.trim().isEmpty) {
      final cat = controller.selectedCategory.value;
      controller.titleController.text =
          cat.isNotEmpty ? cat : (_isExpense.value ? 'Despesa' : 'Receita');
    }
    controller.addResource();
  }

  @override
  Widget build(BuildContext context) => NaFrente(child: _tela(context));

  Widget _tela(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final divColor = isDark ? AppColor.darkBorder : const Color(0xFFF4F4F5);
    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
    final noteActive = _noteFocus.hasFocus && keyboardVisible;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: bg,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Column(
            children: [
              // ── Scrollable content ───────────────────────────────────────
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  child: Column(
                    children: [
                      // Header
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
                              child: Obx(() => Text(
                                    _isEditMode
                                        ? (_isExpense.value
                                            ? 'Editar despesa'
                                            : 'Editar receita')
                                        : (_isExpense.value
                                            ? 'Nova despesa'
                                            : 'Nova receita'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )),
                            ),
                            // Lançamento por voz — FeatureFlags.voiceEntry
                            if (FeatureFlags.voiceEntry)
                              IconButton(
                                icon: const PhosphorIcon(
                                  PhosphorIconsLight.microphone,
                                  color: AppColor.primary,
                                  size: 22,
                                ),
                                tooltip: 'Ditar',
                                onPressed: _startVoiceInput,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Type pills
                      Obx(() => _TypePills(
                            isExpense: _isExpense.value,
                            isDark: isDark,
                            onExpense: () => _setType(true),
                            onIncome: () => _setType(false),
                          )),
                      const SizedBox(height: 36),

                      // Amount
                      Obx(() {
                        final isExpense = _isExpense.value;
                        final accentColor =
                            isExpense ? AppColor.expense : AppColor.income;
                        return Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    Get.find<HomeController>()
                                        .currencySymbol
                                        .value,
                                    style: TextStyle(
                                      color: accentColor.withValues(alpha: 0.5),
                                      fontSize: 28,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 3),
                                IntrinsicWidth(
                                  child: TextField(
                                    controller: controller.amountController,
                                    focusNode: _amountFocus,
                                    readOnly: true,
                                    showCursor: true,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: textPrimary,
                                      fontSize: 56,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -2,
                                    ),
                                    cursorColor: accentColor,
                                    cursorWidth: 2.5,
                                    cursorHeight: 52,
                                    decoration: InputDecoration(
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      errorBorder: InputBorder.none,
                                      focusedErrorBorder: InputBorder.none,
                                      filled: true,
                                      fillColor: Colors.transparent,
                                      contentPadding: EdgeInsets.zero,
                                      isCollapsed: true,
                                      hintText: '0',
                                      hintStyle: TextStyle(
                                        color: textPrimary,
                                        fontSize: 56,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -2,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Informe o valor',
                              style: TextStyle(color: textMuted, fontSize: 13),
                            ),
                          ],
                        );
                      }),
                      const SizedBox(height: 28),

                      // Category chips
                      _buildCategoryRow(isDark, textMuted),
                      const SizedBox(height: 20),

                      // Date + Note rows
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          children: [
                            // Date
                            _buildInfoRow(
                              isDark: isDark,
                              textPrimary: textPrimary,
                              textMuted: textMuted,
                              divColor: divColor,
                              icon: PhosphorIconsLight.calendar,
                              label: Obx(() => Text(
                                    Fmt.weekdayDate(DateTime.parse(
                                        controller.selectedDate.value)),
                                    style: TextStyle(
                                        color: textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500),
                                  )),
                              trailing: PhosphorIcon(
                                  PhosphorIconsLight.caretRight,
                                  color: textMuted,
                                  size: 15),
                              onTap: () => _selectDate(context),
                            ),
                            Divider(height: 1, color: divColor),

                            // O que o app entendeu do ditado.
                            if (_fraseDitada != null) ...[
                              Container(
                                margin: const EdgeInsets.fromLTRB(0, 4, 0, 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color:
                                      AppColor.primary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: AppColor.primary
                                          .withValues(alpha: 0.25)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const PhosphorIcon(
                                            PhosphorIconsLight.microphone,
                                            color: AppColor.primary,
                                            size: 16),
                                        const SizedBox(width: 6),
                                        Text('Você disse',
                                            style: TextStyle(
                                                color: textMuted,
                                                fontSize: 12)),
                                        const Spacer(),
                                        GestureDetector(
                                          onTap: () => setState(() {
                                            _fraseDitada = null;
                                            _veioDoDitado = const {};
                                          }),
                                          child: PhosphorIcon(
                                              PhosphorIconsLight.x,
                                              color: textMuted,
                                              size: 14),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '"$_fraseDitada"',
                                      style: TextStyle(
                                          color: textPrimary,
                                          fontSize: 14,
                                          height: 1.4,
                                          fontStyle: FontStyle.italic),
                                    ),
                                    if (_veioDoDitado.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'Preenchi ${_veioDoDitado.join(', ')} '
                                        'a partir disso. Confira antes de '
                                        'salvar — o áudio não foi guardado.',
                                        style: TextStyle(
                                            color: textMuted,
                                            fontSize: 12,
                                            height: 1.4),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],

                            // Forma de pagamento — conta ou cartão.
                            // Sem ela a movimentação não entra em saldo
                            // nenhum e não cai em fatura.
                            Obx(() {
                              final cartaoId = controller.cartaoEscolhido.value;
                              final contaId = controller.contaEscolhida.value;
                              String texto;
                              PhosphorIconData icone;
                              if (cartaoId != null) {
                                final c = controller.cartoes
                                    .firstWhereOrNull((x) => x.id == cartaoId);
                                texto = '${c?.name ?? 'Cartão'} · crédito';
                                icone = PhosphorIconsLight.creditCard;
                              } else {
                                final a = controller.contas
                                    .firstWhereOrNull((x) => x.id == contaId);
                                texto = a?.name ?? 'Escolher conta ou cartão';
                                icone = PhosphorIconsLight.bank;
                              }
                              return _buildInfoRow(
                                isDark: isDark,
                                textPrimary: textPrimary,
                                textMuted: textMuted,
                                divColor: divColor,
                                icon: icone,
                                label: Text(
                                  texto,
                                  style: TextStyle(
                                      color: contaId == null && cartaoId == null
                                          ? textMuted
                                          : textPrimary,
                                      fontSize: 14),
                                ),
                                trailing: PhosphorIcon(
                                    PhosphorIconsLight.caretRight,
                                    color: textMuted,
                                    size: 15),
                                onTap: () => _escolherFormaDePagamento(
                                    isDark, textPrimary, textMuted),
                              );
                            }),
                            Divider(height: 1, color: divColor),

                            // Parcelamento — só no crédito.
                            //
                            // No débito não existe: o dinheiro sai todo de
                            // uma vez. Por isso a linha só aparece quando há
                            // cartão escolhido.
                            Obx(() {
                              if (!controller.noCredito ||
                                  controller.selectedType.value != 'expense') {
                                return const SizedBox.shrink();
                              }
                              final vezes = controller.parcelas.value;
                              final total = double.tryParse(controller
                                      .amountController.text
                                      .replaceAll(',', '.')) ??
                                  0;
                              return Column(
                                children: [
                                  _buildInfoRow(
                                    isDark: isDark,
                                    textPrimary: textPrimary,
                                    textMuted: textMuted,
                                    divColor: divColor,
                                    icon: PhosphorIconsLight.squaresFour,
                                    label: Text(
                                      vezes == 1
                                          ? 'À vista'
                                          : '$vezes parcelas',
                                      style: TextStyle(
                                          color: textPrimary, fontSize: 14),
                                    ),
                                    trailing: Text(
                                      vezes == 1 && total > 0
                                          ? Fmt.money(total)
                                          : vezes > 1 && total > 0
                                              ? '${vezes}× ${Fmt.money(total / vezes)}'
                                              : 'Escolher',
                                      style: TextStyle(
                                          color: textMuted, fontSize: 14),
                                    ),
                                    onTap: () => _escolherParcelas(
                                        isDark, textPrimary, textMuted),
                                  ),
                                  Divider(height: 1, color: divColor),
                                ],
                              );
                            }),

                            // Note toggle / field
                            if (!_noteVisible)
                              _buildInfoRow(
                                isDark: isDark,
                                textPrimary: textPrimary,
                                textMuted: textMuted,
                                divColor: divColor,
                                icon: PhosphorIconsLight.pencilSimple,
                                label: Text('Adicionar observação',
                                    style: TextStyle(
                                        color: textMuted, fontSize: 14)),
                                trailing: PhosphorIcon(PhosphorIconsLight.plus,
                                    color: textMuted, size: 15),
                                onTap: () {
                                  setState(() {
                                    _noteVisible = true;
                                    _noteAutofocus = true;
                                  });
                                  _scrollToBottom();
                                },
                              )
                            else
                              _buildInfoRow(
                                isDark: isDark,
                                textPrimary: textPrimary,
                                textMuted: textMuted,
                                divColor: divColor,
                                icon: PhosphorIconsLight.pencilSimple,
                                label: TextField(
                                  controller: controller.titleController,
                                  focusNode: _noteFocus,
                                  autofocus: _noteAutofocus,
                                  style: TextStyle(
                                      color: textPrimary, fontSize: 14),
                                  cursorColor: AppColor.primary,
                                  decoration: InputDecoration(
                                    hintText: 'Escreva uma observação…',
                                    hintStyle: TextStyle(
                                        color: textMuted, fontSize: 14),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    errorBorder: InputBorder.none,
                                    focusedErrorBorder: InputBorder.none,
                                    filled: false,
                                    contentPadding: EdgeInsets.zero,
                                    isCollapsed: true,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),

              // ── Save button ──────────────────────────────────────────────
              Obx(() {
                final btnColor =
                    _isExpense.value ? AppColor.expense : AppColor.income;
                final label = _isEditMode
                    ? 'Salvar'
                    : (_isExpense.value ? 'Nova despesa' : 'Nova receita');
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: GestureDetector(
                    onTap: _submit,
                    child: Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        color: btnColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text(label,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                );
              }),

              // ── Custom numpad (hidden when note keyboard is up) ──────────
              if (!noteActive) _Numpad(onKey: _tapKey, isDark: isDark),
            ],
          ),
        ),
      ),
    );
  }

  // ── Category horizontal scroll ────────────────────────────────────────────

  Widget _buildCategoryRow(bool isDark, Color textMuted) {
    final chipBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final border = isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);

    final preferred = Get.find<HomeController>().selectedCategories;
    final sortedCats = [
      ..._cats.where((c) => preferred.contains(c.name)),
      ..._cats.where((c) => !preferred.contains(c.name)),
    ];

    return SizedBox(
      height: 40,
      child: Obx(() {
        final selected = controller.selectedCategory.value;
        return ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: sortedCats.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final cat = sortedCats[i];
            final isSelected = selected == cat.name;
            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                controller.selectedCategory.value = cat.name;
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                decoration: BoxDecoration(
                  color: isSelected ? cat.color.withValues(alpha: 0.1) : chipBg,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(
                    color: isSelected ? cat.color : border,
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: cat.color.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child:
                            PhosphorIcon(cat.icon, color: cat.color, size: 12),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      cat.name.split(' ').first,
                      style: TextStyle(
                        color: isSelected ? cat.color : textMuted,
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      }),
    );
  }

  // ── Parcelamento ──────────────────────────────────────────────────────────

  void _escolherParcelas(bool isDark, Color textPrimary, Color textMuted) {
    final fundo = isDark ? AppColor.darkElevated : Colors.white;
    final total = double.tryParse(
            controller.amountController.text.replaceAll(',', '.')) ??
        0;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: fundo,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Obx(() => ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 6),
                  child: Text('Em quantas vezes',
                      style: TextStyle(
                          color: textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                  child: Text(
                    'Cada parcela cai na fatura do mês dela. A despesa toda '
                    'conta no mês da compra.',
                    style:
                        TextStyle(color: textMuted, fontSize: 13, height: 1.4),
                  ),
                ),
                // Até 24×: acima disso é financiamento, não parcelamento, e
                // vira dívida no diagnóstico.
                ...List.generate(24, (i) {
                  final n = i + 1;
                  final escolhida = controller.parcelas.value == n;
                  // A primeira parcela absorve a sobra dos centavos, igual
                  // ao que o banco vai gravar.
                  final porParcela = total <= 0 ? 0.0 : total / n;
                  return ListTile(
                    dense: true,
                    title: Text(n == 1 ? 'À vista' : '${n}×',
                        style: TextStyle(color: textPrimary, fontSize: 15)),
                    subtitle: total <= 0
                        ? null
                        : Text(
                            n == 1
                                ? Fmt.money(total)
                                : '${Fmt.money(porParcela)} por mês',
                            style: TextStyle(color: textMuted, fontSize: 13)),
                    trailing: escolhida
                        ? const PhosphorIcon(PhosphorIconsLight.check,
                            color: AppColor.primary, size: 18)
                        : null,
                    onTap: () {
                      controller.parcelas.value = n;
                      Navigator.of(ctx).pop();
                    },
                  );
                }),
              ],
            )),
      ),
    );
  }

  // ── Forma de pagamento ────────────────────────────────────────────────────

  void _escolherFormaDePagamento(
      bool isDark, Color textPrimary, Color textMuted) {
    final fundo = isDark ? AppColor.darkElevated : Colors.white;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: fundo,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Obx(() {
          final contas = controller.contas;
          final cartoes = controller.cartoes;

          if (contas.isEmpty && cartoes.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                'Nenhuma conta ou cartão cadastrado.\n'
                'Cadastre em Perfil › Minhas finanças.',
                textAlign: TextAlign.center,
                style: TextStyle(color: textMuted, fontSize: 14, height: 1.5),
              ),
            );
          }

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                child: Text('Forma de pagamento',
                    style: TextStyle(
                        color: textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
              ),
              if (contas.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 6),
                  child: Text('Contas',
                      style: TextStyle(color: textMuted, fontSize: 12)),
                ),
              ...contas.map((a) => ListTile(
                    leading: SeloDaConta(conta: a),
                    title: Text(a.name,
                        style: TextStyle(color: textPrimary, fontSize: 15)),
                    subtitle: Text(Fmt.money(a.balance ?? 0),
                        style: TextStyle(color: textMuted, fontSize: 13)),
                    trailing: controller.contaEscolhida.value == a.id &&
                            !controller.noCredito
                        ? const PhosphorIcon(PhosphorIconsLight.check,
                            color: AppColor.primary, size: 18)
                        : null,
                    onTap: () {
                      controller.escolherConta(a.id);
                      Navigator.of(ctx).pop();
                    },
                  )),
              if (cartoes.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
                  child: Text('Cartões de crédito',
                      style: TextStyle(color: textMuted, fontSize: 12)),
                ),
                ...cartoes.map((c) => ListTile(
                      leading: const PhosphorIcon(PhosphorIconsLight.creditCard,
                          color: AppColor.primary, size: 21),
                      title: Text(c.name,
                          style: TextStyle(color: textPrimary, fontSize: 15)),
                      subtitle: Text(
                          'Entra na fatura, sai da conta só no pagamento',
                          style: TextStyle(color: textMuted, fontSize: 12)),
                      trailing: controller.cartaoEscolhido.value == c.id
                          ? const PhosphorIcon(PhosphorIconsLight.check,
                              color: AppColor.primary, size: 18)
                          : null,
                      onTap: () {
                        controller.escolherCartao(c.id!);
                        Navigator.of(ctx).pop();
                      },
                    )),
              ],
            ],
          );
        }),
      ),
    );
  }

  // ── Info row (date / note) ────────────────────────────────────────────────

  Widget _buildInfoRow({
    required bool isDark,
    required Color textPrimary,
    required Color textMuted,
    required Color divColor,
    required PhosphorIconData icon,
    required Widget label,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            PhosphorIcon(icon, color: textMuted, size: 16),
            const SizedBox(width: 12),
            Expanded(child: label),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Future<void> _selectDate(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(controller.selectedDate.value),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(
        data: isDark
            ? ThemeData.dark().copyWith(
                colorScheme: const ColorScheme.dark(
                  primary: AppColor.primary,
                  surface: AppColor.darkElevated,
                  onSurface: AppColor.textPrimary,
                ),
              )
            : ThemeData.light().copyWith(
                colorScheme: const ColorScheme.light(primary: AppColor.primary),
              ),
        child: child!,
      ),
    );
    if (picked != null) {
      controller.selectedDate.value = picked.toIso8601String();
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Data

class _Cat {
  final String name;
  final PhosphorIconData icon;
  final Color color;
  const _Cat(this.name, this.icon, this.color);
}

// ─────────────────────────────────────────────────────────────────────────────
// Type pills

class _TypePills extends StatelessWidget {
  final bool isExpense;
  final bool isDark;
  final VoidCallback onExpense;
  final VoidCallback onIncome;

  const _TypePills({
    required this.isExpense,
    required this.isDark,
    required this.onExpense,
    required this.onIncome,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Pill(
          label: 'Despesas',
          isSelected: isExpense,
          activeColor: AppColor.expense,
          isDark: isDark,
          onTap: onExpense,
        ),
        const SizedBox(width: 10),
        _Pill(
          label: 'Receita',
          isSelected: !isExpense,
          activeColor: AppColor.income,
          isDark: isDark,
          onTap: onIncome,
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color activeColor;
  final bool isDark;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    required this.isSelected,
    required this.activeColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final inactiveBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final inactiveFg =
        isDark ? AppColor.textSecondary : const Color(0xFF71717A);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : inactiveBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : inactiveFg,
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Custom numpad

class _Numpad extends StatelessWidget {
  final ValueChanged<String> onKey;
  final bool isDark;

  const _Numpad({required this.onKey, required this.isDark});

  static const _keys = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['.', '0', '⌫'],
  ];

  @override
  Widget build(BuildContext context) {
    final keyBg = isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final keyFg = isDark ? AppColor.textPrimary : const Color(0xFF09090B);

    return Container(
      color: isDark ? AppColor.darkBg : Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: _keys.map((row) {
          return Row(
            children: row.map((key) {
              final isBackspace = key == '⌫';
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: GestureDetector(
                    onTap: () => onKey(key),
                    child: Container(
                      height: 56,
                      decoration: BoxDecoration(
                        color: keyBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: isBackspace
                            ? PhosphorIcon(PhosphorIconsLight.backspace,
                                color: keyFg, size: 20)
                            : Text(
                                key,
                                style: TextStyle(
                                  color: keyFg,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        }).toList(),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Voice input bottom sheet

// ─────────────────────────────────────────────────────────────────────────────
// Voice sheet — real device with mic

class _VoiceSheet extends StatefulWidget {
  final bool isDark;
  final SpeechToText speech;
  final RxString voiceText;
  final RxBool isListening;

  const _VoiceSheet({
    required this.isDark,
    required this.speech,
    required this.voiceText,
    required this.isListening,
  });

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet>
    with TickerProviderStateMixin {
  late final AnimationController _pulse1;
  late final AnimationController _pulse2;
  // Curves: expand quickly, fade out slowly
  late final Animation<double> _scale1;
  late final Animation<double> _alpha1;
  late final Animation<double> _scale2;
  late final Animation<double> _alpha2;

  /// O texto final só chega depois que o microfone fecha; passado este tempo,
  /// não vem mais. É um pouco mais que os 2 s em que o plugin dá por final o
  /// que já ouviu.
  static const _esperaDoTexto = Duration(milliseconds: 2500);

  /// Ainda pode chegar texto desta escuta.
  final _aCaminho = true.obs;
  var _texto = Completer<void>();
  Timer? _limite;
  var _saindo = false;

  @override
  void initState() {
    super.initState();
    _pulse1 = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1600))
      ..repeat();
    _pulse2 = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1600));
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted && widget.isListening.value) {
        _pulse2.repeat();
      }
    });

    _scale1 = Tween(begin: 1.0, end: 2.2)
        .animate(CurvedAnimation(parent: _pulse1, curve: Curves.easeOut));
    _alpha1 = Tween(begin: 0.55, end: 0.0)
        .animate(CurvedAnimation(parent: _pulse1, curve: Curves.easeIn));
    _scale2 = Tween(begin: 1.0, end: 2.2)
        .animate(CurvedAnimation(parent: _pulse2, curve: Curves.easeOut));
    _alpha2 = Tween(begin: 0.55, end: 0.0)
        .animate(CurvedAnimation(parent: _pulse2, curve: Curves.easeIn));

    _startListening();
  }

  @override
  void dispose() {
    widget.speech.statusListener = null;
    widget.speech.errorListener = null;
    _limite?.cancel();
    _pulse1.dispose();
    _pulse2.dispose();
    if (widget.speech.isListening) {
      widget.speech.stop();
    }
    super.dispose();
  }

  Future<void> _startListening() async {
    // O Android encerra a escuta sozinho depois de um silêncio, e é por aqui
    // que ele conta. O ouvinte é trocado a cada folha porque o plugin guarda
    // só o da primeira vez.
    widget.speech.statusListener = _aoMudarEscuta;
    widget.speech.errorListener = (_) => _naoVemMais();
    _limite?.cancel();
    _texto = Completer<void>();
    _aCaminho.value = true;
    _saindo = false;
    widget.voiceText.value = '';
    widget.isListening.value = true;
    try {
      // Sem encerrar a escuta anterior, o relógio dela segue correndo e corta
      // a nova.
      await widget.speech.cancel();
      await widget.speech.listen(
        onResult: (result) {
          widget.voiceText.value = result.recognizedWords;
          if (result.finalResult) _naoVemMais();
        },
        listenFor: const Duration(seconds: 25),
        // Conta desde o último texto, e não desde o último som: num celular
        // lento, 5 s cortavam quem ainda estava falando.
        pauseFor: const Duration(seconds: 10),
        localeId: 'pt_BR',
        listenOptions:
            SpeechListenOptions(cancelOnError: true, partialResults: true),
      );
    } catch (_) {
      _aoMudarEscuta(SpeechToText.notListeningStatus);
      _naoVemMais();
    }
  }

  void _naoVemMais() {
    _limite?.cancel();
    _aCaminho.value = false;
    if (!_texto.isCompleted) _texto.complete();
  }

  void _aoMudarEscuta(String status) {
    if (!mounted) return;
    switch (status) {
      case SpeechToText.listeningStatus:
        widget.isListening.value = true;
        _pulse1.repeat();
        _pulse2.repeat();
      case SpeechToText.notListeningStatus:
        widget.isListening.value = false;
        _pulse1.reset();
        _pulse2.reset();
        if (_aCaminho.value) {
          _limite?.cancel();
          _limite = Timer(_esperaDoTexto, _naoVemMais);
        }
    }
  }

  Future<void> _stop() async {
    if (_saindo) return;
    _saindo = true;
    if (_aCaminho.value) {
      await widget.speech.stop();
      // Nem todo celular avisa que parou de ouvir.
      _aoMudarEscuta(SpeechToText.notListeningStatus);
      await _texto.future;
    }
    if (mounted) {
      Get.back(result: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        widget.isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted =
        widget.isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final transcriptBg =
        widget.isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 28),
              decoration: BoxDecoration(
                color: widget.isDark
                    ? AppColor.darkBorder
                    : const Color(0xFFE4E4E7),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Mic with radiating pulse rings
            SizedBox(
              width: 120,
              height: 120,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Pulse ring 2 (offset start)
                  AnimatedBuilder(
                    animation: _pulse2,
                    builder: (_, __) => Transform.scale(
                      scale: _scale2.value,
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              AppColor.primary.withValues(alpha: _alpha2.value),
                        ),
                      ),
                    ),
                  ),
                  // Pulse ring 1
                  AnimatedBuilder(
                    animation: _pulse1,
                    builder: (_, __) => Transform.scale(
                      scale: _scale1.value,
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              AppColor.primary.withValues(alpha: _alpha1.value),
                        ),
                      ),
                    ),
                  ),
                  // Solid mic button
                  Obx(() => Semantics(
                        button: !widget.isListening.value,
                        label:
                            widget.isListening.value ? null : 'Falar de novo',
                        child: GestureDetector(
                          onTap:
                              widget.isListening.value ? null : _startListening,
                          child: Container(
                            width: 68,
                            height: 68,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppColor.primaryGradient,
                            ),
                            child: const Center(
                              child: PhosphorIcon(PhosphorIconsLight.microphone,
                                  color: Colors.white, size: 28),
                            ),
                          ),
                        ),
                      )),
                ],
              ),
            ),
            const SizedBox(height: 20),

            Obx(() => Semantics(
                  liveRegion: true,
                  child: Text(
                      widget.isListening.value ? 'Ouvindo…' : 'Parei de ouvir',
                      style: TextStyle(
                          color: textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w700)),
                )),
            const SizedBox(height: 4),
            Obx(() => Text(
                widget.isListening.value
                    ? 'Fale naturalmente — valor, lugar, categoria'
                    : 'Toque no microfone para falar de novo',
                textAlign: TextAlign.center,
                style: TextStyle(color: textMuted, fontSize: 13))),
            const SizedBox(height: 18),

            // Live transcript
            Obx(() {
              final text = widget.voiceText.value;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 56),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(
                  color: transcriptBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: text.isNotEmpty
                        ? AppColor.primary.withValues(alpha: 0.5)
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  text.isNotEmpty
                      ? text
                      : widget.isListening.value
                          ? 'Pode falar…'
                          : _aCaminho.value
                              ? 'Só um instante…'
                              : 'Não ouvi nada',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: text.isEmpty ? textMuted : textPrimary,
                    fontSize: text.isEmpty ? 14 : 16,
                    fontWeight:
                        text.isEmpty ? FontWeight.w400 : FontWeight.w600,
                    fontStyle:
                        text.isEmpty ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
              );
            }),
            const SizedBox(height: 20),

            // Done button
            GestureDetector(
              onTap: _stop,
              child: Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColor.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Text('Pronto',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Text input sheet — simulator / no mic fallback

class _TextInputSheet extends StatefulWidget {
  final bool isDark;
  final RxString voiceText;

  const _TextInputSheet({required this.isDark, required this.voiceText});

  @override
  State<_TextInputSheet> createState() => _TextInputSheetState();
}

class _TextInputSheetState extends State<_TextInputSheet> {
  late final TextEditingController _tc;

  static const _examples = [
    'R\$50 iFood',
    '120 gasolina',
    '300 mercado',
    'Netflix 55',
    '25 uber'
  ];

  @override
  void initState() {
    super.initState();
    _tc = TextEditingController();
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _apply() {
    final t = _tc.text.trim();
    if (t.isEmpty) {
      return;
    }
    widget.voiceText.value = t;
    Get.back();
  }

  @override
  Widget build(BuildContext context) {
    final textPrimary =
        widget.isDark ? AppColor.textPrimary : const Color(0xFF09090B);
    final textMuted =
        widget.isDark ? AppColor.textSecondary : const Color(0xFF71717A);
    final inputBg = widget.isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final chipBg = widget.isDark ? AppColor.darkCard : const Color(0xFFF4F4F5);
    final border =
        widget.isDark ? AppColor.darkBorder : const Color(0xFFE4E4E7);

    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 24),
              decoration: BoxDecoration(
                color: widget.isDark
                    ? AppColor.darkBorder
                    : const Color(0xFFE4E4E7),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Icon + title row
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: AppColor.primaryGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: PhosphorIcon(PhosphorIconsLight.microphone,
                      color: Colors.white, size: 22),
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Lançamento rápido',
                      style: TextStyle(
                          color: textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700)),
                  Text('Escreva do seu jeito',
                      style: TextStyle(color: textMuted, fontSize: 13)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Text field
          TextField(
            controller: _tc,
            autofocus: true,
            style: TextStyle(color: textPrimary, fontSize: 15),
            cursorColor: AppColor.primary,
            onSubmitted: (_) => _apply(),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'ex.: 50 iFood ou 120 gasolina',
              hintStyle: TextStyle(color: textMuted, fontSize: 14),
              filled: true,
              fillColor: inputBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    const BorderSide(color: AppColor.primary, width: 1.5),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              suffixIcon: IconButton(
                icon: PhosphorIcon(PhosphorIconsLight.xCircle,
                    color: textMuted, size: 18),
                onPressed: _tc.clear,
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Example chips
          Text('Exemplos:',
              style: TextStyle(
                  color: textMuted, fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _examples
                .map((e) => GestureDetector(
                      onTap: () => setState(() => _tc.text = e),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: border),
                        ),
                        child: Text(e,
                            style: TextStyle(color: textPrimary, fontSize: 13)),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),

          // Apply button
          GestureDetector(
            onTap: _apply,
            child: Container(
              width: double.infinity,
              height: 52,
              decoration: BoxDecoration(
                gradient: AppColor.primaryGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Center(
                child: Text('Interpretar',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subjectCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  String _selectedCategory = 'Dúvida';
  bool _isLoading = false;

  static const _categories = [
    'Dúvida',
    'Problema',
    'Sugestão',
    'Cobrança',
    'Outro',
  ];

  static const _categoryIcons = {
    'Dúvida': PhosphorIconsLight.question,
    'Problema': PhosphorIconsLight.bug,
    'Sugestão': PhosphorIconsLight.lightbulb,
    'Cobrança': PhosphorIconsLight.creditCard,
    'Outro': PhosphorIconsLight.chatDots,
  };

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() => audited('falar_com_suporte', () async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final ctrl = Get.find<HomeController>();
      await Supabase.instance.client.from('support_messages').insert({
        'user_id': Supabase.instance.client.auth.currentUser?.id,
        'email': ctrl.userEmail.value,
        'category': _selectedCategory,
        'subject': _subjectCtrl.text.trim(),
        'message': _messageCtrl.text.trim(),
      });
      if (mounted) {
        CustomToast.successToast('Enviado!', 'Respondemos em breve');
        Get.back();
      }
    } catch (e) {
      AuditLogger.marcarFalha(e);
      CustomToast.errorToast('Erro', 'Não foi possível enviar. Tente de novo.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColor.darkBg : Colors.white;
    final surface = isDark ? AppColor.darkSurface : const Color(0xFFF6F5F3);
    final border = isDark ? AppColor.darkBorder : const Color(0xFFE8E6E2);
    final textPrimary = isDark ? AppColor.textPrimary : const Color(0xFF1A1916);
    final textMuted = isDark ? AppColor.textSecondary : const Color(0xFF6B6960);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: PhosphorIcon(PhosphorIconsLight.arrowLeft, color: textPrimary, size: 22),
          onPressed: () => Get.back(),
        ),
        title: Text('Ajuda e suporte', style: TextStyle(color: textPrimary, fontSize: 17, fontWeight: FontWeight.w600)),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [

            // ── Hero header ──────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppColor.primaryGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Center(child: PhosphorIcon(PhosphorIconsLight.headset, color: Colors.white, size: 22)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Estamos aqui para ajudar', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text('Respondemos em até 24 horas', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── Category picker ───────────────────────────
            Text('Categoria', style: TextStyle(color: textMuted, fontSize: 12, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            _CategoryPicker(
              categories: _categories,
              icons: _categoryIcons,
              selected: _selectedCategory,
              isDark: isDark,
              onChanged: (v) => setState(() => _selectedCategory = v),
            ),

            const SizedBox(height: 20),

            // ── Subject ───────────────────────────────────
            Text('Assunto', style: TextStyle(color: textMuted, fontSize: 12, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _subjectCtrl,
              style: TextStyle(color: textPrimary, fontSize: 14),
              decoration: _inputDecoration(
                hint: 'Resumo do seu problema',
                isDark: isDark,
                surface: surface,
                border: border,
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Informe um assunto' : null,
              textCapitalization: TextCapitalization.sentences,
            ),

            const SizedBox(height: 16),

            // ── Message ───────────────────────────────────
            Text('Mensagem', style: TextStyle(color: textMuted, fontSize: 12, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _messageCtrl,
              style: TextStyle(color: textPrimary, fontSize: 14),
              maxLines: 6,
              decoration: _inputDecoration(
                hint: 'Descreva com detalhes…',
                isDark: isDark,
                surface: surface,
                border: border,
              ),
              validator: (v) => (v == null || v.trim().length < 10) ? 'Detalhe um pouco mais (mínimo 10 caracteres)' : null,
              textCapitalization: TextCapitalization.sentences,
            ),

            const SizedBox(height: 28),

            // ── Submit button ─────────────────────────────
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColor.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: AppColor.primary.withValues(alpha: 0.5),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isLoading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          PhosphorIcon(PhosphorIconsLight.paperPlaneTilt, size: 18, color: Colors.white),
                          SizedBox(width: 8),
                          Text('Enviar', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        ],
                      ),
              ),
            ),

            const SizedBox(height: 20),

            // ── Footer note ───────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PhosphorIcon(PhosphorIconsLight.lock, size: 13, color: textMuted),
                const SizedBox(width: 5),
                Text('Sua mensagem é privada', style: TextStyle(color: textMuted, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required bool isDark,
    required Color surface,
    required Color border,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: isDark ? AppColor.textTertiary : const Color(0xFF9A9890), fontSize: 13),
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColor.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColor.expense),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColor.expense, width: 1.5),
      ),
    );
  }
}

class _CategoryPicker extends StatelessWidget {
  final List<String> categories;
  final Map<String, PhosphorIconData> icons;
  final String selected;
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _CategoryPicker({
    required this.categories,
    required this.icons,
    required this.selected,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: categories.map((cat) {
        final isSelected = cat == selected;
        return GestureDetector(
          onTap: () => onChanged(cat),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? AppColor.primary.withValues(alpha: 0.12) : (isDark ? AppColor.darkSurface : const Color(0xFFF6F5F3)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected ? AppColor.primary : (isDark ? AppColor.darkBorder : const Color(0xFFE8E6E2)),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PhosphorIcon(
                  icons[cat]!,
                  size: 14,
                  color: isSelected ? AppColor.primary : (isDark ? AppColor.textSecondary : const Color(0xFF6B6960)),
                ),
                const SizedBox(width: 6),
                Text(
                  cat,
                  style: TextStyle(
                    color: isSelected ? AppColor.primary : (isDark ? AppColor.textSecondary : const Color(0xFF6B6960)),
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

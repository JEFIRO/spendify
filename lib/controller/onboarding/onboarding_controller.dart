// O schema de user_profiles vive em supabase/migrations/0001_baseline.sql.
// O bloco de SQL que ficava aqui estava desatualizado (moeda padrão INR) e foi
// removido para não existirem duas versões da mesma tabela.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/widgets/bottom_navigation.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class OnboardingController extends GetxController {
  final PageController pageController = PageController();

  final RxInt currentStep = 0.obs;
  static const int totalSteps = 3;

  // Moeda fixa: o app é só para o Brasil.
  // Mantidos como campos porque o schema de user_profiles exige os dois.
  static const String currency = 'BRL';
  static const String currencySymbol = 'R\$';

  // Step 1 — Occupation
  final RxString occupation = ''.obs;

  // Step 2 — Monthly budget
  final RxDouble monthlyBudget = 0.0.obs;
  final TextEditingController budgetController = TextEditingController();

  // Step 3 — Categories
  final RxList<String> selectedCategories = <String>[].obs;

  final RxBool isSaving = false.obs;

  @override
  void onClose() {
    pageController.dispose();
    budgetController.dispose();
    super.onClose();
  }

  void selectOccupation(String o) => occupation.value = o;

  void toggleCategory(String cat) {
    if (selectedCategories.contains(cat)) {
      selectedCategories.remove(cat);
    } else {
      selectedCategories.add(cat);
    }
  }

  void nextStep() {
    if (currentStep.value < totalSteps - 1) {
      currentStep.value++;
      pageController.animateToPage(
        currentStep.value,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    } else {
      _save();
    }
  }

  void previousStep() {
    if (currentStep.value > 0) {
      currentStep.value--;
      pageController.animateToPage(
        currentStep.value,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _save() => audited('concluir_onboarding', () async {
    isSaving.value = true;
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) {
        Get.offAllNamed(Routes.LOGIN);
        return;
      }

      final budget = double.tryParse(
              budgetController.text.replaceAll(',', '').trim()) ??
          0.0;

      await supabaseC.from('user_profiles').upsert({
        'user_id': userId,
        'currency': currency,
        'currency_symbol': currencySymbol,
        'occupation': occupation.value,
        'monthly_budget': budget,
        'selected_categories': selectedCategories.toList(),
        'onboarding_complete': true,
      });

      // O diagnóstico é a continuação natural: o onboarding cobre só ~20% do
      // que o PRD pede. Quem não quiser preencher agora usa o "Pular" de lá.
      Get.offAllNamed(Routes.DIAGNOSIS);
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('Onboarding save error: $e');
      CustomToast.errorToast('Erro', 'Não foi possível salvar. Tente de novo.');
    } finally {
      isSaving.value = false;
    }
  });

  Future<void> skip() => audited('pular_onboarding', () async {
    isSaving.value = true;
    try {
      final userId = supabaseC.auth.currentUser?.id;
      if (userId == null) {
        Get.offAllNamed(Routes.LOGIN);
        return;
      }
      await supabaseC.from('user_profiles').upsert({
        'user_id': userId,
        'currency': currency,
        'currency_symbol': currencySymbol,
        'occupation': occupation.value,
        'monthly_budget': 0.0,
        'selected_categories': <String>[],
        'onboarding_complete': true,
      });
      Get.offAll(() => const BottomNav());
    } catch (e) {
      AuditLogger.marcarFalha(e);
      debugPrint('Onboarding skip error: $e');
      Get.offAll(() => const BottomNav());
    } finally {
      isSaving.value = false;
    }
  });
}

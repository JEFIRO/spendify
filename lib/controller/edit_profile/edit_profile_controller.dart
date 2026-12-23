import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/main.dart';
import 'package:spendify/view/shared/acao_imediata.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class EditProfileController extends GetxController with LeDoBanco {
  final RxString currency = 'BRL'.obs;
  final RxString currencySymbol = 'R\$'.obs;
  final RxString occupation = ''.obs;
  final RxDouble monthlyBudget = 0.0.obs;
  final RxList<String> selectedCategories = <String>[].obs;
  final TextEditingController budgetController = TextEditingController();

  @override
  final RxBool carregando = true.obs;

  /// O que a leitura pôs no campo do orçamento.
  var _orcamentoLido = '';
  var _escolheu = false;

  /// A tela abre com o que já se sabia, e a conferência chega depois: ela não
  /// pode passar por cima do que a pessoa está preenchendo.
  bool get _mexeu => _escolheu || budgetController.text != _orcamentoLido;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  @override
  void onClose() {
    budgetController.dispose();
    super.onClose();
  }

  @override
  Future<Mostrar> ler() async {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null) return () {};
    final data = await HomeController.preferenciasDe(userId);
    return () {
      if (data == null || _mexeu) return;
      currency.value = 'BRL'; // app é só BRL
      currencySymbol.value = 'R\$';
      occupation.value = data['occupation'] ?? '';
      monthlyBudget.value = (data['monthly_budget'] as num?)?.toDouble() ?? 0.0;
      selectedCategories.value =
          List<String>.from(data['selected_categories'] ?? []);

      final budget = monthlyBudget.value;
      _orcamentoLido = budget > 0 ? budget.toStringAsFixed(0) : '';
      budgetController.text = _orcamentoLido;
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não foi possível ler suas preferências.');

  void selectOccupation(String o) {
    _escolheu = true;
    occupation.value = o;
  }

  void toggleCategory(String cat) {
    _escolheu = true;
    if (selectedCategories.contains(cat)) {
      selectedCategories.remove(cat);
    } else {
      selectedCategories.add(cat);
    }
  }

  /// Vale no toque: a tela fecha com as preferências já no Início, e a gravação
  /// corre por trás.
  void save() {
    final userId = supabaseC.auth.currentUser?.id;
    if (userId == null || _salvou || esperando) return;
    _salvou = true;
    final budget =
        double.tryParse(budgetController.text.replaceAll(',', '').trim()) ??
            0.0;
    Get.back();
    _gravar({
      'user_id': userId,
      'currency': currency.value,
      'currency_symbol': currencySymbol.value,
      'occupation': occupation.value,
      'monthly_budget': budget,
      'selected_categories': selectedCategories.toList(),
      'onboarding_complete': true,
    });
  }

  /// O segundo toque chega com a tela já saindo.
  var _salvou = false;

  static Future<void> _gravar(Map<String, dynamic> preferencias) async {
    final desfazer = _levarAoInicio(preferencias);
    try {
      await telaJaMudou(() => audited('salvar_preferencias',
              () => supabaseC.from('user_profiles').upsert(preferencias)))
          .timeout(const Duration(seconds: 20));
      CustomToast.successToast('Salvo', 'Preferências atualizadas');
    } catch (e) {
      debugPrint('EditProfile save error: $e');
      desfazer();
      avisarFalha(e, 'Não foi possível salvar suas preferências.',
          repetir: () => _gravar(preferencias));
    }
  }

  /// Sync preferences to HomeController so UI updates immediately. Devolve como
  /// voltar ao que era.
  static VoidCallback _levarAoInicio(Map<String, dynamic> p) {
    if (!Get.isRegistered<HomeController>()) return () {};
    final hc = Get.find<HomeController>();
    void por(String simbolo, double orcamento, List<String> categorias,
        String ocupacao) {
      hc.currencySymbol.value = simbolo;
      hc.monthlyBudget.value = orcamento;
      hc.selectedCategories.value = categorias;
      hc.occupation.value = ocupacao;
    }

    final (simbolo, orcamento, categorias, ocupacao) = (
      hc.currencySymbol.value,
      hc.monthlyBudget.value,
      hc.selectedCategories.toList(),
      hc.occupation.value,
    );
    por(p['currency_symbol'], p['monthly_budget'], p['selected_categories'],
        p['occupation']);
    return () => por(simbolo, orcamento, categorias, ocupacao);
  }
}

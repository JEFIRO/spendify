// O estado da tela de Receitas (e de Despesas: é a mesma tela).
//
// O mês NÃO mora aqui. Quem manda é o SelectedMonthController, o mesmo da
// tela inicial: esta lista o escuta e, quando o cliente troca o mês aqui,
// escreve lá. Assim trocar o mês num lugar troca nos dois, sem sincronismo
// manual e sem duas verdades.

import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/settlement.dart';

class EntryListController extends GetxController {
  EntryListController({
    required this.tipo,
    TransactionRepository? repo,
    SelectedMonthController? mes,
  })  : _repo = repo ?? TransactionRepository(),
        _mes = mes ??
            (Get.isRegistered<SelectedMonthController>()
                ? Get.find<SelectedMonthController>()
                : Get.put(SelectedMonthController()));

  final TransactionType tipo;
  final TransactionRepository _repo;
  final SelectedMonthController _mes;

  /// Chaves das preferências de vencidas.
  static const chaveSempreVencidas = 'sempre_listar_vencidas';
  static const chaveBannerVencidas = 'banner_vencidas_oculto';

  final carregando = false.obs;
  final linhas = <TransactionModel>[].obs;

  /// As que vieram de antes do mês exibido. Separadas porque é delas que o
  /// banner fala, e porque a data delas se escreve com o mês junto.
  final deOutrosMeses = <String>{}.obs;

  final sempreVencidas = true.obs;
  final bannerOculto = false.obs;

  final busca = ''.obs;
  final filtroCategoria = RxnString();
  final filtroSubcategoria = RxnString();

  DateTime get mesSelecionado => _mes.mesSelecionado.value;
  SelectedMonthController get mes => _mes;

  @override
  void onInit() {
    super.onInit();
    _lerPreferencias();
    // Trocar o mês em qualquer tela recarrega esta lista.
    ever(_mes.mesSelecionado, (_) => carregar());
  }

  Future<void> _lerPreferencias() async {
    final prefs = await SharedPreferences.getInstance();
    sempreVencidas.value = prefs.getBool(chaveSempreVencidas) ?? true;
    bannerOculto.value = prefs.getBool(chaveBannerVencidas) ?? false;
    await carregar();
  }

  Future<void> definirSempreVencidas(bool valor) async {
    sempreVencidas.value = valor;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chaveSempreVencidas, valor);
    await carregar();
  }

  Future<void> esconderBanner() async {
    bannerOculto.value = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(chaveBannerVencidas, true);
  }

  // ── Carga ────────────────────────────────────────────────────────────────

  Future<void> carregar() async {
    carregando.value = true;
    final alvo = mesSelecionado;
    try {
      final doMes = await _repo.doMes(mes: alvo, tipo: tipo.valorNoBanco);
      var atrasadas = <TransactionModel>[];
      if (sempreVencidas.value) {
        atrasadas =
            await _repo.vencidasAntesDe(mes: alvo, tipo: tipo.valorNoBanco);
      }

      // O mês pode ter mudado enquanto a consulta estava no ar.
      if (alvo != mesSelecionado) return;

      deOutrosMeses.assignAll({for (final t in atrasadas) t.id!});
      final tudo = [...atrasadas, ...doMes]
        ..sort((a, b) => b.date.compareTo(a.date));
      linhas.assignAll(tudo);
    } finally {
      carregando.value = false;
    }
  }

  /// Depois de efetivar ou editar: a linha pode ter mudado de mês, então a
  /// lista inteira é relida — e a tela inicial junto, pelo mesmo controlador.
  Future<void> recarregarTudo() async {
    await carregar();
    await _mes.carregar();
  }

  // ── O que a tela mostra ──────────────────────────────────────────────────

  List<TransactionModel> get visiveis {
    final termo = busca.value.trim().toLowerCase();
    return linhas.where((t) {
      if (filtroCategoria.value != null &&
          t.category != filtroCategoria.value) {
        return false;
      }
      if (filtroSubcategoria.value != null &&
          (t.subcategory ?? 'Outros') != filtroSubcategoria.value) {
        return false;
      }
      if (termo.isEmpty) return true;
      return t.description.toLowerCase().contains(termo) ||
          t.category.toLowerCase().contains(termo) ||
          (t.subcategory ?? '').toLowerCase().contains(termo);
    }).toList();
  }

  /// A soma que vai no subtítulo: o que está listado, como está listado.
  /// Reembolso fica de fora — ele não é receita, é devolução.
  double get total => visiveis
      .where((t) => !t.isRefund)
      .fold<double>(0, (acc, t) => acc + t.amount);

  bool get temVencidasDeAntes =>
      visiveis.any((t) => deOutrosMeses.contains(t.id));

  bool get mostrarBanner =>
      !bannerOculto.value && sempreVencidas.value && temVencidasDeAntes;

  bool ehDeOutroMes(TransactionModel t) => deOutrosMeses.contains(t.id);

  Situacao situacaoDa(TransactionModel t, DateTime hoje) => situacaoDe(
        confirmada: t.confirmationStatus == 'confirmed',
        vencimento: t.dueDate ?? t.date,
        hoje: hoje,
      );

  void filtrarPorCategoria(String? c) {
    filtroCategoria.value = filtroCategoria.value == c ? null : c;
  }

  void filtrarPorSubcategoria(String? s) {
    filtroSubcategoria.value = filtroSubcategoria.value == s ? null : s;
  }

  void limparFiltros() {
    filtroCategoria.value = null;
    filtroSubcategoria.value = null;
    busca.value = '';
  }
}

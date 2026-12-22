import 'package:get/get.dart';

import '../data/repositories/plan_repository.dart';
import '../model/plano.dart';

/// O plano do cliente, vivo durante a sessão.
///
/// Fica em `Get.put(permanent: true)` porque várias telas perguntam a mesma
/// coisa — a de relatório, a de importação, o perfil — e nenhuma delas deveria
/// ir ao banco por conta própria para descobrir.
class PlanController extends GetxController {
  PlanController({PlanRepository? repo}) : _repo = repo ?? const PlanRepository();

  final PlanRepository _repo;

  final plano = Plano.gratuito.obs;
  final carregando = false.obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      plano.value = await _repo.meu();
    } finally {
      carregando.value = false;
    }
  }

  bool get podeExportar => plano.value.exporta;
  bool get temProfissional => plano.value.temProfissional;
  int? get limiteCsvMes => plano.value.limiteCsvMes;
}

/// Atalho para quem só precisa perguntar, sem registrar nada.
PlanController planoAtual() => Get.isRegistered<PlanController>()
    ? Get.find<PlanController>()
    : Get.put(PlanController(), permanent: true);

import 'package:get/get.dart';

import '../data/repositories/plan_repository.dart';
import '../model/plano.dart';
import '../services/cache_de_leitura.dart';
import 'le_do_banco.dart';

/// O plano do cliente, vivo durante a sessão.
///
/// Fica em `Get.put(permanent: true)` porque várias telas perguntam a mesma
/// coisa — a de relatório, a de importação, o perfil — e nenhuma delas deveria
/// ir ao banco por conta própria para descobrir.
class PlanController extends GetxController with LeDoBanco {
  PlanController({PlanRepository? repo}) : _repo = repo ?? const PlanRepository();

  final PlanRepository _repo;

  final plano = Plano.gratuito.obs;
  @override
  final carregando = false.obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  @override
  Future<Mostrar> ler() async {
    final lido = await _repo.meu();
    // Sem resposta o repositório diz "gratuito". Quem já se sabe que paga não
    // perde o plano porque a internet caiu.
    if (LeituraDeTela.faltou) return () {};
    return () => plano.value = lido;
  }

  @override
  void limpar() {
    super.limpar();
    plano.value = Plano.gratuito;
  }

  bool get podeExportar => plano.value.exporta;
  bool get temProfissional => plano.value.temProfissional;
  int? get limiteCsvMes => plano.value.limiteCsvMes;
}

/// Atalho para quem só precisa perguntar, sem registrar nada.
PlanController planoAtual() => Get.isRegistered<PlanController>()
    ? Get.find<PlanController>()
    : Get.put(PlanController(), permanent: true);

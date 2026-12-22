import 'package:flutter/foundation.dart';
import '../../data/repositories/privacy_repository.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/month_closure_repository.dart';
import 'package:spendify/data/repositories/professional_repository.dart';
import 'package:spendify/model/professional_models.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class ProfessionalController extends GetxController {
  final _repo = ProfessionalRepository();
  final _fechamento = MonthClosureRepository();

  final carregando = false.obs;
  final clientes = <ClientOverview>[].obs;

  /// Quem está esperando revisão aparece primeiro: é o que o profissional
  /// abriu o app para fazer.
  List<ClientOverview> get fila =>
      clientes.where((c) => c.esperaRevisao).toList();

  List<ClientOverview> get demais =>
      clientes.where((c) => !c.esperaRevisao).toList();

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      clientes.value = await _repo.clientes();
    } catch (e) {
      debugPrint('ProfessionalController.carregar: $e');
      CustomToast.errorToast('Erro', 'Não consegui carregar seus clientes.');
    } finally {
      carregando.value = false;
    }
  }

  Future<void> aprovar(
    ClientOverview c,
    DateTime mes, {
    String? pontosIdentificados,
    String? planoDeAcoes,
  }) async {
    try {
      await _fechamento.aprovar(
        clientId: c.clientId,
        mes: mes,
        pontosIdentificados: pontosIdentificados,
        planoDeAcoes: planoDeAcoes,
      );
      // Aprovar um mês é ação sensível: fica registrado quem aprovou e
      // quando. `actor_id` sai de auth.uid(), então a aprovação do
      // profissional não é atribuída ao cliente.
      await const PrivacyRepository().registrar(
        acao: 'aprovou_mes',
        entidade: 'month_closures',
        userId: c.clientId,
        depois: {'status': 'approved', 'mes': mes.toIso8601String()},
      );
      await _recarregar(c.clientId);
      CustomToast.successToast('Aprovado',
          'O mês de ${c.name} foi aprovado e o relatório liberado.');
    } catch (e) {
      debugPrint('ProfessionalController.aprovar: $e');
      CustomToast.errorToast('Não consegui aprovar', e.toString());
    }
  }

  Future<void> pedirComplementacao(
    ClientOverview c,
    DateTime mes,
    String nota,
  ) async {
    if (nota.trim().isEmpty) {
      CustomToast.errorToast('Diga o que falta',
          'Sem dizer o que falta, o cliente não sabe o que fazer.');
      return;
    }
    try {
      await _fechamento.pedirComplementacao(
        clientId: c.clientId,
        mes: mes,
        nota: nota.trim(),
      );
      await _recarregar(c.clientId);
      CustomToast.successToast('Pedido enviado',
          '${c.name} voltou a poder editar o mês.');
    } catch (e) {
      debugPrint('ProfessionalController.pedirComplementacao: $e');
      CustomToast.errorToast('Não consegui enviar', e.toString());
    }
  }

  /// A lista e a ficha que está aberta por cima dela. Sem a segunda, "Esperando
  /// sua revisão" continuava na tela depois de respondido.
  Future<void> _recarregar(String clientId) async {
    await carregar();
    if (Get.isRegistered<ClientDetailController>(tag: clientId)) {
      await Get.find<ClientDetailController>(tag: clientId).carregar();
    }
  }
}

/// Ficha de um cliente: categorias, histórico e anotações.
class ClientDetailController extends GetxController {
  final String clientId;
  ClientDetailController(this.clientId);

  final _repo = ProfessionalRepository();

  final carregando = false.obs;
  final cliente = Rxn<ClientOverview>();
  final categorias = <({String categoria, double total})>[].obs;
  final historico =
      <({DateTime mes, double receita, double despesa, double margem})>[].obs;
  final anotacoes = <ProfessionalNote>[].obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      final c = await _repo.cliente(clientId);
      cliente.value = c;
      categorias.value =
          await _repo.porCategoria(clientId, c?.mes ?? DateTime.now());
      historico.value = await _repo.comparacaoMensal(clientId);
      anotacoes.value = await _repo.anotacoes(clientId);
    } catch (e) {
      debugPrint('ClientDetailController.carregar: $e');
      CustomToast.errorToast('Erro', 'Não consegui carregar a ficha.');
    } finally {
      carregando.value = false;
    }
  }

  Future<void> anotar(String texto) async {
    if (texto.trim().isEmpty) return;
    try {
      await _repo.anotar(clientId, texto.trim());
      anotacoes.value = await _repo.anotacoes(clientId);
    } catch (e) {
      debugPrint('ClientDetailController.anotar: $e');
      CustomToast.errorToast('Não consegui salvar', e.toString());
    }
  }

  Future<void> apagarAnotacao(ProfessionalNote n) async {
    if (n.id == null) return;
    try {
      await _repo.apagarAnotacao(n.id!);
      anotacoes.removeWhere((x) => x.id == n.id);
    } catch (e) {
      debugPrint('ClientDetailController.apagarAnotacao: $e');
      CustomToast.errorToast('Não consegui apagar', e.toString());
    }
  }
}

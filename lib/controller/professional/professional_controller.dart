import 'dart:async';

import 'package:flutter/foundation.dart';
import '../../data/repositories/privacy_repository.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/month_closure_repository.dart';
import 'package:spendify/data/repositories/professional_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/professional_models.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';
import 'package:uuid/uuid.dart';

class ProfessionalController extends GetxController with LeDoBanco {
  final _repo = ProfessionalRepository();
  final _fechamento = MonthClosureRepository();

  @override
  final carregando = false.obs;
  final clientes = <ClientOverview>[].obs;

  /// Clientes cuja revisão está sendo gravada: a ficha mostra isso no toque, em
  /// vez de parecer parada até o banco responder.
  final respondendo = <String>{}.obs;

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

  /// Vinculados que ainda não autorizaram o acompanhamento. Só a conta: sem o
  /// aceite, nem o nome deles o banco mostra.
  final semAutorizacao = 0.obs;

  @override
  Future<Mostrar> ler() async {
    final (lidos, vinculados) =
        await (_repo.clientes(), _repo.vinculados()).wait;
    return () {
      clientes.assignAll(lidos);
      final vistos = {for (final c in lidos) c.clientId};
      semAutorizacao.value = vinculados.difference(vistos).length;
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não consegui carregar seus clientes.');

  Future<void> aprovar(
    ClientOverview c,
    DateTime mes, {
    String? pontosIdentificados,
    String? planoDeAcoes,
  }) async {
    respondendo.add(c.clientId);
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
      unawaited(const PrivacyRepository().registrar(
        acao: 'aprovou_mes',
        entidade: 'month_closures',
        userId: c.clientId,
        depois: {'status': 'approved', 'mes': mes.toIso8601String()},
      ));
      CustomToast.successToast('Aprovado',
          'O mês de ${c.name} foi aprovado e o relatório liberado.');
      await _recarregar(c.clientId);
    } catch (e) {
      debugPrint('ProfessionalController.aprovar: $e');
      CustomToast.errorToast('Não consegui aprovar', e.toString());
    } finally {
      respondendo.remove(c.clientId);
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
    respondendo.add(c.clientId);
    try {
      await _fechamento.pedirComplementacao(
        clientId: c.clientId,
        mes: mes,
        nota: nota.trim(),
      );
      CustomToast.successToast('Pedido enviado',
          '${c.name} voltou a poder editar o mês.');
      await _recarregar(c.clientId);
    } catch (e) {
      debugPrint('ProfessionalController.pedirComplementacao: $e');
      CustomToast.errorToast('Não consegui enviar', e.toString());
    } finally {
      respondendo.remove(c.clientId);
    }
  }

  /// Reabre um mês que já estava aprovado.
  Future<void> reabrir(
      String clientId, String nome, DateTime mes, String nota) async {
    respondendo.add(clientId);
    try {
      await _fechamento.reabrirAprovado(
          clientId: clientId, mes: mes, nota: nota);
      // Tira do ar um relatório que o cliente já podia ter lido: fica
      // registrado quem fez e quando, como na aprovação.
      unawaited(const PrivacyRepository().registrar(
        acao: 'reabriu_mes',
        entidade: 'month_closures',
        userId: clientId,
        antes: {'status': 'approved'},
        depois: {'status': 'changes_requested', 'mes': mes.toIso8601String()},
      ));
      CustomToast.successToast(
          'Mês reaberto', '$nome voltou a poder editar o mês.');
      await _recarregar(clientId);
    } catch (e) {
      debugPrint('ProfessionalController.reabrir: $e');
      CustomToast.errorToast(
          'Não consegui reabrir', 'Tente de novo em instantes.');
    } finally {
      respondendo.remove(clientId);
    }
  }

  /// A lista e a ficha que está aberta por cima dela. Sem a segunda, "Esperando
  /// sua revisão" continuava na tela depois de respondido.
  Future<void> _recarregar(String clientId) => Future.wait([
        carregar(),
        if (Get.isRegistered<ClientDetailController>(tag: clientId))
          Get.find<ClientDetailController>(tag: clientId).carregar(),
      ]);
}

/// Ficha de um cliente: categorias, histórico e anotações.
class ClientDetailController extends GetxController with LeDoBanco {
  final String clientId;
  ClientDetailController(this.clientId);

  final _repo = ProfessionalRepository();

  @override
  final carregando = false.obs;
  final cliente = Rxn<ClientOverview>();
  final categorias = <({String categoria, double total})>[].obs;
  final historico =
      <({DateTime mes, double receita, double despesa, double margem})>[].obs;
  final anotacoes = <ProfessionalNote>[].obs;

  @override
  void onInit() {
    super.onInit();
    // A lista de onde se vem já tem o resumo deste cliente: a ficha abre com ele.
    if (Get.isRegistered<ProfessionalController>()) {
      cliente.value = Get.find<ProfessionalController>()
          .clientes
          .firstWhereOrNull((c) => c.clientId == clientId);
    }
    carregar();
  }

  @override
  Future<Mostrar> ler() async {
    // O mês em revisão quase nunca muda com a ficha aberta: as categorias dele
    // não esperam por ela.
    final palpite = cliente.value?.mes ?? DateTime.now();
    final (c, doPalpite, historico, anotacoes) = await (
      _repo.cliente(clientId),
      _repo.porCategoria(clientId, palpite),
      _repo.comparacaoMensal(clientId),
      _repo.anotacoes(clientId),
    ).wait;
    final mes = c?.mes ?? palpite;
    final categorias = mes.year == palpite.year && mes.month == palpite.month
        ? doPalpite
        : await _repo.porCategoria(clientId, mes);
    return () {
      cliente.value = c;
      this.categorias.assignAll(categorias);
      this.historico.assignAll(historico);
      this.anotacoes.assignAll(anotacoes);
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não consegui carregar a ficha.');

  Future<void> anotar(String texto) async {
    if (texto.trim().isEmpty) return;
    final nova = ProfessionalNote(
      id: const Uuid().v4(),
      professionalId: supabaseC.auth.currentUser!.id,
      clientId: clientId,
      body: texto.trim(),
      createdAt: DateTime.now(),
    );
    await mudar(
      anotacoes,
      (atual) => [nova, ...atual],
      gravar: () => _repo.anotar(nova),
      falhou: 'Não consegui salvar a anotação.',
    );
  }

  Future<void> apagarAnotacao(ProfessionalNote n) async {
    if (n.id == null) return;
    await mudar(
      anotacoes,
      (atual) => [
        for (final x in atual)
          if (x.id != n.id) x,
      ],
      gravar: () => _repo.apagarAnotacao(n.id!),
      falhou: 'Não consegui apagar a anotação.',
    );
  }
}

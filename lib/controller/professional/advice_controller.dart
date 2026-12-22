import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/advice_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/advice_models.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

/// Recomendações e reuniões de um cliente, do lado do profissional.
class AdviceController extends GetxController {
  final String clientId;
  AdviceController(this.clientId, {this.mes});

  /// O mês em revisão: é no relatório dele que a recomendação aparece.
  final DateTime? mes;

  final _repo = AdviceRepository();

  final carregando = false.obs;
  final recomendacoes = <Recommendation>[].obs;
  final reunioes = <Meeting>[].obs;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      recomendacoes.value = await _repo.recomendacoes(clientId);
      reunioes.value = await _repo.reunioes(clientId);
    } catch (e) {
      debugPrint('AdviceController.carregar: $e');
      CustomToast.errorToast('Erro', 'Não consegui carregar as recomendações.');
    } finally {
      carregando.value = false;
    }
  }

  Future<void> recomendar(String titulo, String corpo) async {
    if (titulo.trim().isEmpty) {
      CustomToast.errorToast(
          'Falta o título', 'Diga em uma linha o que você recomenda.');
      return;
    }
    try {
      await _repo.recomendar(
          clientId: clientId, titulo: titulo, corpo: corpo, mes: mes);
      await carregar();
      CustomToast.successToast(
          'Enviado', 'A recomendação foi para o cliente decidir.');
    } catch (e) {
      debugPrint('AdviceController.recomendar: $e');
      CustomToast.errorToast('Não consegui enviar', e.toString());
    }
  }

  /// Retirar só vale enquanto ninguém decidiu — o banco recusa o resto.
  Future<void> retirar(Recommendation r) async {
    if (r.id == null) return;
    try {
      await _repo.retirar(r.id!);
      recomendacoes.removeWhere((x) => x.id == r.id);
    } catch (e) {
      debugPrint('AdviceController.retirar: $e');
      CustomToast.errorToast('Não consegui retirar',
          'Uma recomendação já decidida fica no histórico.');
    }
  }

  Future<void> concluir(Recommendation r) async {
    if (r.id == null) return;
    try {
      await _repo.decidir(id: r.id!, para: AdviceStatus.done);
      await carregar();
    } catch (e) {
      debugPrint('AdviceController.concluir: $e');
      CustomToast.errorToast('Não consegui concluir', e.toString());
    }
  }

  Future<void> marcar(DateTime quando, String obs, String link) async {
    try {
      await _repo.marcar(
          clientId: clientId, quando: quando, observacoes: obs, link: link);
      await carregar();
      CustomToast.successToast('Marcado', 'A reunião aparece para o cliente.');
    } catch (e) {
      debugPrint('AdviceController.marcar: $e');
      CustomToast.errorToast('Não consegui marcar', e.toString());
    }
  }

  Future<void> desmarcar(Meeting m) async {
    if (m.id == null) return;
    try {
      await _repo.desmarcar(m.id!);
      reunioes.removeWhere((x) => x.id == m.id);
    } catch (e) {
      debugPrint('AdviceController.desmarcar: $e');
      CustomToast.errorToast('Não consegui desmarcar', e.toString());
    }
  }

  Future<void> concluirReuniao(Meeting m) async {
    if (m.id == null) return;
    try {
      await _repo.mudarEstado(m.id!, 'done');
      await carregar();
    } catch (e) {
      debugPrint('AdviceController.concluirReuniao: $e');
      CustomToast.errorToast('Não consegui', e.toString());
    }
  }
}

/// O mesmo conteúdo visto pelo cliente, onde ele é quem decide.
class MyAdviceController extends GetxController {
  final _repo = AdviceRepository();

  final carregando = false.obs;
  final recomendacoes = <Recommendation>[].obs;
  final reunioes = <Meeting>[].obs;

  /// Quantas esperam a decisão dele — vira o número no Perfil.
  int get aDecidir =>
      recomendacoes.where((r) => r.status.esperaDecisao).length;

  /// A próxima que ainda vai acontecer.
  Meeting? get proxima {
    final futuras = reunioes
        .where((m) => m.status == 'scheduled' && !m.jaPassou)
        .toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return futuras.isEmpty ? null : futuras.first;
  }

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    if (supabaseC.auth.currentUser == null) return;
    carregando.value = true;
    try {
      recomendacoes.value = await _repo.minhasRecomendacoes();
      reunioes.value = await _repo.minhasReunioes();
    } catch (e) {
      debugPrint('MyAdviceController.carregar: $e');
    } finally {
      carregando.value = false;
    }
  }

  Future<void> decidir(Recommendation r, AdviceStatus para,
      [String? nota]) async {
    if (r.id == null) return;
    try {
      await _repo.decidir(id: r.id!, para: para, nota: nota);
      await carregar();
      CustomToast.successToast(
        para == AdviceStatus.accepted ? 'Combinado' : 'Anotado',
        para == AdviceStatus.accepted
            ? 'Seu profissional vê que você topou.'
            : 'Dispensar é resposta: ele vê o motivo e segue daí.',
      );
    } catch (e) {
      debugPrint('MyAdviceController.decidir: $e');
      CustomToast.errorToast('Não consegui registrar', e.toString());
    }
  }

  Future<void> anotar(Meeting m, String texto) async {
    if (m.id == null || texto.trim().isEmpty) return;
    try {
      await _repo.anotarNaReuniao(m.id!, texto);
      await carregar();
    } catch (e) {
      debugPrint('MyAdviceController.anotar: $e');
      CustomToast.errorToast('Não consegui salvar', e.toString());
    }
  }
}

/// Uma instância só, para o contador do Perfil não ficar preso a outra.
MyAdviceController myAdviceController() =>
    Get.isRegistered<MyAdviceController>()
        ? Get.find<MyAdviceController>()
        : Get.put(MyAdviceController());

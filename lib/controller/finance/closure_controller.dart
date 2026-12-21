import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/month_closure_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class ClosureController extends GetxController {
  final _repo = MonthClosureRepository();
  final _tx = TransactionRepository();

  final carregando = false.obs;
  final enviando = false.obs;

  /// Qual mês está em foco. Começa no corrente.
  final mes = DateTime(DateTime.now().year, DateTime.now().month, 1).obs;

  final fechamento = Rxn<MonthClosure>();
  final historico = <MonthClosure>[].obs;

  /// Pendentes do mês em foco. Encerrar com pendente é encerrar pela metade:
  /// aquilo não entrou em nada, e o profissional revisaria um mês incompleto
  /// sem saber disso.
  final pendentesDoMes = <TransactionModel>[].obs;

  ClosureStatus get status => fechamento.value?.status ?? ClosureStatus.open;
  bool get editavel => status.editavel;
  bool get podeEncerrar => editavel && !enviando.value;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      fechamento.value = await _repo.doMes(mes.value);
      historico.value = await _repo.historico();

      final todas = await _tx.pending();
      pendentesDoMes.value = todas
          .where((t) =>
              t.date.year == mes.value.year && t.date.month == mes.value.month)
          .toList();
    } catch (e) {
      debugPrint('ClosureController.carregar: $e');
      CustomToast.errorToast('Erro', 'Não consegui ler o fechamento.');
    } finally {
      carregando.value = false;
    }
  }

  void irPara(DateTime novo) {
    mes.value = DateTime(novo.year, novo.month, 1);
    carregar();
  }

  void mesAnterior() => irPara(DateTime(mes.value.year, mes.value.month - 1, 1));

  void proximoMes() {
    final alvo = DateTime(mes.value.year, mes.value.month + 1, 1);
    final agora = DateTime.now();
    // Não adianta encerrar mês que ainda não começou.
    if (alvo.isAfter(DateTime(agora.year, agora.month, 1))) return;
    irPara(alvo);
  }

  bool get eMesCorrente {
    final agora = DateTime.now();
    return mes.value.year == agora.year && mes.value.month == agora.month;
  }

  Future<void> encerrar() async {
    if (!podeEncerrar) return;

    enviando.value = true;
    try {
      await _repo.encerrar(mes.value);
      await carregar();
      CustomToast.successToast('Mês encerrado',
          'Seu profissional foi avisado. Até a revisão, este mês não aceita '
          'mudanças.');
    } catch (e) {
      debugPrint('ClosureController.encerrar: $e');
      CustomToast.errorToast('Não consegui encerrar', e.toString());
    } finally {
      enviando.value = false;
    }
  }
}

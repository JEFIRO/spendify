import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/controller/le_do_banco.dart';
import 'package:spendify/data/repositories/month_closure_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/model/month_closure_model.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

class ClosureController extends GetxController with LeDoBanco {
  final _repo = MonthClosureRepository();
  final _tx = TransactionRepository();

  @override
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

  /// Enquanto o mês novo não chega, a tela ainda tem o estado do outro, e com
  /// ele daria para encerrar um mês já aprovado.
  bool get podeEncerrar =>
      editavel && !enviando.value && fechamento.value?.month == mes.value;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  @override
  DateTime get assunto => mes.value;

  @override
  Future<Mostrar> ler() async {
    final alvo = mes.value;
    final (doMes, historico, pendentes) =
        await (_repo.doMes(alvo), _repo.historico(), _tx.pending()).wait;
    return () {
      fechamento.value = doMes;
      this.historico.assignAll(historico);
      pendentesDoMes.assignAll(pendentes.where(
          (t) => t.date.year == alvo.year && t.date.month == alvo.month));
    };
  }

  @override
  void aoFalhar(Object erro) =>
      CustomToast.errorToast('Erro', 'Não consegui ler o fechamento.');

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

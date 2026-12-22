import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:spendify/data/repositories/report_repository.dart';
import 'package:spendify/model/month_report_model.dart';

/// O relatório de um mês.
///
/// Serve aos dois lados: o cliente lendo o próprio mês, e o profissional
/// lendo o de um cliente — a diferença é só o `clientId`. Quem decide se a
/// leitura é permitida é a RLS, e quem decide se o relatório existe é a
/// função no banco. Aqui não há nenhuma das duas regras repetida.
class ReportController extends GetxController {
  ReportController({this.clientId, DateTime? mes})
      : mes = _primeiroDia(mes ?? DateTime.now()).obs;

  static DateTime _primeiroDia(DateTime d) => DateTime(d.year, d.month);

  /// Nulo = o próprio usuário.
  final String? clientId;

  final _repo = ReportRepository();

  final relatorio = Rxn<MonthReport>();
  final carregando = false.obs;

  /// Abre no corrente, a não ser que quem chamou peça outro.
  final Rx<DateTime> mes;

  @override
  void onInit() {
    super.onInit();
    carregar();
  }

  Future<void> carregar() async {
    carregando.value = true;
    try {
      relatorio.value = await _repo.doMes(mes.value, userId: clientId);
    } catch (e) {
      debugPrint('ReportController.carregar: $e');
      relatorio.value = null;
    } finally {
      carregando.value = false;
    }
  }

  void mesAnterior() {
    mes.value = DateTime(mes.value.year, mes.value.month - 1);
    carregar();
  }

  void proximoMes() {
    if (eMesCorrente) return;
    mes.value = DateTime(mes.value.year, mes.value.month + 1);
    carregar();
  }

  bool get eMesCorrente {
    final hoje = DateTime.now();
    return mes.value.year == hoje.year && mes.value.month == hoje.month;
  }
}

import 'package:spendify/main.dart';
import 'package:spendify/model/month_report_model.dart';

/// Relatório mensal.
///
/// Uma chamada só, para a função `month_report` da migração 0025. A decisão
/// de liberar ou não é dela, não daqui: este repositório nem sabe quais
/// estados existem. Se um dia a regra mudar, muda no banco e esta classe
/// continua correta sem ser tocada.
class ReportRepository {
  String get _uid => supabaseC.auth.currentUser!.id;

  static String _mes(DateTime d) =>
      DateTime(d.year, d.month, 1).toIso8601String().split('T').first;

  /// O relatório de um mês. Passe `userId` para ler o de um cliente — a RLS
  /// decide se você pode.
  Future<MonthReport> doMes(DateTime mes, {String? userId}) async {
    final resposta = await supabaseC.rpc('month_report', params: {
      'p_user': userId ?? _uid,
      'p_month': _mes(mes),
    });
    return MonthReport.fromJson(Map<String, dynamic>.from(resposta as Map));
  }
}

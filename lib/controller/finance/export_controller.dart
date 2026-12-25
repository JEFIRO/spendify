import 'package:get/get.dart';
import 'package:printing/printing.dart';

import 'package:spendify/auditoria/audit_logger.dart';
import '../../data/repositories/plan_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../model/month_report_model.dart';
import '../../model/plano.dart';
import '../../services/pdf_report_service.dart';
import '../../widgets/toast/custom_toast.dart';

/// Exporta o mês em PDF.
///
/// O gate do critério 13 está aqui e no banco, não no botão. Esconder o botão
/// é cortesia com quem não tem o plano; recusar a exportação é a regra. Quem
/// chamasse este controller por outro caminho receberia a mesma recusa.
class ExportController extends GetxController {
  ExportController({
    TransactionRepository? tx,
    PlanRepository? planos,
  })  : _tx = tx ?? TransactionRepository(),
        _planos = planos ?? const PlanRepository();

  final TransactionRepository _tx;
  final PlanRepository _planos;

  final exportando = false.obs;

  /// Gera o PDF e abre o menu de compartilhar/salvar do sistema.
  ///
  /// [clientId] nulo = o próprio usuário. [nome] é quem aparece no cabeçalho.
  Future<void> exportar({
    required MonthReport relatorio,
    required String nome,
    String? clientId,
  }) => audited('exportar_pdf', () async {
    if (exportando.value) return;
    exportando.value = true;
    try {
      final (Plano plano, transacoes) = await (
        _planos.meu(userId: clientId),
        _tx.todasDoMes(mes: relatorio.mes, userId: clientId),
      ).wait;

      if (!plano.exporta) {
        CustomToast.errorToast('Exportação indisponível', plano.porqueNaoExporta);
        return;
      }

      final relogio = Stopwatch()..start();
      final bytes = await PdfReportService.gerar(
        r: relatorio,
        transacoes: transacoes,
        nomeDoCliente: nome,
        // A identidade do documento segue o plano, não a tela: só quem tem
        // gestão recebe um PDF que se diz revisado (seção 7 do PRD).
        revisado: plano.temProfissional && relatorio.liberado,
      );

      AuditLogger.registrar('exportacao',
          ok: true,
          ms: relogio.elapsedMilliseconds,
          dados: {
            'linhas': transacoes.length,
            'tamanho_kb': bytes.length ~/ 1024,
          });

      final mes = relatorio.mes;
      final arquivo =
          '${relatorio.liberado ? 'relatorio' : 'resumo'}-${mes.year}-${mes.month.toString().padLeft(2, '0')}.pdf';

      await Printing.sharePdf(bytes: bytes, filename: arquivo);
    } catch (e) {
      AuditLogger.marcarFalha(e);
      CustomToast.errorToast('Não deu para exportar', 'Tente de novo em instantes.');
    } finally {
      exportando.value = false;
    }
  });
}

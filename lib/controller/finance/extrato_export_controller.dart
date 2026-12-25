// O extrato em PDF ou CSV, pela folha de compartilhar do aparelho.
//
// A recusa por plano é a mesma do relatório do mês (ExportController): quem não
// exporta um não exporta o outro.

import 'dart:convert';
import 'dart:typed_data';

import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/data/repositories/plan_repository.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/services/csv_seguro.dart';
import 'package:spendify/services/pdf_report_service.dart';
import 'package:spendify/view/wallet/extrato_linha.dart';
import 'package:spendify/widgets/toast/custom_toast.dart';

enum FormatoDoExtrato { pdf, csv }

String csvDoExtrato(ExtratoParaExportar x) {
  String numero(double v) => Fmt.number(v).replaceAll('.', '');
  // O que é texto passa pelo CsvSeguro. O número fica de fora: é o app que o
  // escreve, e protegido o "-13,00" viraria texto e a coluna não somaria.
  String linha(List<String> textos, [double? valor, double? saldo]) => [
        CsvSeguro.linha(textos),
        valor == null ? '' : numero(valor),
        saldo == null ? '' : numero(saldo),
      ].join(';');
  final e = x.extrato;
  final mes = Fmt.monthYear(x.mes);
  return [
    '\uFEFFData;Situação;Tipo;Descrição;Parcela;Categoria;Conta;Valor;'
        'Saldo do dia',
    linha(['', '', 'Saldo inicial', mes, '', '', x.conta], null, e.inicial),
    for (final d in x.dias)
      for (final (i, l) in d.linhas.indexed)
        linha(
          [
            Fmt.date(d.dia),
            l.efetivada ? 'Efetivado' : 'Pendente',
            switch (l.tipo) {
              TipoDoExtrato.receita => 'Receita',
              TipoDoExtrato.despesa => 'Despesa',
              TipoDoExtrato.transferencia => 'Transferência',
            },
            l.t.description,
            l.selo ?? '',
            l.t.category,
            x.contaDe(l),
          ],
          l.valor,
          // Só na última linha do dia: é quando ele vale.
          i == d.linhas.length - 1 ? d.saldo : null,
        ),
    linha(['', '', 'Saldo atual', mes, '', '', x.conta], null, e.atual),
    linha(['', '', 'Saldo previsto', mes, '', '', x.conta], null, e.previsto),
    '',
  ].join('\n');
}

var _exportando = false;

Future<void> exportarExtrato(
    ExtratoController c, FormatoDoExtrato formato) async {
  if (_exportando) return;
  _exportando = true;
  try {
    await (formato == FormatoDoExtrato.pdf
        ? audited('exportar_extrato_pdf', () => _exportar(c, formato))
        : audited('exportar_extrato_csv', () => _exportar(c, formato)));
  } finally {
    _exportando = false;
  }
}

Future<void> _exportar(ExtratoController c, FormatoDoExtrato formato) async {
  try {
    final umaConta = c.conta != null;
    final conta = c.conta?.nome ?? 'Todas as contas';
    final mes = c.mes.mesSelecionado.value;
    final (plano, extrato) =
        await (const PlanRepository().meu(), Future.sync(c.completo)).wait;
    if (!plano.exporta) {
      CustomToast.errorToast('Exportação indisponível', plano.porqueNaoExporta);
      return;
    }
    if (extrato == null) {
      CustomToast.errorToast(
          'Ainda não dá para exportar', 'Espere o mês terminar de carregar.');
      return;
    }

    final relogio = Stopwatch()..start();
    final x = ExtratoParaExportar(
      mes: mes,
      conta: conta,
      extrato: extrato,
      contaDe: (l) => umaConta ? conta : contaDaLinha(l, c, seta: 'para'),
    );
    final bytes = formato == FormatoDoExtrato.pdf
        ? await PdfReportService.extrato(x, geradoEm: DateTime.now())
        : Uint8List.fromList(utf8.encode(csvDoExtrato(x)));
    AuditLogger.registrar('exportacao',
        ok: true,
        ms: relogio.elapsedMilliseconds,
        dados: {
          'linhas': extrato.total,
          'tamanho_kb': bytes.length ~/ 1024,
        });

    final arquivo = 'extrato-${mes.year}-'
        '${mes.month.toString().padLeft(2, '0')}.${formato.name}';
    if (formato == FormatoDoExtrato.pdf) {
      await Printing.sharePdf(bytes: bytes, filename: arquivo);
    } else {
      await Share.shareXFiles(
          [XFile.fromData(bytes, name: arquivo, mimeType: 'text/csv')]);
    }
  } catch (e) {
    AuditLogger.marcarFalha(e);
    CustomToast.errorToast(
        'Não deu para exportar', 'Tente de novo em instantes.');
  }
}

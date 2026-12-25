// As planilhas já importadas: quando, de que arquivo, quanto trouxe, e o caminho
// de volta.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/csv_import_controller.dart';
import 'package:spendify/model/csv/importacao_csv.dart';
import 'package:spendify/view/finance/csv_import_screen.dart'
    show desfazerImportacao;
import 'package:spendify/view/finance/csv_pecas.dart';
import 'package:spendify/view/finance/finance_widgets.dart';
import 'package:spendify/view/finance/pending_screen.dart';

class ImportacoesScreen extends StatelessWidget {
  const ImportacoesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.put(CsvImportController());
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Histórico de importações',
            style: AppTypography.heading3(cs.onSurface)),
      ),
      body: Obx(() {
        final lista = ctrl.historico;
        if (lista.isEmpty) {
          return FinVazioPuxavel(
            emoji: '📄',
            texto: 'As planilhas que você importar aparecem aqui.',
            cores:
                FinCores(Theme.of(context).brightness == Brightness.dark),
            aoPuxar: ctrl.carregar,
          );
        }
        return RefreshIndicator(
          onRefresh: ctrl.carregar,
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppDimens.spaceXL,
                AppDimens.spaceSM, AppDimens.spaceXL, AppDimens.spaceXXL),
            itemCount: lista.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: AppDimens.spaceSM),
              child: _Importacao(ctrl: ctrl, i: lista[i]),
            ),
          ),
        );
      }),
    );
  }
}

class _Importacao extends StatelessWidget {
  final CsvImportController ctrl;
  final ImportacaoCsv i;
  const _Importacao({required this.ctrl, required this.i});

  @override
  Widget build(BuildContext context) => Obx(() {
        final cs = Theme.of(context).colorScheme;
        final ocupada = ctrl.desfazendo.value != null;
        return CartaoCsv(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(i.arquivo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySemiBold(cs.onSurface)),
              Text(
                [Fmt.dayMonthYear(i.em), if (i.modelo != null) i.modelo!]
                    .join(' · '),
                style: AppTypography.caption(cs.onSurfaceVariant),
              ),
              const SizedBox(height: AppDimens.spaceXS),
              Text(
                [
                  quantos(i.importadas, 'lançamento', 'lançamentos'),
                  if (i.repetidas > 0)
                    '${Fmt.integer(i.repetidas)} já existiam',
                  i.desfeita ? 'desfeita' : 'importada',
                ].join(' · '),
                style: AppTypography.body(cs.onSurface),
              ),
              if (i.podeDesfazer)
                Wrap(
                  children: [
                    TextButton(
                      onPressed: ocupada
                          ? null
                          : () => Get.to(() => PendingScreen(lote: i.id)),
                      child: Text('Ver pendentes',
                          style: AppTypography.captionSemiBold(corDoLink(cs))),
                    ),
                    TextButton(
                      onPressed: ocupada
                          ? null
                          : () => desfazerImportacao(context, ctrl, i.id,
                              quantas: i.importadas),
                      child: Text(
                          ctrl.desfazendo.value == i.id
                              ? 'Desfazendo…'
                              : 'Desfazer',
                          style: AppTypography.captionSemiBold(corDaSaida(cs))),
                    ),
                  ],
                ),
            ],
          ),
        );
      });
}

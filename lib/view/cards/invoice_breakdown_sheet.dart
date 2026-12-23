// "Detalhamento da fatura", no molde do detalhamento das contas.
//
// O Consolidado é uma soma que fecha: os cinco componentes dão o total, e do
// total saem os pagamentos.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/view/accounts/accounts_breakdown_sheet.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/cards_dialogs.dart';
import 'package:spendify/view/shared/acao_imediata.dart';

Future<void> abrirDetalhamentoDaFatura(BuildContext context, String cartaoId) =>
    abrirFolhaDoModulo<void>(
      context,
      esquema: Theme.of(context).colorScheme,
      alturaInicial: 0.85,
      conteudo: (_) => DetalhamentoDaFaturaSheet(cartaoId: cartaoId),
    );

class DetalhamentoDaFaturaSheet extends StatelessWidget {
  final String cartaoId;
  const DetalhamentoDaFaturaSheet({super.key, required this.cartaoId});

  @override
  Widget build(BuildContext context) {
    final ctrl = CardsController.instancia;
    final cs = Theme.of(context).colorScheme;
    final verde = tintaLegivel(AppColor.income, cs.surfaceContainerLow);

    return Obx(() {
      ctrl.geracao.value;
      final cartao = ctrl.porId(cartaoId);
      if (cartao == null) return const SizedBox.shrink();
      final f = ctrl.faturaDe(cartao);
      final previsto = parcelasSeguintes(ctrl.cadeiaDe(cartao), f);

      LinhaDeValor linha(String rotulo, double v,
              {Color? cor, bool forte = false}) =>
          LinhaDeValor(
            esquema: cs,
            rotulo: rotulo,
            valor: Fmt.money(v),
            corDoValor: v == 0 ? null : cor,
            forte: forte,
          );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AlcaDaFolha(esquema: cs),
          const TituloDaFolha('Detalhamento da fatura'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                CartaoDoDetalhamento(
                  esquema: cs,
                  titulo: 'Resumo',
                  filhos: [
                    LinhaDeValor(
                      esquema: cs,
                      rotulo: 'Referência',
                      valor: Fmt.fullMonthYear(f.ciclo.vencimento),
                    ),
                    Divider(height: 1, color: cs.outlineVariant),
                    LinhaDeValor(
                      esquema: cs,
                      rotulo: 'Lançamentos',
                      valor: '${f.lancamentos.length}',
                    ),
                    if (f.aConfirmar > 0) ...[
                      Divider(height: 1, color: cs.outlineVariant),
                      linha('A confirmar, fora do total', f.aConfirmar),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                CartaoDoDetalhamento(
                  esquema: cs,
                  titulo: 'Consolidado',
                  filhos: [
                    linha('Saldo da fatura anterior', f.saldoAnterior,
                        cor: f.saldoAnterior < 0 ? verde : null),
                    linha('Compras', f.compras),
                    linha('Parcelas', f.parcelas),
                    linha('Estornos', f.estornos == 0 ? 0 : -f.estornos,
                        cor: verde),
                    linha('Juros e multas', f.encargos),
                    const SizedBox(height: 6),
                    DestaqueDoDetalhamento(
                      esquema: cs,
                      rotulo: 'Total da fatura',
                      valor: f.total,
                      cor: cs.onSurface,
                      fundo: cs.surfaceContainerHigh,
                    ),
                    const SizedBox(height: 6),
                    linha('Pagamentos', f.pagamentos == 0 ? 0 : -f.pagamentos,
                        cor: verde),
                    linha(
                      f.restante < 0 ? 'Crédito que sobrou' : 'Falta pagar',
                      f.restante.abs(),
                      forte: true,
                    ),
                    if (f.rolou)
                      Text(
                        'O que faltou já é cobrado na fatura seguinte.',
                        style: ContasTokens.rotuloPequeno(cs.onSurfaceVariant),
                      ),
                  ],
                ),
                if (f.listaDePagamentos.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  CartaoDoDetalhamento(
                    esquema: cs,
                    titulo: 'Pagamentos',
                    filhos: [
                      for (final p in f.listaDePagamentos)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${Fmt.money(p.amount)} em '
                                '${Fmt.dayMonth(p.date)}\n'
                                '${ctrl.contaPorId(p.accountId)?.name ?? 'Conta removida'}',
                                style: ContasTokens.rotuloTexto(cs.onSurface),
                              ),
                            ),
                            TextButton(
                              onPressed: ctrl.salvando.value
                                  ? null
                                  : () => _desfazer(context, f, p),
                              style: TextButton.styleFrom(
                                foregroundColor: tintaLegivel(
                                    cs.primary, cs.surfaceContainerLow),
                              ),
                              child: const Text('Desfazer'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                CartaoDoDetalhamento(
                  esquema: cs,
                  titulo: 'Previsto',
                  filhos: [
                    if (previsto.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Nenhuma parcela nas próximas faturas.',
                          style: ContasTokens.rotuloTexto(cs.onSurfaceVariant),
                        ),
                      ),
                    for (final p in previsto)
                      linha(Fmt.fullMonthYear(p.ciclo.vencimento), p.valor),
                    if (previsto.length > 1)
                      linha('Parcelas a vencer',
                          previsto.fold(0, (s, p) => s + p.valor),
                          forte: true),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Pagar a fatura não é uma despesa: as compras já contaram '
                  'quando você comprou.',
                  style: ContasTokens.rotuloPequeno(cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }

  Future<void> _desfazer(
      BuildContext context, FaturaDoCartao f, TransactionModel p) async {
    final cs = Theme.of(context).colorScheme;
    final ok = await perguntar(
      context,
      esquema: cs,
      titulo: 'Desfazer o pagamento de ${Fmt.money(p.amount)}?',
      texto: 'O valor volta para a conta e a fatura volta a dever.',
      rotuloConfirmar: 'Desfazer',
      corConfirmar: cs.primary,
    );
    if (!ok || !context.mounted) return;
    final ctrl = CardsController.instancia;
    agirNaHora(
      context,
      operacao: ctrl.desfazerNaHora(p.toLinha()),
      feito: 'Pagamento desfeito',
      falhou: 'Não foi possível desfazer o pagamento.',
      // A conta que pagou pode ter sido removida depois: aí não há de onde
      // pagar de novo. Já a fatura está no banco, porque tem pagamento.
      desfazer: p.accountId == null
          ? null
          : () => ctrl.pagamentoNaHora(
                pagamentoId: p.id!,
                fatura: f,
                contaId: p.accountId!,
                valor: p.amount,
                data: p.date,
              )!,
    );
  }
}

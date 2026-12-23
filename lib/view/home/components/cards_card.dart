// O card "Cartões" do Resumo: a fatura do mês de cada cartão.
//
// Quem entra: só cartão com "Exibir na tela de Resumo" ligado, na ordem de
// "Configurar ordem". Quem é somado em "Faturas do mês": todos esses menos os
// com "Ignorar nos totais". Os números são os da tela de Cartões, do mesmo
// controller.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/view/cards/card_detail_screen.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/cards_dialogs.dart';
import 'package:spendify/view/cards/invoice_widgets.dart';
import 'package:spendify/view/finance/cards_screen.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';
import 'package:spendify/view/home/components/transactions_sheet.dart'
    show dataCurta;

class CardDeCartoes extends StatelessWidget {
  /// Mostra "R$ •••" no lugar das quantias, o mesmo olho da Visão geral.
  final bool valoresVisiveis;

  const CardDeCartoes({super.key, required this.valoresVisiveis});

  @override
  Widget build(BuildContext context) {
    final prefs = ResumoCardsController.instancia;
    final ctrl = CardsController.instancia;

    return ObxNaVez(() {
      final geracao = ctrl.geracao.value;
      final doResumo = ctrl.cartoes.where((c) => c.showInSummary).toList();
      // Quem não usa cartão não ganha um card vazio na tela inicial: o
      // cadastro está no menu.
      if (!prefs.visivel(CardDoResumo.cartoes) || doResumo.isEmpty) {
        return const SizedBox.shrink();
      }

      return ResumoCard(
        titulo: 'Cartões',
        rotuloDeAbrir: 'Abrir a tela de Cartões',
        aoAbrir: () => Get.to(() => const CardsScreen()),
        acoes: [
          AcaoDoCard(
            rotulo: 'Configurar ordem',
            icone: PhosphorIconsLight.listNumbers,
            aoEscolher: () => abrirOrdemDosCartoes(context),
          ),
          AcaoDoCard(
            rotulo: 'Ocultar card',
            icone: PhosphorIconsLight.eyeSlash,
            aoEscolher: () => prefs.ocultar(CardDoResumo.cartoes),
          ),
        ],
        filho: Column(
          children: [
            for (final c in doResumo)
              _LinhaDoCartao(
                key: ValueKey(c.id),
                fatura: ctrl.faturaDe(c),
                hoje: ctrl.hoje,
                geracao: geracao,
                valoresVisiveis: valoresVisiveis,
              ),
            const SizedBox(height: 10),
            _Total(
              valor: ctrl.resumoDe(doResumo).faturas,
              geracao: geracao,
              valoresVisiveis: valoresVisiveis,
            ),
          ],
        ),
      );
    });
  }
}

class _LinhaDoCartao extends StatelessWidget {
  final FaturaDoCartao fatura;
  final DateTime hoje;
  final int geracao;
  final bool valoresVisiveis;

  const _LinhaDoCartao({
    super.key,
    required this.fatura,
    required this.hoje,
    required this.geracao,
    required this.valoresVisiveis,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final f = fatura;
    final empilhado = fonteGrande(context);

    final nome = Text(
      f.cartao.name,
      maxLines: empilhado ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: ResumoTokens.nome(cs),
    );
    final quantia = QuantiaAnimada(
      texto: valoresVisiveis ? Fmt.money(f.total) : r'R$ •••',
      geracao: geracao,
      alinhamento: empilhado ? Alignment.centerLeft : Alignment.centerRight,
      estilo: ResumoTokens.valor(corDoValorDaFatura(f, cs)),
    );

    // Sem menu na linha: no aparelho estreito ele tomava o lugar do nome, e
    // "Pagar fatura" está a um toque, nos detalhes.
    return Semantics(
      button: true,
      label: 'Abrir os detalhes de ${f.cartao.name}',
      child: InkWell(
        onTap: () => Get.to(() => CartaoDetalhesScreen(cartaoId: f.cartao.id!)),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              CardVisual(cartao: f.cartao),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (empilhado) ...[
                      nome,
                      quantia,
                    ] else
                      Row(
                        children: [
                          Expanded(child: nome),
                          const SizedBox(width: 8),
                          quantia,
                        ],
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          '${f.ciclo.vencimento.isBefore(hoje) ? 'Venceu' : 'Vence'} '
                          '${dataCurta(f.ciclo.vencimento)}',
                          style: ResumoTokens.rotulo(cs),
                        ),
                        InvoiceStatusChip(status: f.status),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  final double valor;
  final int geracao;
  final bool valoresVisiveis;

  const _Total({
    required this.valor,
    required this.geracao,
    required this.valoresVisiveis,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return BlocoInterno(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      filho: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 2,
        children: [
          Text(
            'Faturas do mês',
            style: ResumoTokens.nome(cs).copyWith(fontWeight: FontWeight.w600),
          ),
          QuantiaAnimada(
            texto: valoresVisiveis ? Fmt.money(valor) : r'R$ •••',
            geracao: geracao,
            estilo: ResumoTokens.valor(cs.onSurface)
                .copyWith(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

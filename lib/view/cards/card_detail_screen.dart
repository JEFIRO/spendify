// Detalhes do cartão: o cartão, a fatura do mês, o limite e os lançamentos.
//
// O mês é o do app. Navegar aqui troca o mês da tela inicial e das outras, e a
// fatura mostrada é sempre a que VENCE nele.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart'
    show iconeDaCategoria;
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/cards/card_form_screen.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/cards/cards_dialogs.dart';
import 'package:spendify/view/cards/invoice_breakdown_sheet.dart';
import 'package:spendify/view/cards/invoice_widgets.dart';
import 'package:spendify/view/cards/pay_invoice_sheet.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';

class CartaoDetalhesScreen extends StatelessWidget {
  final String cartaoId;
  const CartaoDetalhesScreen({super.key, required this.cartaoId});

  @override
  Widget build(BuildContext context) {
    final ctrl = CardsController.instancia;
    final cs = Theme.of(context).colorScheme;

    return Obx(() {
      final geracao = ctrl.geracao.value;
      final cartao = ctrl.porId(cartaoId);

      return Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          leading: IconButton(
            tooltip: 'Voltar',
            icon: Icon(Icons.arrow_back, color: cs.onSurface),
            onPressed: () => Get.back<void>(),
          ),
          title: Text(cartao?.name ?? 'Cartão',
              overflow: TextOverflow.ellipsis,
              style: ContasTokens.tituloBarra(cs.onSurface)),
          actions: [
            if (cartao != null) ...[
              IconButton(
                tooltip: 'Editar cartão',
                icon: Icon(PhosphorIconsLight.pencilSimple,
                    size: 22, color: cs.onSurface),
                onPressed: () => Get.to(() => CardFormScreen(editando: cartao)),
              ),
              MenuDoCard(tamanho: 22, acoes: _acoes(context, ctrl, cartao)),
              const SizedBox(width: 4),
            ],
          ],
        ),
        floatingActionButton: cartao == null
            ? null
            : FloatingActionButton(
                heroTag: null,
                tooltip: 'Nova despesa neste cartão',
                shape: const CircleBorder(),
                onPressed: () => Get.to(() => NewEntryScreen(
                    tipo: TransactionType.expense, cartaoId: cartao.id)),
                child: const Icon(Icons.add, size: 28),
              ),
        body: cartao == null
            ? _semCartao(ctrl)
            : _corpo(context, ctrl, cartao, geracao),
      );
    });
  }

  List<AcaoDoCard> _acoes(
      BuildContext context, CardsController ctrl, CardModel c) {
    Future<void> sairSe(Future<bool> feito) async {
      if (await feito) Get.back<void>();
    }

    return [
      AcaoDoCard(
        rotulo: 'Informar valor mínimo',
        icone: PhosphorIconsLight.receipt,
        aoEscolher: () => informarMinimoDaFatura(context, ctrl.faturaDe(c)),
      ),
      if (c.archived)
        AcaoDoCard(
          rotulo: 'Desarquivar',
          icone: PhosphorIconsLight.archive,
          aoEscolher: () => ctrl.desarquivar(c),
        )
      else
        AcaoDoCard(
          rotulo: 'Arquivar',
          icone: PhosphorIconsLight.archive,
          aoEscolher: () => sairSe(confirmarArquivamentoDoCartao(context, c)),
        ),
      AcaoDoCard(
        rotulo: 'Excluir',
        icone: PhosphorIconsLight.trash,
        aoEscolher: () => sairSe(confirmarExclusaoDoCartao(context, c)),
      ),
    ];
  }

  Widget _semCartao(CardsController ctrl) => Padding(
        padding: const EdgeInsets.all(20),
        child: ctrl.carregando.value
            ? const EsqueletoDoCard(alturaDoBloco: 184, alturaDaLinha: 72)
            : ErroDoCard(
                mensagem: ctrl.falhou.value
                    ? 'Não foi possível carregar o cartão. Confira a conexão.'
                    : 'Este cartão não existe mais.',
                aoTentarDeNovo: ctrl.carregar,
              ),
      );

  Widget _corpo(BuildContext context, CardsController ctrl, CardModel cartao,
      int geracao) {
    final f = ctrl.faturaDe(cartao);

    return RefreshIndicator(
      onRefresh: ctrl.carregar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 104),
        children: [
          CardVisual(cartao: cartao, grande: true),
          const SizedBox(height: 12),
          InvoiceNavigator(mes: ctrl.mes, status: f.status),
          const SizedBox(height: 16),
          _CardDaFatura(fatura: f, hoje: ctrl.hoje, geracao: geracao),
          const SizedBox(height: 16),
          _CardDoLimite(limite: ctrl.limiteDe(cartao), geracao: geracao),
          const SizedBox(height: 24),
          ..._lancamentos(context, ctrl, f),
        ],
      ),
    );
  }

  List<Widget> _lancamentos(
      BuildContext context, CardsController ctrl, FaturaDoCartao f) {
    final cs = Theme.of(context).colorScheme;
    if (f.lancamentos.isEmpty) {
      return const [
        VazioDoCard(
          icone: PhosphorIconsLight.receipt,
          mensagem: 'Nenhuma compra nesta fatura. Toque em + para lançar a '
              'primeira.',
        ),
      ];
    }

    final dias = <DateTime, List<TransactionModel>>{};
    for (final t in f.lancamentos) {
      dias.putIfAbsent(soODia(t.date), () => []).add(t);
    }
    return [
      Text('Lançamentos', style: ContasTokens.nomeDaConta(cs.onSurface)),
      for (final dia in dias.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 4),
          child: Text(_nomeDoDia(dia.key),
              style: ContasTokens.rotuloTexto(cs.onSurfaceVariant)),
        ),
        for (final t in dia.value)
          LinhaDoLancamento(
            t: t,
            aoTocar: () => Get.to(
              () => EntryDetailScreen(
                id: t.id!,
                tipo: ehEstornoNoCartao(t)
                    ? TransactionType.income
                    : TransactionType.expense,
              ),
            )?.then((_) {
              // O cartão não espera a carga do mês para mostrar o valor novo.
              ctrl.carregar();
              ctrl.mes.carregar();
            }),
          ),
      ],
    ];
  }

  /// "Quinta, 18 de dezembro".
  static String _nomeDoDia(DateTime d) {
    final t = DateFormat("EEEE, d 'de' MMMM", Fmt.locale)
        .format(d)
        .replaceFirst('-feira', '');
    return t[0].toUpperCase() + t.substring(1);
  }
}

class _CardDaFatura extends StatelessWidget {
  final FaturaDoCartao fatura;
  final DateTime hoje;
  final int geracao;
  const _CardDaFatura(
      {required this.fatura, required this.hoje, required this.geracao});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final f = fatura;
    final ciclo = f.ciclo;
    final contagem = contagemDoVencimento(f, hoje);
    final venceu = ciclo.vencimento.isBefore(hoje);
    final fechou = ciclo.fechamento.isBefore(hoje);

    final detalhar = FilledButton(
      style: estiloDaPilulaClara(cs),
      onPressed: () => abrirDetalhamentoDaFatura(context, f.cartao.id!),
      child: const Text('Detalhamento', textAlign: TextAlign.center),
    );
    final pagar = f.podePagar
        ? FilledButton(
            style: estiloDaPilula(cs),
            onPressed: () => abrirPagamentoDaFatura(context, f),
            child: const Text('Pagar fatura', textAlign: TextAlign.center),
          )
        : null;

    return CardDoModulo(
      filho: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total da fatura',
              style: ContasTokens.rotuloTexto(cs.onSurfaceVariant)),
          const SizedBox(height: 2),
          QuantiaAnimada(
            texto: Fmt.money(f.total),
            geracao: geracao,
            alinhamento: Alignment.centerLeft,
            estilo: ContasTokens.valorGrande(corDoValorDaFatura(f, cs)),
          ),
          if (f.pagamentos > 0 && f.podePagar) ...[
            const SizedBox(height: 4),
            Text('Faltam ${Fmt.money(f.aPagar)}',
                style: ContasTokens.valorPequeno(cs.onSurface)),
          ],
          if (f.rolou) ...[
            const SizedBox(height: 4),
            Text('O que faltou já é cobrado na fatura seguinte.',
                style: ContasTokens.rotuloPequeno(cs.onSurfaceVariant)),
          ],
          if (f.aConfirmar > 0) ...[
            const SizedBox(height: 4),
            Text('Mais ${Fmt.money(f.aConfirmar)} a confirmar',
                style: ContasTokens.valorPequeno(cs.onSurfaceVariant)),
          ],
          if (venceu && f.podePagar) ...[
            const SizedBox(height: 14),
            AvisoDeVencida(fatura: f, hoje: hoje),
          ],
          const SizedBox(height: 10),
          LinhaDeValor(
            esquema: cs,
            rotulo: fechou ? 'Fechou em' : 'Fecha em',
            valor: Fmt.dayMonth(ciclo.fechamento),
          ),
          LinhaDeValor(
            esquema: cs,
            rotulo: venceu ? 'Venceu em' : 'Vence em',
            valor: '${Fmt.dayMonth(ciclo.vencimento)}'
                '${contagem == null ? '' : ', $contagem'}',
          ),
          LinhaDeValor(
            esquema: cs,
            rotulo: 'Melhor dia de compra',
            valor: Fmt.dayMonth(ciclo.melhorDiaDeCompra),
          ),
          const SizedBox(height: 12),
          if (fonteGrande(context))
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pagar != null) ...[pagar, const SizedBox(height: 8)],
                detalhar,
              ],
            )
          else
            Row(
              children: [
                if (pagar != null) ...[
                  Expanded(child: pagar),
                  const SizedBox(width: 8),
                ],
                Expanded(child: detalhar),
              ],
            ),
        ],
      ),
    );
  }
}

class _CardDoLimite extends StatelessWidget {
  final LimiteDoCartao limite;
  final int geracao;
  const _CardDoLimite({required this.limite, required this.geracao});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = limite;
    return CardDoModulo(
      filho: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Limite', style: ContasTokens.nomeDaConta(cs.onSurface)),
          if (!l.informado) ...[
            const SizedBox(height: 6),
            Text(
              'Informe o limite na edição do cartão para acompanhar quanto '
              'ainda dá para usar.',
              style: ContasTokens.rotuloTexto(cs.onSurfaceVariant),
            ),
          ] else ...[
            const SizedBox(height: 14),
            LimitBar(fracao: l.fracao, altura: 8),
            const SizedBox(height: 6),
            LinhaDeValor(
                esquema: cs, rotulo: 'Total', valor: Fmt.money(l.total!)),
            LinhaDeValor(
                esquema: cs, rotulo: 'Usado', valor: Fmt.money(l.usado)),
            LinhaDeValor(
              esquema: cs,
              rotulo: l.disponivel < 0 ? 'Acima do limite' : 'Disponível',
              valor: Fmt.money(l.disponivel.abs()),
              corDoValor: l.disponivel < 0
                  ? tintaLegivel(cs.error, cs.surfaceContainerLow)
                  : null,
              forte: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// A hora do lançamento, quando ela diz algo: a data da compra não tem hora, e
/// a do registro só vale se foi no mesmo dia.
String? horaDoLancamento(TransactionModel t) {
  final criado = t.createdAt?.toLocal();
  if (criado == null || soODia(criado) != soODia(t.date)) return null;
  return DateFormat('HH:mm', Fmt.locale).format(criado);
}

/// A descrição sem o "(3/10)" que o parcelamento escreve nela: aqui a parcela
/// aparece num selo.
String descricaoSemParcela(TransactionModel t) => t.isInstallment
    ? t.description.replaceFirst(RegExp(r'\s*\(\d+/\d+\)$'), '')
    : t.description;

class LinhaDoLancamento extends StatelessWidget {
  final TransactionModel t;
  final VoidCallback aoTocar;
  const LinhaDoLancamento({super.key, required this.t, required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fundo = Theme.of(context).scaffoldBackgroundColor;
    final categoria =
        ResumoCardsController.instancia.categoriaPeloNome(t.category);
    final estorno = ehEstornoNoCartao(t);
    final hora = horaDoLancamento(t);
    final empilhado = fonteGrande(context);

    final quantia = Text(
      '${estorno ? '+ ' : ''}${Fmt.money(t.amount)}',
      maxLines: 1,
      style: ContasTokens.valor(
        t.isPending
            ? cs.onSurfaceVariant
            : tintaLegivel(estorno ? AppColor.income : cs.error, fundo),
      ),
    );

    return Semantics(
      button: true,
      child: InkWell(
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              DiscoDeCategoria(
                cor: categoria?.cor ?? AppColor.categoryColor(t.category),
                icone: categoria?.icone ?? iconeDaCategoria(t.category),
                tamanho: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      descricaoSemParcela(t),
                      maxLines: empilhado ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: ContasTokens.rotuloTexto(cs.onSurface)
                          .copyWith(fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          hora == null ? t.category : '${t.category} · $hora',
                          style:
                              ContasTokens.rotuloPequeno(cs.onSurfaceVariant),
                        ),
                        if (t.isInstallment)
                          SeloTingido(
                            texto:
                                '${t.installmentNumber}/${t.installmentsTotal}',
                            cor: cs.primary,
                          ),
                        if (estorno)
                          const SeloTingido(
                              texto: 'Estorno', cor: AppColor.income),
                        if (t.isPending)
                          const SeloTingido(
                              texto: 'A confirmar', cor: AppColor.warning),
                      ],
                    ),
                    if (empilhado) ...[const SizedBox(height: 4), quantia],
                  ],
                ),
              ),
              if (!empilhado) ...[const SizedBox(width: 12), quantia],
            ],
          ),
        ),
      ),
    );
  }
}

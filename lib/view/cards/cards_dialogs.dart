// Folhas e diálogos de Cartões: arquivar, excluir, arquivados, ordem, mínimo
// da fatura e a escolha da conta. A lista, os detalhes e o formulário abrem os
// mesmos, com a moldura de Contas nas cores do tema.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/account_label.dart';
import 'package:spendify/view/accounts/accounts_dialogs.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/money_field.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/home/components/resumo_card.dart';

Future<bool> confirmarArquivamentoDoCartao(
    BuildContext context, CardModel c) async {
  final cs = Theme.of(context).colorScheme;
  final ok = await perguntar(
    context,
    esquema: cs,
    titulo: 'Arquivar ${c.name}?',
    texto: 'O cartão sai da lista e dos totais. As compras e as faturas '
        'continuam guardadas, e dá para desarquivar depois.',
    rotuloConfirmar: 'Arquivar',
    corConfirmar: cs.primary,
  );
  if (ok) unawaited(CardsController.instancia.arquivar(c));
  return ok;
}

Future<bool> confirmarExclusaoDoCartao(
    BuildContext context, CardModel c) async {
  final cs = Theme.of(context).colorScheme;
  final ok = await perguntar(
    context,
    esquema: cs,
    titulo: 'Excluir ${c.name}?',
    texto: 'O cartão e as faturas dele são apagados, e isso não se desfaz. As '
        'compras continuam nas suas despesas, sem cartão, e os pagamentos já '
        'feitos continuam saindo da conta. Para só tirar da lista, arquive.',
    rotuloConfirmar: 'Excluir',
    corConfirmar: tintaLegivel(cs.error, cs.surfaceContainerLow),
  );
  if (ok) unawaited(CardsController.instancia.excluir(c));
  return ok;
}

/// A altura que a folha precisa para [linhas], sem abrir um vão vazio.
double _alturaPara(BuildContext context, int linhas, {double fixo = 200}) =>
    ((fixo + linhas * 72) / MediaQuery.sizeOf(context).height).clamp(0.4, 0.85);

Future<void> abrirOrdemDosCartoes(BuildContext context) {
  final ctrl = CardsController.instancia;
  final cs = Theme.of(context).colorScheme;
  return abrirFolhaDoModulo<void>(
    context,
    esquema: cs,
    alturaInicial: _alturaPara(context, ctrl.cartoes.length, fixo: 328),
    conteudo: (_) => FolhaDeOrdem<CardModel>(
      esquema: cs,
      itens: ctrl.cartoes,
      chaveDe: (c) => c.id!,
      nomeDe: (c) => c.name,
      detalheDe: (c) => c.last4 == null ? 'Sem final' : 'Final ${c.last4}',
      retratoDe: (c) => CardVisual(cartao: c),
      aoSalvar: ctrl.reordenar,
    ),
  );
}

Future<void> abrirArquivados(BuildContext context) {
  final ctrl = CardsController.instancia;
  final cs = Theme.of(context).colorScheme;
  return abrirFolhaDoModulo<void>(
    context,
    esquema: cs,
    alturaInicial: _alturaPara(context, ctrl.arquivados.length),
    conteudo: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AlcaDaFolha(esquema: cs),
        const TituloDaFolha('Cartões arquivados'),
        Expanded(
          child: Obx(() {
            final lista = ctrl.arquivados;
            if (lista.isEmpty) {
              return const Center(
                child: VazioDoCard(
                  icone: PhosphorIconsLight.archive,
                  mensagem: 'Nenhum cartão arquivado.',
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 24),
              children: [
                for (final c in lista)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        CardVisual(cartao: c),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            c.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: ContasTokens.rotuloTexto(cs.onSurface),
                          ),
                        ),
                        TextButton(
                          onPressed: ctrl.salvando.value
                              ? null
                              : () => ctrl.desarquivar(c),
                          child: const Text('Desarquivar'),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          }),
        ),
      ],
    ),
  );
}

/// O valor mínimo que veio impresso na fatura do banco. Zero apaga.
Future<void> informarMinimoDaFatura(BuildContext context, FaturaDoCartao f) {
  final cs = Theme.of(context).colorScheme;
  return showDialog<void>(
    context: context,
    builder: (_) => _DialogoDoMinimo(fatura: f, cs: cs),
  );
}

class _DialogoDoMinimo extends StatefulWidget {
  final FaturaDoCartao fatura;
  final ColorScheme cs;
  const _DialogoDoMinimo({required this.fatura, required this.cs});

  @override
  State<_DialogoDoMinimo> createState() => _DialogoDoMinimoState();
}

class _DialogoDoMinimoState extends State<_DialogoDoMinimo> {
  late final _valor =
      TextEditingController(text: textoDeMoeda(widget.fatura.minimo ?? 0));

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.cs;
    return AlertDialog(
      backgroundColor: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ContasTokens.raioPopup),
      ),
      title:
          Text('Valor mínimo', style: ContasTokens.nomeDaConta(cs.onSurface)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'É o mínimo que o banco imprimiu na fatura. Ele vira um atalho na '
            'hora de pagar.',
            style: ContasTokens.rotuloTexto(cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          CampoDeMoeda(
            controller: _valor,
            aceitaNegativo: false,
            alinhamento: TextAlign.start,
            semanticaLabel: 'Valor mínimo da fatura',
            corDoCursor: cs.primary,
            estilo: ContasTokens.valorGrande(cs.onSurface),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child:
              Text('Cancelar', style: ContasTokens.botao(cs.onSurfaceVariant)),
        ),
        TextButton(
          onPressed: () {
            final v = valorDeMoeda(_valor.text);
            Navigator.of(context).pop();
            CardsController.instancia
                .informarMinimo(widget.fatura, v > 0 ? v : null);
          },
          child: Text('Guardar',
              style: ContasTokens.botao(
                  tintaLegivel(cs.primary, cs.surfaceContainerHigh))),
        ),
      ],
    );
  }
}

/// A conta de onde sai o pagamento, com o saldo de cada uma. Devolve o id, uma
/// string vazia para "Nenhuma", ou nulo se desistiu.
Future<String?> escolherContaDoCartao(
  BuildContext context, {
  required String titulo,
  required List<AccountModel> contas,
  String? atual,
  bool ofereceNenhuma = false,
}) {
  final cs = Theme.of(context).colorScheme;

  Widget linha(BuildContext ctx,
          {required String id,
          required String nome,
          String? saldo,
          required Widget inicio}) =>
      Semantics(
        button: true,
        selected: id == (atual ?? ''),
        child: InkWell(
          onTap: () => Navigator.of(ctx).pop(id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                inicio,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nome,
                          style: ContasTokens.rotuloTexto(cs.onSurface)
                              .copyWith(fontSize: 16)),
                      if (saldo != null)
                        Text(saldo,
                            style:
                                ContasTokens.valorPequeno(cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (id == (atual ?? ''))
                  Icon(Icons.check, size: 22, color: cs.primary),
              ],
            ),
          ),
        ),
      );

  return abrirFolhaDoModulo<String>(
    context,
    esquema: cs,
    alturaInicial: _alturaPara(
        context, contas.length + (ofereceNenhuma ? 1 : 0),
        fixo: 130),
    conteudo: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AlcaDaFolha(esquema: cs),
        TituloDaFolha(titulo),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (ofereceNenhuma)
                linha(ctx,
                    id: '',
                    nome: 'Nenhuma',
                    inicio: SizedBox(
                      width: 40,
                      child: Icon(PhosphorIconsLight.prohibit,
                          size: 24, color: cs.onSurfaceVariant),
                    )),
              for (final c in contas)
                linha(ctx,
                    id: c.id!,
                    nome: c.name,
                    saldo: 'Saldo ${Fmt.money(c.balance ?? 0)}',
                    inicio: SeloDaConta(conta: c, tamanho: 40)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// O dia do mês, numa grade: trinta e um toques possíveis e nenhum teclado.
Future<int?> escolherDiaDoMes(
  BuildContext context, {
  required String titulo,
  required String explicacao,
  int? atual,
}) {
  final cs = Theme.of(context).colorScheme;
  return abrirFolhaDoModulo<int>(
    context,
    esquema: cs,
    rolavel: false,
    conteudo: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AlcaDaFolha(esquema: cs),
            TituloDaFolha(titulo),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(explicacao,
                  style: ContasTokens.rotuloTexto(cs.onSurfaceVariant)),
            ),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var d = 1; d <= 31; d++)
                  Semantics(
                    button: true,
                    selected: d == atual,
                    label: 'Dia $d',
                    excludeSemantics: true,
                    child: InkResponse(
                      onTap: () => Navigator.of(ctx).pop(d),
                      radius: 26,
                      child: Center(
                        child: Container(
                          width: 42,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: d == atual ? cs.primary : null,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '$d',
                              style: ContasTokens.valor(
                                  d == atual ? cs.onPrimary : cs.onSurface),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class TituloDaFolha extends StatelessWidget {
  final String texto;
  const TituloDaFolha(this.texto, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text(
          texto,
          style:
              ContasTokens.nomeGrande(Theme.of(context).colorScheme.onSurface),
        ),
      );
}

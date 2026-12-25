// A linha de um lançamento nas abas Extrato e Transfs, e o cabeçalho do dia.

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/wallet/extrato_controller.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/model/wallet/settlement.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';
import 'package:spendify/view/wallet/entry_menu.dart';
import 'package:spendify/view/wallet/settle_action.dart';
import 'package:spendify/view/wallet/transferencias.dart';

/// O fim de toda lista daqui: a última linha para acima do "+".
const recuoDoBotaoDeCriar = 96.0;

/// Onde passa o fio que liga os lançamentos do dia.
const eixoDaLinha = 40.0;

TransactionType tipoDoLancamento(TransactionModel t) =>
    t.type == 'income' ? TransactionType.income : TransactionType.expense;

/// "Nubank", "Nubank → Carteira", ou o cartão da compra. Vazio quando o
/// lançamento ainda não tem conta.
String contaDaLinha(LinhaDoExtrato l, ExtratoController c,
    {String seta = '→'}) {
  final t = l.t;
  if (t.cardId != null) {
    return CardsController.instancia.porId(t.cardId)?.name ?? 'Cartão';
  }
  final de = c.contas.porId(t.accountId)?.nome ?? '';
  final para = c.contas.porId(l.entrada?.accountId)?.nome;
  return para == null ? de : '$de $seta $para';
}

/// "mais 800 reais", para o leitor de tela: "R$" e a vírgula soam mal.
String quantiaFalada(double v, {bool comSinal = true}) {
  final centavos = (v.abs() * 100).round();
  final (reais, resto) = (centavos ~/ 100, centavos % 100);
  return [
    if (comSinal) v < 0 ? 'menos' : 'mais',
    reais == 1 ? '1 real' : '$reais reais',
    if (resto > 0) 'e $resto ${resto == 1 ? 'centavo' : 'centavos'}',
  ].join(' ');
}

class CabecalhoDoDia extends StatelessWidget {
  final DateTime dia;
  const CabecalhoDoDia(this.dia, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppDimens.spaceLG, AppDimens.spaceLG, AppDimens.spaceLG, AppDimens.spaceXS),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          header: true,
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.spaceMD, vertical: AppDimens.spaceXS),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppDimens.radiusCircle),
            ),
            child: Text(
              '${dia.day} • ${Fmt.weekday(dia)}',
              style: AppTypography.captionSemiBold(cs.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}

class LinhaDoExtratoView extends StatelessWidget {
  final LinhaDoExtrato linha;
  final ExtratoController c;
  final bool primeira;
  final bool ultima;

  const LinhaDoExtratoView({
    super.key,
    required this.linha,
    required this.c,
    required this.primeira,
    required this.ultima,
  });

  TransactionModel get t => linha.t;
  bool get _ehTransferencia => linha.tipo == TipoDoExtrato.transferencia;

  void _trocarSituacao(BuildContext context) {
    if (_ehTransferencia) {
      linha.efetivada
          ? abrirTransferenciaDetalhes(context, c, linha)
          : efetivarTransferencia(context, c, linha);
    } else if (linha.efetivada) {
      voltarParaPendente(context, t: t, tipo: tipoDoLancamento(t));
    } else {
      efetivar(context, t: t, tipo: tipoDoLancamento(t));
    }
  }

  void _abrir(BuildContext context) {
    if (_ehTransferencia) {
      abrirTransferenciaDetalhes(context, c, linha);
    } else {
      Get.to<void>(() => EntryDetailScreen(
          id: t.id!, aberta: t, tipo: tipoDoLancamento(t)));
    }
  }

  void _menu(BuildContext context) {
    if (_ehTransferencia) {
      abrirTransferenciaDetalhes(context, c, linha);
      return;
    }
    final caixa = context.findRenderObject()! as RenderBox;
    abrirMenuDoLancamento(
      context,
      onde: caixa.localToGlobal(caixa.size.center(Offset.zero)),
      t: t,
      tipo: tipoDoLancamento(t),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final corDaSituacao = switch (linha.situacao) {
      Situacao.efetivada => cs.receita,
      Situacao.pendente => cs.atencao,
      Situacao.atrasada => cs.despesa,
    };
    final corDoValor = switch (linha.tipo) {
      TipoDoExtrato.receita => cs.receita,
      TipoDoExtrato.despesa => cs.despesa,
      TipoDoExtrato.transferencia => cs.onSurface,
    };
    final conta = contaDaLinha(linha, c);
    final semConta = conta.isEmpty;
    final sub = c.contaId.value == null
        ? (semConta ? 'Sem conta' : conta)
        : switch ((linha.tipo, t.flow)) {
            (TipoDoExtrato.transferencia, 'in') => 'Transferência recebida',
            (TipoDoExtrato.transferencia, _) => 'Transferência enviada',
            _ => t.category,
          };
    final valor = linha.semSinal
        ? Fmt.money(linha.valor)
        : '${linha.valor < 0 ? '-' : '+'}${Fmt.money(linha.valor.abs())}';
    final situacao = switch (linha.situacao) {
      Situacao.efetivada => 'efetivado',
      Situacao.pendente => 'pendente',
      Situacao.atrasada => 'vencido',
    };

    final quantia = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        valor,
        maxLines: 1,
        style: AppTypography.bodySemiBoldTabular(corDoValor),
      ),
    );
    final botao = linha.efetivada
        ? const SizedBox.shrink()
        : TextButton(
            onPressed: () => _trocarSituacao(context),
            style: TextButton.styleFrom(
              foregroundColor: cs.primary,
              padding: const EdgeInsets.symmetric(horizontal: AppDimens.spaceMD),
              minimumSize: const Size(0, 32),
              // O desenho é compacto; o alvo continua com 48.
              tapTargetSize: MaterialTapTargetSize.padded,
              textStyle: AppTypography.captionSemiBold(cs.primary),
              shape: StadiumBorder(side: BorderSide(color: cs.outlineVariant)),
            ),
            child: const Text('Efetivar'),
          );

    // Com a letra grande o valor desce: ao lado, ele deixaria a descrição com
    // três letras.
    final embaixo = MediaQuery.textScalerOf(context).scale(10) > 13;

    final textos = ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySemiBold(cs.onSurface),
          ),
          Row(
            children: [
              Flexible(
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption(cs.onSurfaceVariant),
                ),
              ),
              if (linha.selo case final selo?) ...[
                const SizedBox(width: AppDimens.spaceXS + 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.spaceXS + 2),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppDimens.radiusXS),
                  ),
                  child: Text(selo,
                      style: AppTypography.captionSemiBold(cs.onSurfaceVariant)),
                ),
              ],
            ],
          ),
          if (embaixo) quantia,
        ],
      ),
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      button: true,
      label: [
        t.description,
        if (c.contaId.value == null && !semConta)
          contaDaLinha(linha, c, seta: 'para'),
        quantiaFalada(linha.valor, comSinal: !linha.semSinal),
        if (linha.selo case final selo?) selo,
        situacao,
        'dia ${linha.dia.day}',
      ].join(', '),
      onTap: () => _abrir(context),
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Mais opções'): () => _menu(context),
      },
      child: InkWell(
        excludeFromSemantics: true,
        onTap: () => _abrir(context),
        onLongPress: () => _menu(context),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: corDaSituacao),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          builder: (_, cor, filho) => CustomPaint(
            painter: _Fio(
              barra: cor!,
              fio: cs.outlineVariant,
              acima: !primeira,
              abaixo: !ultima,
            ),
            child: filho,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(eixoDaLinha - 24, AppDimens.spaceSM,
                AppDimens.spaceLG, AppDimens.spaceSM),
            child: Row(
              children: [
                _Circulo(
                  linha: linha,
                  aoTocar: () => _trocarSituacao(context),
                ),
                const SizedBox(width: AppDimens.spaceMD),
                Expanded(child: textos),
                const SizedBox(width: AppDimens.spaceMD),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!embaixo) ExcludeSemantics(child: quantia),
                    botao,
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// O ícone e a cor da categoria. Tocar nele troca a situação.
class _Circulo extends StatelessWidget {
  final LinhaDoExtrato linha;
  final VoidCallback aoTocar;

  const _Circulo({required this.linha, required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final categoria = linha.tipo == TipoDoExtrato.transferencia
        ? null
        : ResumoCardsController.instancia.categoriaPeloNome(linha.t.category);
    final cor = categoria?.cor ?? cs.primary;
    final icone = linha.tipo == TipoDoExtrato.transferencia
        ? PhosphorIconsLight.arrowsLeftRight
        : categoria?.icone ?? iconeDaCategoria(linha.t.category);
    final dica = !linha.efetivada
        ? 'Marcar como efetivado'
        : linha.tipo == TipoDoExtrato.transferencia
            ? 'Abrir a transferência'
            : 'Voltar para pendente';

    return Tooltip(
      message: dica,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: dica,
        child: InkResponse(
          onTap: aoTocar,
          radius: 28,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                // O fundo opaco por baixo esconde o fio que passa atrás.
                decoration: BoxDecoration(
                  color: Color.alphaBlend(cor.withValues(alpha: 0.16),
                      Theme.of(context).scaffoldBackgroundColor),
                  shape: BoxShape.circle,
                ),
                child: Icon(icone, size: AppDimens.iconMD, color: cor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A barra da situação e o fio do dia. Pintados, e não montados: medir a altura
/// da linha para esticar uma barra custaria um layout a mais por linha.
class _Fio extends CustomPainter {
  final Color barra;
  final Color fio;
  final bool acima;
  final bool abaixo;

  const _Fio({
    required this.barra,
    required this.fio,
    required this.acima,
    required this.abaixo,
  });

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(0, 6, 4, s.height - 6,
          topRight: const Radius.circular(2),
          bottomRight: const Radius.circular(2)),
      Paint()..color = barra,
    );
    final linha = Paint()
      ..color = fio
      ..strokeWidth = 1.5;
    final meio = s.height / 2;
    if (acima) {
      canvas.drawLine(
          const Offset(eixoDaLinha, 0), Offset(eixoDaLinha, meio), linha);
    }
    if (abaixo) {
      canvas.drawLine(
          Offset(eixoDaLinha, meio), Offset(eixoDaLinha, s.height), linha);
    }
  }

  @override
  bool shouldRepaint(_Fio o) =>
      o.barra != barra ||
      o.fio != fio ||
      o.acima != acima ||
      o.abaixo != abaixo;
}

/// "Nada aqui", com o atalho para resolver.
class NadaAqui extends StatelessWidget {
  final IconData icone;
  final String texto;
  final String acao;
  final VoidCallback aoAgir;
  final String titulo;

  const NadaAqui({
    super.key,
    required this.icone,
    required this.texto,
    required this.acao,
    required this.aoAgir,
    this.titulo = 'Nada aqui',
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppDimens.spaceXXXL, AppDimens.spaceHuge,
          AppDimens.spaceXXXL, recuoDoBotaoDeCriar),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: AppDimens.iconHero, color: cs.onSurfaceVariant),
          const SizedBox(height: AppDimens.spaceLG),
          Text(titulo,
              textAlign: TextAlign.center,
              style: AppTypography.heading3(cs.onSurface)),
          const SizedBox(height: AppDimens.spaceXS),
          Text(texto,
              textAlign: TextAlign.center,
              style: AppTypography.body(cs.onSurfaceVariant)),
          const SizedBox(height: AppDimens.spaceLG),
          TextButton(onPressed: aoAgir, child: Text(acao)),
        ],
      ),
    );
  }
}

/// A leitura falhou e não há nada guardado deste mês.
class NaoCarregou extends StatelessWidget {
  final ExtratoController c;
  const NaoCarregou(this.c, {super.key});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: NadaAqui(
          icone: PhosphorIconsLight.cloudSlash,
          titulo: 'Não deu para carregar',
          texto: 'Confira a conexão. Nada do que você lançou se perdeu.',
          acao: 'Tentar novamente',
          aoAgir: c.tentarDeNovo,
        ),
      );
}

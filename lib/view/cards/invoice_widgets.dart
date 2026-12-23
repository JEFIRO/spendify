// As peças que a lista, os detalhes e o card da tela inicial repetem: status
// da fatura, barra de limite, navegador de mês e a moldura do card.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/cards/card_visual.dart';
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/home/components/transactions_sheet.dart'
    show dataCurta;
import 'package:spendify/view/monthly/month_picker_sheet.dart';
import 'package:spendify/view/monthly/monthly_format.dart';

/// "em 21 dias", "há 3 dias". Nulo quando a contagem não ajuda: fatura paga.
String? contagemDoVencimento(FaturaDoCartao f, DateTime hoje) {
  if (f.status == StatusDaFatura.paga) return null;
  // Fatura vazia não atrasa: contar os dias dela pareceria uma cobrança.
  if (f.aPagar <= 0 && f.ciclo.vencimento.isBefore(soODia(hoje))) return null;
  final dias = diasEntre(hoje, f.ciclo.vencimento);
  if (dias == 0) return 'hoje';
  final n = dias.abs();
  final texto = '$n ${n == 1 ? 'dia' : 'dias'}';
  return dias > 0 ? 'em $texto' : 'há $texto';
}

/// "Vence em 12/jan. · em 21 dias".
String textoDoVencimento(FaturaDoCartao f, DateTime hoje) {
  final verbo = f.ciclo.vencimento.isBefore(soODia(hoje)) ? 'Venceu' : 'Vence';
  final contagem = contagemDoVencimento(f, hoje);
  return '$verbo em ${dataCurta(f.ciclo.vencimento)}'
      '${contagem == null ? '' : ' · $contagem'}';
}

Color corDoStatus(StatusDaFatura s, ColorScheme cs) => switch (s) {
      StatusDaFatura.aberta => cs.primary,
      StatusDaFatura.fechada => AppColor.warning,
      StatusDaFatura.vencida => cs.error,
      StatusDaFatura.paga => AppColor.income,
      StatusDaFatura.parcial => AppColor.catCar,
    };

/// A cor do valor de uma fatura: coral só quando ela venceu sem pagamento.
Color corDoValorDaFatura(FaturaDoCartao f, ColorScheme cs) =>
    f.status == StatusDaFatura.vencida
        ? tintaLegivel(cs.error, cs.surfaceContainerLow)
        : cs.onSurface;

/// Um rótulo curto sobre a própria cor, clareada. O texto é escurecido até ser
/// lido: âmbar sobre âmbar claro não se lê.
class SeloTingido extends StatelessWidget {
  final String texto;
  final Color cor;

  const SeloTingido({super.key, required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fundo =
        Color.alphaBlend(cor.withValues(alpha: 0.16), cs.surfaceContainerLow);
    return AnimatedContainer(
      duration: ContasTokens.troca,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texto,
        style: ContasTokens.rotuloPequeno(tintaLegivel(cor, fundo))
            .copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class InvoiceStatusChip extends StatelessWidget {
  final StatusDaFatura status;
  const InvoiceStatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) => SeloTingido(
        texto: status.rotulo,
        cor: corDoStatus(status, Theme.of(context).colorScheme),
      );
}

/// O limite usado. Primária; âmbar acima de 80%; coral acima de 95%.
class LimitBar extends StatelessWidget {
  final double fracao;
  final double altura;

  const LimitBar({super.key, required this.fracao, this.altura = 6});

  static Color corPara(double fracao, ColorScheme cs) {
    if (fracao > 0.95) return cs.error;
    if (fracao > 0.80) return AppColor.warning;
    return cs.primary;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final parte = fracao.isFinite ? fracao.clamp(0.0, 1.0) : 0.0;

    return Semantics(
      label: 'Limite usado: ${Fmt.percent(fracao)}',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: parte),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : ContasTokens.troca,
          curve: ContasTokens.easeTroca,
          builder: (_, v, __) => SizedBox(
            height: altura,
            width: double.infinity,
            child: ColoredBox(
              color: cs.surfaceContainerHighest,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: v,
                child: ColoredBox(color: corPara(fracao, cs)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Disponível R$ X de R$ Y", ou o quanto passou do limite.
String textoDoLimite(LimiteDoCartao l) {
  if (!l.informado) return 'Limite não informado';
  return l.disponivel < 0
      ? '${Fmt.money(-l.disponivel)} acima do limite de ${Fmt.money(l.total!)}'
      : 'Disponível ${Fmt.money(l.disponivel)} de ${Fmt.money(l.total!)}';
}

/// "< Janeiro/2027 >" com o status da fatura. Escreve no mês do app: navegar
/// aqui é trocar o mês na tela inicial também.
class InvoiceNavigator extends StatelessWidget {
  final SelectedMonthController mes;
  final StatusDaFatura status;

  const InvoiceNavigator({super.key, required this.mes, required this.status});

  @override
  Widget build(BuildContext context) {
    final atual = mes.mesSelecionado.value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SeletorDeMesDoApp(
          mes: mes,
          texto: '${MonthlyFmt.nomeDoMes(atual)}/${atual.year}',
        ),
        InvoiceStatusChip(status: status),
      ],
    );
  }
}

/// A `BarraDeMes` de Contas, com as cores do tema.
class SeletorDeMesDoApp extends StatelessWidget {
  final SelectedMonthController mes;
  final String? texto;

  const SeletorDeMesDoApp({super.key, required this.mes, this.texto});

  @override
  Widget build(BuildContext context) => Obx(
        () => BarraDeMes(
          esquema: Theme.of(context).colorScheme,
          nomeDoMes: texto ?? MonthlyFmt.nomeDoMes(mes.mesPedido.value),
          podeVoltar: mes.podeVoltar,
          podeAvancar: mes.podeAvancar,
          onVoltar: mes.voltarUmMes,
          onAvancar: mes.avancarUmMes,
          onAbrirSeletor: () => abrirSeletorDeMes(context, mes),
        ),
      );
}

/// O card do módulo: o mesmo tom, borda e canto dos cards do Resumo, sem o
/// cabeçalho deles.
class CardDoModulo extends StatelessWidget {
  final Widget filho;
  final VoidCallback? aoTocar;
  final EdgeInsets padding;

  const CardDoModulo({
    super.key,
    required this.filho,
    this.aoTocar,
    this.padding = const EdgeInsets.all(ResumoTokens.pad),
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ResumoTokens.raio),
        side: BorderSide(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(padding: padding, child: filho),
      ),
    );
  }
}

/// Acima disto, o que ficava lado a lado passa a ficar empilhado — o mesmo
/// limite da lista de despesas do Resumo.
bool fonteGrande(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.2;

/// O botão cheio do módulo: pílula na cor primária.
ButtonStyle estiloDaPilula(ColorScheme cs) => FilledButton.styleFrom(
      backgroundColor: cs.primary,
      foregroundColor: cs.onPrimary,
      disabledBackgroundColor: cs.surfaceContainerHighest,
      disabledForegroundColor: cs.onSurfaceVariant,
      minimumSize: const Size(64, 48),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      textStyle: ContasTokens.botao(cs.onPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    );

/// O secundário: a mesma pílula em lavanda.
ButtonStyle estiloDaPilulaClara(ColorScheme cs) => estiloDaPilula(cs).copyWith(
      backgroundColor: WidgetStatePropertyAll(cs.primaryContainer),
      foregroundColor: WidgetStatePropertyAll(cs.onPrimaryContainer),
    );

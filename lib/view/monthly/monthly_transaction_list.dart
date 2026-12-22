// Lista de transações do mês: cabeçalho de dia + linhas.
//
// Mora num arquivo próprio porque dois lugares a usam — a home mesclada e a
// tela de demonstração. Em vez de um widget rolável fechado, expõe os grupos
// como uma lista de widgets: a home os põe num SliverList e a demonstração num
// ListView, cada uma com a rolagem que já tem.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/monthly/daily_spots.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/view/monthly/monthly_format.dart';
import 'package:spendify/view/monthly/monthly_tokens.dart';

/// Os grupos por dia do mês carregado, prontos para entrar em qualquer
/// scrollable. `chaveDe` entrega a GlobalKey de cada DIA — a unidade virou o
/// dia, porque é o dia que o gráfico desenha e para onde o toque leva.
List<Widget> gruposDeTransacoes({
  required SelectedMonthController ctrl,
  required GlobalKey Function(String) chaveDe,
}) {
  final destacado = ctrl.destacada.value;
  return [
    for (final grupo in ctrl.porDia)
      GrupoDoDia(
        key: chaveDe(PontoDoEixo.chaveDe(grupo.key)),
        dia: grupo.key,
        itens: grupo.value,
        destacado: destacado == PontoDoEixo.chaveDe(grupo.key),
        onTocar: ctrl.destacar,
      ),
  ];
}

// ─────────────────────────────────────────────────────────────────────────────
// Lista
// ─────────────────────────────────────────────────────────────────────────────

class GrupoDoDia extends StatelessWidget {
  final DateTime dia;
  final List<Transaction> itens;

  /// O dia inteiro está destacado, porque o toque no gráfico aponta para um
  /// dia. A lista segue mostrando cada transação separada.
  final bool destacado;
  final ValueChanged<String?> onTocar;

  const GrupoDoDia({
    super.key,
    required this.dia,
    required this.itens,
    required this.destacado,
    required this.onTocar,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    final chave = PontoDoEixo.chaveDe(dia);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTocar(destacado ? null : chave),
      child: AnimatedContainer(
        duration: MonthlyTokens.trocaDeMes,
        curve: MonthlyTokens.easeTroca,
        decoration: BoxDecoration(
          color: destacado ? pal.destaque : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: destacado ? pal.coral : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MonthlyTokens.padHorizontal,
                20,
                MonthlyTokens.padHorizontal,
                8,
              ),
              child: Text(
                MonthlyFmt.diaPorExtenso(dia),
                style: MonthlyTokens.cabecalhoDeDia(
                  destacado ? pal.coral : pal.sublinhado,
                ),
              ),
            ),
            for (final t in itens)
              LinhaDeTransacao(transacao: t, destacada: false, onTocar: null),
          ],
        ),
      ),
    );
  }
}

class LinhaDeTransacao extends StatelessWidget {
  final Transaction transacao;
  final bool destacada;
  final VoidCallback? onTocar;

  const LinhaDeTransacao({
    super.key,
    required this.transacao,
    required this.destacada,
    required this.onTocar,
  });

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    final gasto = transacao.isGasto;
    final corValor = gasto
        ? pal.negativo
        : (transacao.valor > 0
            ? pal.positivo
            : pal.textoPrimario);

    return InkWell(
      onTap: onTocar,
      child: AnimatedContainer(
        duration: MonthlyTokens.trocaDeMes,
        curve: MonthlyTokens.easeTroca,
        padding: const EdgeInsets.symmetric(
          horizontal: MonthlyTokens.padHorizontal,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: destacada ? pal.destaque : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: destacada ? pal.coral : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: [
            // Selo da categoria
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: pal.seloFundo,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: pal.seloBorda),
              ),
              child: Icon(
                iconeDaCategoria(transacao.categoria),
                size: 18,
                color: gasto
                    ? pal.coral
                    : pal.textoSecundario,
              ),
            ),
            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transacao.descricao,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        MonthlyTokens.itemTitulo(pal.textoPrimario),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        transacao.categoria,
                        style: MonthlyTokens.rotuloPequeno(
                          pal.textoSecundario,
                        ),
                      ),
                      if (transacao.pendente) ...[
                        const SizedBox(width: 6),
                        const Selo(texto: 'previsto'),
                      ],
                      // Sem conta, o lancamento nao tem ponto no grafico. O selo
                      // explica a ausencia: ou foi no cartao (sai da conta quando
                      // a fatura e paga), ou ficou mesmo sem conta.
                      if (!transacao.afetaSaldoDeConta &&
                          !transacao.pendente) ...[
                        const SizedBox(width: 6),
                        Selo(
                          texto: transacao.noCartao ? 'no cartão' : 'sem conta',
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(MonthlyFmt.moeda(transacao.valor),
                    style: MonthlyTokens.itemValor(corValor)),
                const SizedBox(height: 2),
                Text(
                  MonthlyFmt.hora(transacao.data),
                  style: MonthlyTokens.rotuloPequeno(pal.textoTerciario),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Selo de uma palavra ao lado da categoria. Explica por que uma linha da
/// lista não tem ponto correspondente no gráfico.
class Selo extends StatelessWidget {
  final String texto;
  const Selo({super.key, required this.texto});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: pal.pilula,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        texto,
        style: MonthlyTokens.rotuloPequeno(pal.textoSecundario)
            .copyWith(fontSize: 11),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Estados
// ─────────────────────────────────────────────────────────────────────────────

/// Carregamento: três linhas na medida das reais, para a lista não saltar
/// quando os dados chegam.
class ListaCarregando extends StatelessWidget {
  const ListaCarregando({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return ListView(
      padding: const EdgeInsets.only(top: 24),
      physics: const NeverScrollableScrollPhysics(),
      // Vive dentro de um sliver, que não limita a altura: sem isto a lista
      // pede espaço infinito e o render quebra.
      shrinkWrap: true,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MonthlyTokens.padHorizontal,
              vertical: 12,
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: pal.esqueleto,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          height: 11,
                          width: 150,
                          color: pal.esqueleto),
                      const SizedBox(height: 7),
                      Container(
                          height: 9, width: 80, color: pal.esqueleto),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class ListaVazia extends StatelessWidget {
  final DateTime mes;
  const ListaVazia({super.key, required this.mes});

  @override
  Widget build(BuildContext context) {
    final pal = MonthlyPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(PhosphorIconsLight.receipt,
                size: 26, color: pal.iconeApagado),
            const SizedBox(height: 12),
            Text(
              'Nada lançado em ${MonthlyFmt.nomeDoMes(mes).toLowerCase()} ainda.',
              textAlign: TextAlign.center,
              style:
                  MonthlyTokens.rotuloDestaque(pal.textoSecundario),
            ),
          ],
        ),
      ),
    );
  }
}

// A folha que lista um recorte do mês: as receitas consideradas na economia,
// as despesas consideradas, ou as transações de uma categoria.
//
// Por que uma folha e não a tela de Receitas/Despesas: aquelas telas filtram
// por tipo, não por "considerar na economia mensal" nem por categoria, e o
// chevron do card promete exatamente a lista que o número dele somou. Mandar
// para uma tela que mostra outro conjunto faria o total parecer errado.
//
// Tocar numa linha abre os Detalhes da movimentação — o mesmo destino das
// outras listas do app.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/entry_form.dart' show TransactionType;
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';

/// Abre a folha. `total` já vem somado por quem chamou: é o mesmo número do
/// card, e recalculá-lo aqui criaria um segundo total para discordar do
/// primeiro.
Future<void> abrirFolhaDeTransacoes(
  BuildContext context, {
  required String titulo,
  required String subtitulo,
  required List<Transaction> transacoes,
  required double total,
  required Color corDoTotal,
  required IconData Function(Transaction) icone,
  required Color Function(Transaction) cor,
}) {
  final cs = Theme.of(context).colorScheme;

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: cs.surfaceContainerLow,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _FolhaDeTransacoes(
      titulo: titulo,
      subtitulo: subtitulo,
      transacoes: transacoes,
      total: total,
      corDoTotal: corDoTotal,
      icone: icone,
      cor: cor,
    ),
  );
}

class _FolhaDeTransacoes extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final List<Transaction> transacoes;
  final double total;
  final Color corDoTotal;
  final IconData Function(Transaction) icone;
  final Color Function(Transaction) cor;

  const _FolhaDeTransacoes({
    required this.titulo,
    required this.subtitulo,
    required this.transacoes,
    required this.total,
    required this.corDoTotal,
    required this.icone,
    required this.cor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        // Nunca passa de 80% da tela: a folha precisa continuar parecendo uma
        // folha, com o conteúdo de trás aparecendo por cima dela.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(titulo, style: ResumoTokens.titulo(cs)),
                        const SizedBox(height: 2),
                        Text(subtitulo, style: ResumoTokens.rotulo(cs)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    Fmt.money(total),
                    style: ResumoTokens.valor(corDoTotal)
                        .copyWith(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: cs.outlineVariant),
            Flexible(
              child: transacoes.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: VazioDoCard(
                        icone: PhosphorIconsLight.listDashes,
                        mensagem: 'Nenhuma movimentação neste recorte.',
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: transacoes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (_, i) => _Linha(
                        t: transacoes[i],
                        icone: icone(transacoes[i]),
                        cor: cor(transacoes[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Linha extends StatelessWidget {
  final Transaction t;
  final IconData icone;
  final Color cor;

  const _Linha({required this.t, required this.icone, required this.cor});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final entrada = t.valor > 0;

    return InkWell(
      onTap: () => Get.to(
        () => EntryDetailScreen(
          id: t.id,
          tipo: entrada ? TransactionType.income : TransactionType.expense,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            DiscoDeCategoria(cor: cor, icone: icone, tamanho: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.descricao,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ResumoTokens.nome(cs).copyWith(fontSize: 15),
                  ),
                  Text(
                    t.pendente ? '${t.categoria} · Previsto' : t.categoria,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ResumoTokens.rotulo(cs),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  Fmt.money(t.valor.abs()),
                  style: ResumoTokens.valor(
                    entrada ? AppColor.income : cs.error,
                  ).copyWith(fontSize: 15),
                ),
                Text(
                  dataCurta(t.data),
                  style: ResumoTokens.rotulo(cs).copyWith(fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "22/set. 09:17" — dia, mês abreviado e hora, em minúsculas.
///
/// Montada peça a peça em vez de num padrão só: conforme a versão dos dados de
/// locale, `MMM` do pt-BR vem "set." ou "Set", com e sem ponto. Um padrão com
/// o ponto escrito à mão daria "set.." em metade dos casos; aqui o ponto é
/// posto uma vez, e a caixa é resolvida sempre.
String dataCurta(DateTime d) {
  final dia = DateFormat('dd', Fmt.locale).format(d);
  var mes = DateFormat('MMM', Fmt.locale).format(d).toLowerCase();
  // pt-BR às vezes já devolve o mês com ponto, às vezes não.
  if (!mes.endsWith('.')) mes = '$mes.';
  // Lançamento sem hora chega como meia-noite. Repetir "00:00" em toda linha
  // da lista parecia defeito; quem tem hora de verdade continua mostrando.
  final semHora = d.hour == 0 && d.minute == 0;
  if (semHora) return '$dia/$mes';
  return '$dia/$mes ${DateFormat('HH:mm', Fmt.locale).format(d)}';
}

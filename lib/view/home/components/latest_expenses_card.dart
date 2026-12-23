// O card "Últimas despesas" do Resumo.
//
// As cinco despesas mais recentes do MÊS SELECIONADO, nunca "as cinco
// últimas do ledger": em janeiro, olhando para novembro, o cliente quer ver
// novembro.
//
// O defeito do app de referência que este card não repete: lá a hashtag
// escorre por cima da data. Aqui a coluna de texto é `Expanded` com uma linha
// e reticências, a coluna de valor/data tem largura mínima garantida, e a
// hashtag ainda recebe um teto próprio de caracteres. Em fonte grande do
// sistema os dois lados continuam separados — é o que
// test/resumo_cards_widget_test.dart afirma.
//
// A hashtag só existe quando o cliente criou: nada aqui deriva marcador da
// descrição.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/home_controller/resumo_cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/monthly/resumo_cards.dart';
import 'package:spendify/model/wallet/entry_form.dart' show TransactionType;
import 'package:spendify/view/home/components/resumo_card.dart';
import 'package:spendify/view/home/components/transactions_sheet.dart';
import 'package:spendify/view/shared/obx_na_vez.dart';
import 'package:spendify/view/wallet/entry_detail_screen.dart';
import 'package:spendify/view/wallet/entry_list_screen.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';

/// Quantos caracteres da hashtag cabem antes das reticências. Um marcador
/// longo não pode empurrar a data para fora da linha.
const int maxCaracteresDaHashtag = 24;

class CardDeUltimasDespesas extends StatelessWidget {
  final bool valoresVisiveis;

  const CardDeUltimasDespesas({super.key, required this.valoresVisiveis});

  @override
  Widget build(BuildContext context) {
    final prefs = ResumoCardsController.instancia;
    final mes = Get.find<SelectedMonthController>();

    return ObxNaVez(() {
      if (!prefs.visivel(CardDoResumo.ultimasDespesas)) {
        return const SizedBox.shrink();
      }

      final mesSelecionado = mes.mesSelecionado.value;
      final despesas = ultimasDespesas(mes.transacoes, mesSelecionado);

      return ResumoCard(
        titulo: 'Últimas despesas',
        rotuloDeAbrir: 'Abrir a tela de Despesas',
        aoAbrir: () => Get.to(
          () => const EntryListScreen(tipo: TransactionType.expense),
        ),
        acoes: [
          AcaoDoCard(
            rotulo: 'Ocultar card',
            icone: PhosphorIconsLight.eyeSlash,
            aoEscolher: () => prefs.ocultar(CardDoResumo.ultimasDespesas),
          ),
        ],
        filho: mes.esperando
            ? const EsqueletoDoCard(linhas: 4, alturaDaLinha: 56)
            : despesas.isEmpty
                ? VazioDoCard(
                    icone: PhosphorIconsLight.receipt,
                    mensagem:
                        'Nenhuma despesa em ${Fmt.monthName(mesSelecionado)}.',
                    rotuloDaAcao: 'Lançar despesa',
                    aoAgir: () => Get.to(
                      () => const NewEntryScreen(
                        tipo: TransactionType.expense,
                      ),
                    ),
                  )
                : _LinhaDoTempo(
                    despesas: despesas,
                    valoresVisiveis: valoresVisiveis,
                  ),
      );
    });
  }
}

/// Os itens ligados por um fio vertical entre os avatares.
class _LinhaDoTempo extends StatelessWidget {
  final List<Transaction> despesas;
  final bool valoresVisiveis;

  const _LinhaDoTempo({required this.despesas, required this.valoresVisiveis});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < despesas.length; i++)
          _resolvido(
            despesas[i],
            // O fio liga um avatar ao próximo; o último não tem a quem ligar.
            ligaAbaixo: i < despesas.length - 1,
          ),
      ],
    );
  }

  /// Resolve a categoria e a conta nos controladores e entrega o item pronto.
  ///
  /// A busca mora aqui e não dentro do item: assim `ItemDeDespesa` não depende
  /// de controlador nenhum e o teste de widget consegue montá-lo sozinho, que
  /// é como a regra do texto que não vaza por cima da data é afirmada
  /// (test/resumo_cards_widget_test.dart).
  Widget _resolvido(Transaction t, {required bool ligaAbaixo}) {
    final categoria =
        ResumoCardsController.instancia.categoriaPeloNome(t.categoria);
    final conta = AccountsMonthController.instancia.porId(t.contaId);

    return ItemDeDespesa(
      key: ValueKey(t.id),
      t: t,
      corDaCategoria: categoria?.cor,
      iconeDaCategoria: categoria?.icone ?? iconeDaCategoria(t.categoria),
      nomeDaConta: rotuloDeOrigem(t, conta?.nome),
      valoresVisiveis: valoresVisiveis,
      ligaAbaixo: ligaAbaixo,
    );
  }
}

/// De onde a despesa saiu, na segunda linha do item.
///
/// Compra no cartão não tem conta: ela é despesa no dia da compra, mas o
/// dinheiro só sai quando a fatura é paga. Já a conta fixa cadastrada sem
/// conta também não tem, e não é cartão — por isso a regra olha `noCartao`.
String rotuloDeOrigem(Transaction t, String? nomeDaConta) {
  if (nomeDaConta != null) return nomeDaConta;
  if (t.noCartao) return 'Cartão';
  return t.contaId == null ? 'Sem conta' : '—';
}

/// Um item da linha do tempo. Público e sem controlador por dentro: tudo que
/// ele mostra chega por parâmetro.
class ItemDeDespesa extends StatelessWidget {
  final Transaction t;

  /// Nulo cai na cor de ação do tema — é o caso da categoria que o cliente
  /// apagou e ainda aparece em lançamentos antigos.
  final Color? corDaCategoria;

  final IconData iconeDaCategoria;
  final String nomeDaConta;
  final bool valoresVisiveis;
  final bool ligaAbaixo;

  const ItemDeDespesa({
    super.key,
    required this.t,
    required this.corDaCategoria,
    required this.iconeDaCategoria,
    required this.nomeDaConta,
    required this.valoresVisiveis,
    required this.ligaAbaixo,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cor = corDaCategoria ?? cs.primary;
    final icone = iconeDaCategoria;
    final hashtag = t.primeiroMarcador;

    // Em fonte grande do sistema, valor e data simplesmente não cabem ao lado
    // da descrição: numa tela de 360pt sobram ~200pt para os dois, e a 2x a
    // data sozinha pede mais do que isso. Acima deste limite a linha vira duas
    // — descrição em cima, valor e data embaixo —, em vez de a coluna da
    // direita estourar por cima do texto. É o defeito que o app de referência
    // tem, e `test/resumo_cards_widget_test.dart` o afirma impossível aqui.
    final empilhado = MediaQuery.textScalerOf(context).scale(1) > 1.2;

    final quantia = Text(
      valoresVisiveis ? Fmt.money(t.valor.abs()) : r'R$ •••',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: ResumoTokens.valor(cs.error),
    );

    final quando = Text(
      dataCurta(t.data),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: ResumoTokens.rotulo(cs).copyWith(fontSize: 12),
    );

    return Semantics(
      button: true,
      label: 'Abrir os detalhes de ${t.descricao}',
      child: InkWell(
        onTap: () => Get.to(
          () => EntryDetailScreen(id: t.id, tipo: TransactionType.expense),
        ),
        borderRadius: BorderRadius.circular(16),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── O trilho: disco em cima, fio descendo ──────────────────
              SizedBox(
                width: ResumoTokens.avatarDespesa,
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    DiscoDeCategoria(
                      cor: cor,
                      icone: icone,
                      tamanho: ResumoTokens.avatarDespesa,
                    ),
                    if (ligaAbaixo)
                      Expanded(
                        child: Center(
                          child: Container(
                            width: 1.5,
                            decoration: BoxDecoration(
                              color: cs.outlineVariant,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(height: 8),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // ── O texto ───────────────────────────────────────────────
              // Expanded, uma linha e reticências nos dois textos: é o que
              // impede a hashtag de invadir a coluna da direita.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t.descricao,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ResumoTokens.nome(cs),
                      ),
                      const SizedBox(height: 2),
                      _Subtitulo(conta: nomeDaConta, hashtag: hashtag),
                      if (empilhado) ...[
                        const SizedBox(height: 6),
                        // Wrap, não Row: com fonte muito grande valor e data
                        // passam a ocupar uma linha cada, sem estourar — um
                        // Row precisaria de reticências na data.
                        Wrap(
                          spacing: 10,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [quantia, quando],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (!empilhado) ...[
                const SizedBox(width: 10),

                // ── Valor e data ────────────────────────────────────────
                // A largura mínima é o acordo: o texto da esquerda encolhe,
                // esta coluna não. Sem ela a data seria a primeira a sumir.
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 86),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        quantia,
                        const SizedBox(height: 2),
                        quando,
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Nubank · #viagem" — a conta em cinza, a hashtag na cor de ação.
///
/// Um `RichText` não serviria: com um span só, a hashtag longa empurraria a
/// linha inteira e as reticências cairiam no meio do nome da conta. Aqui os
/// dois são widgets, e cada um tem o seu limite — a conta cede primeiro
/// (`Flexible`), a hashtag tem teto de caracteres e também cede.
class _Subtitulo extends StatelessWidget {
  final String conta;
  final String? hashtag;

  const _Subtitulo({required this.conta, required this.hashtag});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final marcador = _encurtar(hashtag);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            conta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ResumoTokens.rotulo(cs),
          ),
        ),
        if (marcador != null) ...[
          Text(' · ', style: ResumoTokens.rotulo(cs)),
          Flexible(
            child: Text(
              marcador,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ResumoTokens.rotulo(cs).copyWith(
                color: cs.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// "#viagemdefimdeanocomafamilia" vira "#viagemdefimdeanocomaf…".
  static String? _encurtar(String? bruto) {
    final t = bruto?.trim();
    if (t == null || t.isEmpty) return null;
    final comCerquilha = t.startsWith('#') ? t : '#$t';
    if (comCerquilha.length <= maxCaracteresDaHashtag) return comCerquilha;
    return '${comCerquilha.substring(0, maxCaracteresDaHashtag - 1)}…';
  }
}

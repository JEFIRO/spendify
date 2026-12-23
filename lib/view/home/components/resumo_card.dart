// A casca que os quatro cards do Resumo compartilham, e os tokens deles.
//
// Os prints de referência são escuros; este app é claro. Então nada aqui
// escreve hex: toda cor sai de `Theme.of(context).colorScheme`, e os dois
// temas nascem juntos. O que foi copiado da referência é a estrutura — card
// de cantos largos, título à esquerda, ações no canto, bloco embutido para o
// total — e não a paleta.
//
// Receita e despesa continuam vindo de `AppColor`: mint entra, coral sai. É o
// par semântico do DESIGN.md, e ele é o mesmo nos dois temas de propósito.

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shimmer/shimmer.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/formatters.dart';
import 'package:spendify/view/shared/valor_contado.dart';

/// Medidas e estilos dos cards do Resumo. Nenhum widget deles escreve número
/// solto: tudo sai daqui, para os quatro ficarem na mesma métrica.
class ResumoTokens {
  ResumoTokens._();

  static const double raio = 28;
  static const double raioInterno = 20;
  static const double pad = 20;
  static const double vaoEntreCards = 16;
  static const double margemLateral = 20;

  /// Avatar da conta no card "Contas".
  static const double avatarConta = 48;

  /// Disco de categoria na linha do tempo de "Últimas despesas".
  static const double avatarDespesa = 56;

  /// Uma duração só para a troca de mês: os quatro cards mudam juntos, não em
  /// quatro tempos diferentes.
  static const Duration troca = Duration(milliseconds: 320);
  static const Curve easeTroca = Curves.easeOutCubic;

  /// Quanto o arco e a rosca levam para se redesenhar.
  static const Duration desenho = Duration(milliseconds: 520);

  static TextStyle titulo(ColorScheme cs) => TextStyle(
        color: cs.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.2,
      );

  static TextStyle nome(ColorScheme cs) => TextStyle(
        color: cs.onSurface,
        fontSize: 17,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        height: 1.25,
      );

  static TextStyle rotulo(ColorScheme cs) => TextStyle(
        color: cs.onSurfaceVariant,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.3,
      );

  /// Toda quantia é tabular: sem isso a coluna de valores treme ao trocar de
  /// mês. É a regra do DESIGN.md.
  static TextStyle valor(Color cor) => TextStyle(
        color: cor,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle valorPequeno(Color cor) => TextStyle(
        color: cor,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle valorGrande(Color cor) => TextStyle(
        color: cor,
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.8,
        height: 1.1,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// A cor de uma quantia com sinal: coral quando sai, cor normal quando é
  /// zero. Zero em coral sugeriria um problema que não existe.
  static Color corDoSaldo(double v, ColorScheme cs) =>
      v < 0 ? cs.error : cs.onSurface;

  /// A cor da economia: verde quando guardou, coral quando as despesas
  /// passaram das receitas.
  static Color corDaEconomia(double v, ColorScheme cs) {
    if (v > 0) return AppColor.income;
    if (v < 0) return cs.error;
    return cs.onSurface;
  }
}

/// Opção do menu `more_vert` do card ou de uma linha dele.
@immutable
class AcaoDoCard {
  final String rotulo;
  final IconData icone;
  final VoidCallback aoEscolher;

  /// Mostra um check à esquerda: serve às opções que ligam e desligam, como
  /// "Incluir previstas".
  final bool? ligada;

  const AcaoDoCard({
    required this.rotulo,
    required this.icone,
    required this.aoEscolher,
    this.ligada,
  });
}

/// O card do Resumo: fundo `surfaceContainerLow`, cantos largos, título à
/// esquerda e as ações no canto.
///
/// `aoAbrir` vira o ícone `open_in_new`, que leva à tela completa com o MESMO
/// mês — e é por isso que nenhum card recebe mês por parâmetro: todos leem o
/// do cabeçalho.
class ResumoCard extends StatelessWidget {
  final String titulo;
  final Widget filho;

  /// Vai à tela completa correspondente. Sem ele, o ícone não aparece.
  final VoidCallback? aoAbrir;

  /// Rótulo acessível do `open_in_new`, já que o ícone não diz para onde vai.
  final String? rotuloDeAbrir;

  final List<AcaoDoCard> acoes;

  /// Recolhe e expande o corpo. Só "Despesas por categoria" usa.
  final bool? aberto;
  final VoidCallback? aoAlternar;

  const ResumoCard({
    super.key,
    required this.titulo,
    required this.filho,
    this.aoAbrir,
    this.rotuloDeAbrir,
    this.acoes = const [],
    this.aberto,
    this.aoAlternar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ResumoTokens.margemLateral,
        0,
        ResumoTokens.margemLateral,
        ResumoTokens.vaoEntreCards,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(ResumoTokens.raio),
          // Uma borda fina em vez de sombra: no claro o card é branco sobre
          // papel quente, e sem ela a quina se perde. O DESIGN.md pede
          // profundidade por tom, não por halo.
          border: Border.all(color: cs.outlineVariant, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Cabecalho(
              titulo: titulo,
              aoAbrir: aoAbrir,
              rotuloDeAbrir: rotuloDeAbrir,
              acoes: acoes,
              aberto: aberto,
              aoAlternar: aoAlternar,
            ),
            // AnimatedSize em vez de trocar o filho por SizedBox: o chevron e
            // o corpo andam juntos, e a lista não dá um pulo.
            AnimatedSize(
              duration: ResumoTokens.troca,
              curve: ResumoTokens.easeTroca,
              alignment: Alignment.topCenter,
              child: (aberto ?? true)
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        ResumoTokens.pad,
                        0,
                        ResumoTokens.pad,
                        ResumoTokens.pad,
                      ),
                      child: filho,
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}

class _Cabecalho extends StatelessWidget {
  final String titulo;
  final VoidCallback? aoAbrir;
  final String? rotuloDeAbrir;
  final List<AcaoDoCard> acoes;
  final bool? aberto;
  final VoidCallback? aoAlternar;

  const _Cabecalho({
    required this.titulo,
    required this.aoAbrir,
    required this.rotuloDeAbrir,
    required this.acoes,
    required this.aberto,
    required this.aoAlternar,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final linha = Row(
      children: [
        Expanded(
          child: Text(
            titulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: ResumoTokens.titulo(cs),
          ),
        ),
        if (aberto != null)
          AnimatedRotation(
            turns: aberto! ? 0.5 : 0,
            duration: ResumoTokens.troca,
            curve: ResumoTokens.easeTroca,
            child: Icon(
              Icons.keyboard_arrow_down,
              size: 24,
              color: cs.onSurfaceVariant,
            ),
          ),
        if (aoAbrir != null)
          IconButton(
            onPressed: aoAbrir,
            tooltip: rotuloDeAbrir ?? 'Abrir $titulo',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.open_in_new, size: 20, color: cs.onSurfaceVariant),
          ),
        if (acoes.isNotEmpty) MenuDoCard(acoes: acoes),
      ],
    );

    // O cabeçalho inteiro é o alvo de recolher, não só o chevron: um alvo de
    // 24px no canto é pequeno demais para o polegar.
    final conteudo = Padding(
      // Menos recuo à direita: os IconButtons já trazem a própria folga.
      padding: EdgeInsets.fromLTRB(
        ResumoTokens.pad,
        aoAlternar == null ? ResumoTokens.pad : 8,
        aoAbrir == null && acoes.isEmpty ? ResumoTokens.pad : 8,
        aoAlternar == null ? 14 : 6,
      ),
      child: linha,
    );

    if (aoAlternar == null) return conteudo;
    return Semantics(
      button: true,
      expanded: aberto,
      label: aberto! ? 'Recolher $titulo' : 'Expandir $titulo',
      child: InkWell(
        onTap: aoAlternar,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(ResumoTokens.raio),
        ),
        child: conteudo,
      ),
    );
  }
}

/// O `more_vert` do card e das linhas dele.
class MenuDoCard extends StatelessWidget {
  final List<AcaoDoCard> acoes;
  final double tamanho;

  const MenuDoCard({super.key, required this.acoes, this.tamanho = 20});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return PopupMenuButton<int>(
      tooltip: 'Mais opções',
      padding: EdgeInsets.zero,
      // 40×40 é o alvo mínimo confortável; sem isto o IconButton compacto cai
      // para 32 e o polegar erra.
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      icon: Icon(Icons.more_vert, size: tamanho, color: cs.onSurfaceVariant),
      color: cs.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ResumoTokens.raioInterno),
        side: BorderSide(color: cs.outlineVariant),
      ),
      onSelected: (i) => acoes[i].aoEscolher(),
      itemBuilder: (_) => [
        for (var i = 0; i < acoes.length; i++)
          PopupMenuItem<int>(
            value: i,
            height: 44,
            child: Row(
              children: [
                Icon(acoes[i].icone, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    acoes[i].rotulo,
                    style: TextStyle(color: cs.onSurface, fontSize: 14),
                  ),
                ),
                if (acoes[i].ligada == true) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check, size: 18, color: cs.primary),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Bloco embutido no card — a linha "Total" do card de contas e a lista da
/// rosca. Um degrau de tom acima do card, sem borda: dois contornos aninhados
/// deixariam o card parecido com uma tabela.
class BlocoInterno extends StatelessWidget {
  final Widget filho;
  final EdgeInsets padding;

  const BlocoInterno({
    super.key,
    required this.filho,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(ResumoTokens.raioInterno),
      ),
      child: filho,
    );
  }
}

/// O vazio de um card: uma frase curta e, quando há o que fazer, um botão.
class VazioDoCard extends StatelessWidget {
  final IconData icone;
  final String mensagem;
  final String? rotuloDaAcao;
  final VoidCallback? aoAgir;

  const VazioDoCard({
    super.key,
    required this.icone,
    required this.mensagem,
    this.rotuloDaAcao,
    this.aoAgir,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        children: [
          Icon(icone, size: 28, color: cs.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(
            mensagem,
            textAlign: TextAlign.center,
            style: ResumoTokens.rotulo(cs).copyWith(fontSize: 14),
          ),
          if (rotuloDaAcao != null && aoAgir != null) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: aoAgir,
              style: TextButton.styleFrom(
                foregroundColor: cs.primary,
                backgroundColor: cs.primaryContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                rotuloDaAcao!,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// O erro de um card: o card não some, ele diz o que houve e oferece de novo.
class ErroDoCard extends StatelessWidget {
  final String mensagem;
  final VoidCallback? aoTentarDeNovo;

  const ErroDoCard({super.key, required this.mensagem, this.aoTentarDeNovo});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Row(
      children: [
        Icon(PhosphorIconsLight.warningCircle, size: 22, color: cs.error),
        const SizedBox(width: 12),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                mensagem,
                style: ResumoTokens.rotulo(cs).copyWith(fontSize: 14),
              ),
              if (aoTentarDeNovo != null)
                TextButton(
                  onPressed: aoTentarDeNovo,
                  style: TextButton.styleFrom(foregroundColor: cs.primary),
                  child: const Text('Tentar de novo'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// O carregando de um card: a mesma silhueta das linhas que vão chegar, para
/// o card não mudar de altura quando os números aparecem.
class EsqueletoDoCard extends StatelessWidget {
  /// Quantas linhas desenhar.
  final int linhas;
  final double alturaDaLinha;

  /// Um bloco largo no topo, para o arco e a rosca.
  final double alturaDoBloco;

  /// Para as telas que são escuras nos dois temas.
  final bool escuro;

  const EsqueletoDoCard({
    super.key,
    this.linhas = 3,
    this.alturaDaLinha = 48,
    this.alturaDoBloco = 0,
    this.escuro = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final base = escuro ? AppColor.darkElevated : cs.surfaceContainerHigh;
    final brilho = escuro ? AppColor.darkBorder : cs.surfaceContainerHighest;

    Widget barra(double altura, double raio) => Container(
          height: altura,
          width: double.infinity,
          decoration: BoxDecoration(
            color: brilho,
            borderRadius: BorderRadius.circular(raio),
          ),
        );

    return Shimmer.fromColors(
      enabled: !MediaQuery.disableAnimationsOf(context),
      baseColor: base,
      highlightColor: brilho,
      period: const Duration(milliseconds: 1400),
      child: Column(
        children: [
          if (alturaDoBloco > 0) ...[
            barra(alturaDoBloco, ResumoTokens.raioInterno),
            const SizedBox(height: 12),
          ],
          for (var i = 0; i < linhas; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            barra(alturaDaLinha, 14),
          ],
        ],
      ),
    );
  }
}

/// Uma quantia que troca com um fade curto quando o mês muda, e conta até o
/// novo valor quando é o mesmo mês que mudou.
///
/// `geracao` sobe a cada mês que chega: sem ela, trocar de um mês para outro de
/// mesmo valor passaria sem animação nenhuma, e o cliente não veria que a tela
/// respondeu. `FittedBox` em vez de tamanho fixo porque "-R$ 128.499,20" cabe
/// no mesmo lugar que "R$ 0,00".
class QuantiaAnimada extends StatelessWidget {
  final String texto;
  final int geracao;
  final TextStyle estilo;
  final Alignment alinhamento;

  const QuantiaAnimada({
    super.key,
    required this.texto,
    required this.geracao,
    required this.estilo,
    this.alinhamento = Alignment.centerRight,
  });

  @override
  Widget build(BuildContext context) {
    final valor = quantiaDe(texto);
    Text escrito(String t) => Text(t, maxLines: 1, style: estilo);

    return AnimatedSwitcher(
      duration: ResumoTokens.troca,
      switchInCurve: ResumoTokens.easeTroca,
      switchOutCurve: ResumoTokens.easeTroca,
      layoutBuilder: (atual, anteriores) => Stack(
        alignment: alinhamento,
        children: [...anteriores, if (atual != null) atual],
      ),
      child: FittedBox(
        key: ValueKey(valor == null ? texto : geracao),
        fit: BoxFit.scaleDown,
        alignment: alinhamento,
        child: valor == null
            ? escrito(texto)
            : ValorContado(
                valor: valor,
                construir: (v) => escrito(v == valor ? texto : Fmt.money(v)),
              ),
      ),
    );
  }
}

/// Um disco com o ícone da categoria, na cor dela. O ícone recebe o contraste
/// calculado, não escolhido no olho: sobre amarelo ele fica escuro, sobre
/// violeta fica claro.
class DiscoDeCategoria extends StatelessWidget {
  final Color cor;
  final IconData icone;
  final double tamanho;

  const DiscoDeCategoria({
    super.key,
    required this.cor,
    required this.icone,
    this.tamanho = 40,
  });

  static Color sobre(Color cor) =>
      ThemeData.estimateBrightnessForColor(cor) == Brightness.dark
          ? Colors.white
          : const Color(0xFF1A1916);

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: tamanho,
      child: DecoratedBox(
        decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
        child: Icon(icone, size: tamanho * 0.44, color: sobre(cor)),
      ),
    );
  }
}

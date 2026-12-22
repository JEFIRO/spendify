// Tokens e peças compartilhadas do módulo "Contas".
//
// O mundo visual é o mesmo da tela inicial e do resumo mensal — fundo
// #0A0A0A, card #161616, rótulo #9AA0A6, coral #E57373, verde #81C995 — com
// um acento próprio: o azul #8AB4F8 que a "Visão geral" já usa no selo do card
// "Contas". Aqui ele vira a cor de ação do módulo (FAB, Salvar, switch ligado),
// e nada além disso.
//
// Nenhum widget deste módulo escreve hex nem medida solta: tudo sai daqui.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';

class ContasTokens {
  ContasTokens._();

  // ── Cor ──────────────────────────────────────────────────────────────────
  static const Color fundo = Color(0xFF0A0A0A);
  static const Color card = Color(0xFF161616);
  static const Color cardAlto = Color(0xFF1E1E1E);

  /// Fundo das folhas. Um degrau ABAIXO do card que elas carregam: com o
  /// mesmo tom dos dois, o card de #1E1E1E desaparecia dentro da folha.
  static const Color folha = Color(0xFF111111);

  static const Color popup = Color(0xFF20262B);
  static const Color divisor = Color(0xFF1F1F1F);
  static const Color linhaFina = Color(0x14FFFFFF);

  static const Color texto = Color(0xFFFFFFFF);
  static const Color rotulo = Color(0xFF9AA0A6);
  static const Color apagado = Color(0xFF6E6E6E);

  /// A cor de ação do módulo.
  static const Color azul = Color(0xFF8AB4F8);
  static const Color positivo = Color(0xFF81C995);
  static const Color negativo = Color(0xFFE57373);

  /// Fundo do selo de "conta padrão": verde escuro, para a estrela clara
  /// aparecer sem acender o card inteiro.
  static const Color seloPadrao = Color(0xFF1E3A2A);

  static Color get azulSuave => azul.withValues(alpha: 0.16);
  static Color get positivoSuave => positivo.withValues(alpha: 0.12);
  static Color get negativoSuave => negativo.withValues(alpha: 0.12);
  static Color get trilhoDesligado => const Color(0xFF3A3A3A);

  /// A cor de uma quantia: verde entra, coral sai, branco é zero. Zero em
  /// branco é de propósito — pintar zero de verde sugere um ganho que não
  /// houve.
  static Color corDoValor(double v) {
    if (v > 0) return positivo;
    if (v < 0) return negativo;
    return texto;
  }

  /// A cor de uma quantia que já vem em módulo, com o papel dito à parte:
  /// despesa de 169,00 é coral mesmo com o número positivo. Zero continua
  /// branco, pela mesma razão de sempre.
  static Color corDoPapel(double modulo, Color papel) =>
      modulo == 0 ? texto : papel;

  /// Faixa de destaque do saldo: avermelhada no negativo, esverdeada no
  /// positivo.
  static Color faixaDoSaldo(double v) =>
      v < 0 ? negativoSuave : positivoSuave;

  // ── Medida ───────────────────────────────────────────────────────────────
  static const double padTela = 12;
  static const double padCard = 16;
  static const double raioCard = 16;
  static const double raioCardAlto = 28;
  static const double raioPopup = 20;
  static const double avatarLista = 64;
  static const double avatarDetalhe = 96;
  static const double folgaDoFab = 96;

  // ── Movimento ────────────────────────────────────────────────────────────
  /// Uma duração só para a troca de mês: os números de todas as telas mudam
  /// juntos, não em três tempos diferentes.
  static const Duration troca = Duration(milliseconds: 220);
  static const Curve easeTroca = Curves.easeOutCubic;

  // ── Tipografia ───────────────────────────────────────────────────────────
  // Inter, a mesma família do resumo mensal. Toda quantia é tabular: sem isso
  // a coluna de saldos treme ao trocar de mês.

  static TextStyle tituloBarra(Color cor) => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w500,
        color: cor,
        letterSpacing: -0.2,
      );

  static TextStyle subtituloBarra(Color cor) => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: cor,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle mes(Color cor) => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: cor,
        letterSpacing: -0.1,
      );

  static TextStyle nomeDaConta(Color cor) => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        color: cor,
        letterSpacing: -0.2,
        height: 1.2,
      );

  static TextStyle nomeGrande(Color cor) => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        color: cor,
        letterSpacing: -0.5,
        height: 1.15,
      );

  static TextStyle rotuloTexto(Color cor) => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: cor,
        height: 1.35,
      );

  static TextStyle rotuloPequeno(Color cor) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: cor,
        height: 1.3,
      );

  static TextStyle secao(Color cor) => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: cor,
        letterSpacing: 1.1,
      );

  static TextStyle valor(Color cor) => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: cor,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle valorPequeno(Color cor) => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: cor,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle valorGrande(Color cor) => GoogleFonts.inter(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: cor,
        letterSpacing: -1,
        height: 1.1,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle campoGrande(Color cor) => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w400,
        color: cor,
        letterSpacing: -0.2,
      );

  static TextStyle botao(Color cor) => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: cor,
        letterSpacing: -0.1,
      );

  static TextStyle iniciais(Color cor, double tamanho) => GoogleFonts.inter(
        fontSize: tamanho,
        fontWeight: FontWeight.w600,
        color: cor,
        letterSpacing: -0.5,
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Avatar da conta
// ─────────────────────────────────────────────────────────────────────────────

/// O retrato de uma instituição, sem depender do modelo novo de conta: o
/// logo escolhido no Seletor de Imagem, a imagem própria do usuário, ou —
/// sem nenhuma das duas — as iniciais sobre um disco colorido.
///
/// Mora aqui, e não dentro de [AvatarDaConta], porque a conta também aparece
/// na tela de lançamento e na lista antiga, que carregam `AccountModel`. Sem
/// esta versão avulsa, aqueles lugares ficariam nas iniciais para sempre.
class AvatarDaInstituicao extends StatelessWidget {
  final String nome;

  /// O id do banco no [BankCatalog]; null quando a conta não escolheu um, e
  /// aí o banco é reconhecido pelo [nome].
  final String? imagemId;

  /// Caminho de uma imagem do próprio usuário, quando ele escolheu uma.
  final String? imagemPath;

  /// A cor do disco das iniciais, quando não há logo nem imagem.
  final Color corDeFundo;

  final double tamanho;

  /// Quadrado arredondado em vez de círculo — a tela de detalhes usa assim.
  final bool quadrado;

  const AvatarDaInstituicao({
    super.key,
    required this.nome,
    this.imagemId,
    this.imagemPath,
    this.corDeFundo = ContasTokens.azul,
    this.tamanho = ContasTokens.avatarLista,
    this.quadrado = false,
  });

  @override
  Widget build(BuildContext context) {
    // A escolha da pessoa manda; sem ela, o nome da conta.
    final banco = BankCatalog.porId(imagemId) ?? BankCatalog.porNome(nome);
    final raio = quadrado
        ? BorderRadius.circular(tamanho * 0.26)
        : BorderRadius.circular(tamanho / 2);

    return ClipRRect(
      borderRadius: raio,
      // Quadrado imposto, não herdado: dentro de uma Row ou de um ListTile o
      // avatar perderia um dos lados e o círculo viraria elipse.
      child: SizedBox.square(
        dimension: tamanho,
        child: _conteudo(banco),
      ),
    );
  }

  Widget _conteudo(BankBrand? banco) {
    final caminho = imagemPath;
    if (caminho != null && caminho.isNotEmpty) {
      return Image(
        image: imagemDoArquivo(caminho),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _disco(banco),
      );
    }

    if (banco != null && banco.temLogo) {
      return LogoDaInstituicao(banco: banco, tamanho: tamanho);
    }

    return _disco(banco);
  }

  Widget _disco(BankBrand? banco) {
    final cor = banco?.cor ?? corDeFundo;
    final texto = banco?.iniciais ?? iniciaisDe(nome);
    // Texto escuro sobre disco claro, claro sobre escuro: o contraste é
    // calculado, não escolhido no olho.
    final sobre = ThemeData.estimateBrightnessForColor(cor) == Brightness.dark
        ? Colors.white
        : const Color(0xFF101010);

    return Container(
      color: cor,
      alignment: Alignment.center,
      child: nome.trim().isEmpty && banco == null
          ? Icon(PhosphorIconsLight.bank, size: tamanho * 0.42, color: sobre)
          : Text(
              texto,
              style: ContasTokens.iniciais(sobre, tamanho * 0.34),
            ),
    );
  }
}

/// O retrato da conta: o logo da instituição escolhida no Seletor de Imagem,
/// a imagem própria do usuário, ou — sem nenhuma das duas — as iniciais sobre
/// um disco da cor da categoria.
class AvatarDaConta extends StatelessWidget {
  final Account conta;
  final double tamanho;

  /// Quadrado arredondado em vez de círculo — a tela de detalhes usa assim.
  final bool quadrado;

  const AvatarDaConta({
    super.key,
    required this.conta,
    this.tamanho = ContasTokens.avatarLista,
    this.quadrado = false,
  });

  @override
  Widget build(BuildContext context) => AvatarDaInstituicao(
        nome: conta.nome,
        imagemId: conta.imagemId,
        imagemPath: conta.imagemPath,
        corDeFundo: conta.categoria.cor,
        tamanho: tamanho,
        quadrado: quadrado,
      );
}

/// O logo da instituição, na melhor versão que ela tiver:
///
/// 1. a marca com o fundo dela (o roxo do Nubank), preenchendo o avatar
///    inteiro, como o ícone do app do banco;
/// 2. a marca que só existe em branco, sobre um disco colorido que a faça
///    aparecer;
/// 3. o logo colorido sobre disco branco — sem o disco, metade das marcas
///    sumiria no #0A0A0A.
class LogoDaInstituicao extends StatelessWidget {
  final BankBrand banco;
  final double tamanho;

  const LogoDaInstituicao({
    super.key,
    required this.banco,
    required this.tamanho,
  });

  @override
  Widget build(BuildContext context) {
    final tile = banco.tileAssetPath;
    if (tile != null) {
      return SvgPicture.asset(
        tile,
        width: tamanho,
        height: tamanho,
        fit: BoxFit.cover,
      );
    }

    final branca = banco.whiteAssetPath;
    if (branca != null) {
      return Container(
        width: tamanho,
        height: tamanho,
        color: banco.fundoDoBranco,
        padding: EdgeInsets.all(tamanho * 0.18),
        child: SvgPicture.asset(branca, fit: BoxFit.contain),
      );
    }

    return Container(
      width: tamanho,
      height: tamanho,
      color: const Color(0xFFFFFFFF),
      // Margem curta de propósito: boa parte das marcas só existe na versão
      // deitada, com o nome escrito ao lado, e cada ponto de margem a mais
      // encolhe esse nome até ele virar um risco.
      padding: EdgeInsets.all(tamanho * 0.11),
      child: SvgPicture.asset(banco.assetPath!, fit: BoxFit.contain),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Seletor de mês
// ─────────────────────────────────────────────────────────────────────────────

/// "< Novembro >" com o nome sublinhado. O toque no nome abre o seletor de
/// mês/ano; as setas andam um mês. Escreve sempre no SelectedMonthController,
/// nunca num estado local — é o que mantém estas telas em sincronia com a
/// tela inicial.
class BarraDeMes extends StatelessWidget {
  final String nomeDoMes;
  final bool podeVoltar;
  final bool podeAvancar;
  final VoidCallback onVoltar;
  final VoidCallback onAvancar;
  final VoidCallback onAbrirSeletor;

  /// As cores do tema, para as telas claras. Sem ele, valem as do módulo
  /// Contas.
  final ColorScheme? esquema;

  const BarraDeMes({
    super.key,
    required this.nomeDoMes,
    required this.podeVoltar,
    required this.podeAvancar,
    required this.onVoltar,
    required this.onAvancar,
    required this.onAbrirSeletor,
    this.esquema,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _Seta(
            icone: Icons.chevron_left,
            ativa: podeVoltar,
            rotulo: 'Mês anterior',
            onTap: onVoltar,
            esquema: esquema,
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: 'Mês selecionado: $nomeDoMes. Tocar para escolher outro.',
              child: InkWell(
                onTap: onAbrirSeletor,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: ContasTokens.troca,
                      switchInCurve: ContasTokens.easeTroca,
                      child: Text(
                        nomeDoMes,
                        key: ValueKey(nomeDoMes),
                        style: ContasTokens.mes(
                                esquema?.onSurface ?? ContasTokens.texto)
                            .copyWith(
                          decoration: TextDecoration.underline,
                          decorationColor:
                              esquema?.onSurfaceVariant ?? ContasTokens.apagado,
                          decorationThickness: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _Seta(
            icone: Icons.chevron_right,
            ativa: podeAvancar,
            rotulo: 'Próximo mês',
            onTap: onAvancar,
            esquema: esquema,
          ),
        ],
      ),
    );
  }
}

class _Seta extends StatelessWidget {
  final IconData icone;
  final bool ativa;
  final String rotulo;
  final VoidCallback onTap;
  final ColorScheme? esquema;

  const _Seta({
    required this.icone,
    required this.ativa,
    required this.rotulo,
    required this.onTap,
    this.esquema,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: rotulo,
      onPressed: ativa ? onTap : null,
      iconSize: 26,
      // 48×48: o alvo mínimo de toque, mesmo com o ícone pequeno.
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: Icon(
        icone,
        color: ativa
            ? esquema?.onSurface ?? ContasTokens.texto
            : esquema?.outlineVariant ?? ContasTokens.apagado,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Peças de linha
// ─────────────────────────────────────────────────────────────────────────────

/// Linha "rótulo à esquerda, valor à direita" — a forma que se repete no card
/// de detalhes e nos dois cards do detalhamento.
class LinhaDeValor extends StatelessWidget {
  final String rotulo;
  final String valor;
  final Color? corDoValor;
  final bool forte;
  final EdgeInsets padding;

  /// As cores do tema, para as telas claras.
  final ColorScheme? esquema;

  const LinhaDeValor({
    super.key,
    required this.rotulo,
    required this.valor,
    this.corDoValor,
    this.forte = false,
    this.padding = const EdgeInsets.symmetric(vertical: 9),
    this.esquema,
  });

  @override
  Widget build(BuildContext context) {
    final corDoTexto = esquema?.onSurface ?? ContasTokens.texto;
    return Container(
      width: double.infinity,
      padding: padding,
      // Em fonte grande os dois não cabem lado a lado: o valor desce inteiro
      // para a linha de baixo em vez de estourar ou espremer o rótulo.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(
            rotulo,
            style: ContasTokens.rotuloTexto(
              forte
                  ? corDoTexto
                  : esquema?.onSurfaceVariant ?? ContasTokens.rotulo,
            ),
          ),
          Text(
            valor,
            style: forte
                ? ContasTokens.valor(corDoValor ?? corDoTexto)
                : ContasTokens.valorPequeno(corDoValor ?? corDoTexto),
          ),
        ],
      ),
    );
  }
}

/// O título de seção em caixa alta ("MOVIMENTAÇÃO"), com chevron opcional.
class TituloDeSecao extends StatelessWidget {
  final String texto;
  final bool? aberta;
  final VoidCallback? onAlternar;

  const TituloDeSecao({
    super.key,
    required this.texto,
    this.aberta,
    this.onAlternar,
  });

  @override
  Widget build(BuildContext context) {
    final conteudo = Row(
      children: [
        Text(texto, style: ContasTokens.secao(ContasTokens.rotulo)),
        const Spacer(),
        if (aberta != null)
          AnimatedRotation(
            turns: aberta! ? 0.5 : 0,
            duration: ContasTokens.troca,
            curve: ContasTokens.easeTroca,
            child: const Icon(
              Icons.keyboard_arrow_down,
              color: ContasTokens.rotulo,
              size: 22,
            ),
          ),
      ],
    );

    if (onAlternar == null) return conteudo;
    return Semantics(
      button: true,
      expanded: aberta,
      child: InkWell(
        onTap: onAlternar,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: conteudo,
        ),
      ),
    );
  }
}

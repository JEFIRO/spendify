// Constantes visuais do cabeçalho mensal.
//
// Os valores vêm do briefing da tela e ficam todos aqui, num lugar só, para
// nenhum widget inventar um hex ou uma medida solta no meio do build.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class MonthlyTokens {
  MonthlyTokens._();

  // ── Cor ──────────────────────────────────────────────────────────────────
  static const Color fundo = Color(0xFF0A0A0A);
  static const Color coral = Color(0xFFE57373);
  static const Color textoSecundario = Color(0xFFB0B0B0);
  static const Color textoPrimario = Color(0xFFFFFFFF);
  static const Color negativo = Color(0xFFFF5A5F);
  static const Color pilula = Color(0xFF1E2328);

  /// Separador e linha de base: claro o bastante para existir, apagado o
  /// bastante para não competir com a linha de saldo.
  static const Color divisor = Color(0xFF1C1C1C);
  static const Color iconeApagado = Color(0xFF6E6E6E);

  static Color get areaSobLinha => coral.withValues(alpha: 0.08);
  static Color get linha => coral.withValues(alpha: 0.5);
  static Color get destaque => coral.withValues(alpha: 0.14);

  // ── Medida ───────────────────────────────────────────────────────────────
  static const double alturaBarra = 56.0;
  static const double alturaGrafico = 140.0;
  static const double padHorizontal = 24.0;
  static const double raioPilula = 14.0;
  static const double raioPonto = 5.0;
  static const double espessuraLinha = 1.5;

  // ── Movimento ────────────────────────────────────────────────────────────
  /// Uma única duração para a troca de mês: gráfico, números e lista mudam
  /// juntos, e não em três tempos diferentes.
  static const Duration trocaDeMes = Duration(milliseconds: 250);
  static const Curve easeTroca = Curves.easeOutCubic;

  // ── Tipografia ───────────────────────────────────────────────────────────
  // Inter: a sem serifa pedida no briefing, servida pelo google_fonts que o
  // projeto já carrega.

  static TextStyle mes(Color cor) => GoogleFonts.inter(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: cor,
        letterSpacing: -0.2,
      );

  static TextStyle rotuloPequeno(Color cor) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: cor,
        height: 1.3,
      );

  /// Data embaixo do gráfico. Tabular: as datas têm larguras iguais, então a
  /// régua fica regular mesmo com 01/12 ao lado de 29/12.
  static TextStyle rotuloEixo(Color cor) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: cor,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle rotuloDestaque(Color cor) => GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: cor,
        height: 1.3,
      );

  /// Valor dentro da pílula. Tabular: a pílula não pode mudar de largura
  /// enquanto o número anima.
  static TextStyle valorPilula(Color cor) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: cor,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle valorGrande(Color cor) => GoogleFonts.inter(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: cor,
        letterSpacing: -1.0,
        height: 1.1,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle simboloMoeda(Color cor) => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: cor,
        height: 1.1,
      );

  static TextStyle eixo(Color cor) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: cor,
      );

  static TextStyle itemTitulo(Color cor) => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: cor,
        height: 1.3,
      );

  static TextStyle itemValor(Color cor) => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: cor,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle cabecalhoDeDia(Color cor) => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: cor,
        letterSpacing: 0.8,
      );
}

/// Paleta do resumo mensal nos dois temas.
///
/// O briefing da tela fixou os valores do escuro (#0A0A0A, coral #E57373,
/// cinza #B0B0B0). O claro e a traducao deles para papel: mesma hierarquia,
/// mesmos papeis semanticos, contraste equivalente. Sem isto o cabecalho
/// sumiria quando o usuario troca o tema do app.
class MonthlyPalette {
  final Color fundo;
  final Color coral;
  final Color textoPrimario;
  final Color textoSecundario;
  final Color textoTerciario;
  final Color negativo;
  final Color positivo;
  final Color pilula;
  final Color divisor;
  final Color iconeApagado;
  final Color sublinhado;
  final Color linhaBase;
  final Color seloFundo;
  final Color seloBorda;
  final Color esqueleto;

  const MonthlyPalette({
    required this.fundo,
    required this.coral,
    required this.textoPrimario,
    required this.textoSecundario,
    required this.textoTerciario,
    required this.negativo,
    required this.positivo,
    required this.pilula,
    required this.divisor,
    required this.iconeApagado,
    required this.sublinhado,
    required this.linhaBase,
    required this.seloFundo,
    required this.seloBorda,
    required this.esqueleto,
  });

  Color get areaSobLinha => coral.withValues(alpha: 0.08);
  Color get linha => coral.withValues(alpha: 0.5);
  Color get destaque => coral.withValues(alpha: 0.14);

  static const escura = MonthlyPalette(
    fundo: Color(0xFF0A0A0A),
    coral: Color(0xFFE57373),
    textoPrimario: Color(0xFFFFFFFF),
    textoSecundario: Color(0xFFB0B0B0),
    textoTerciario: Color(0xFF6E6E6E),
    negativo: Color(0xFFFF5A5F),
    positivo: Color(0xFF8BE0B0),
    pilula: Color(0xFF1E2328),
    divisor: Color(0xFF1C1C1C),
    iconeApagado: Color(0xFF6E6E6E),
    sublinhado: Color(0xFF7A7A7A),
    linhaBase: Color(0xFF2A2A2A),
    seloFundo: Color(0xFF161616),
    seloBorda: Color(0xFF242424),
    esqueleto: Color(0xFF151515),
  );

  static const clara = MonthlyPalette(
    fundo: Color(0xFFF6F5F3),
    coral: Color(0xFFD9534F),
    textoPrimario: Color(0xFF1A1916),
    textoSecundario: Color(0xFF6B6960),
    textoTerciario: Color(0xFF9A9890),
    negativo: Color(0xFFC62828),
    positivo: Color(0xFF1E7D53),
    pilula: Color(0xFFEDEBE7),
    divisor: Color(0xFFE8E6E2),
    iconeApagado: Color(0xFF9A9890),
    sublinhado: Color(0xFFA8A69E),
    linhaBase: Color(0xFFD6D3CD),
    seloFundo: Color(0xFFFFFFFF),
    seloBorda: Color(0xFFE8E6E2),
    esqueleto: Color(0xFFEDEBE7),
  );

  static MonthlyPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? escura : clara;
}

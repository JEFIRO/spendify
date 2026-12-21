import 'package:intl/intl.dart';

/// Formatação única do app. Antes isso estava repetido em ~20 arquivos com
/// `NumberFormat('#,##0', 'en_IN')`; qualquer mudança de moeda ou separador
/// passa a acontecer só aqui.
class Fmt {
  Fmt._();

  static const String locale = 'pt_BR';
  static const String currencyCode = 'BRL';
  static const String symbol = r'R$';

  /// R$ 1.234,56
  static String money(num v) =>
      NumberFormat.currency(locale: locale, symbol: symbol, decimalDigits: 2)
          .format(v);

  /// R$ 1.235 — para cartões e totais onde o centavo polui.
  static String moneyShort(num v) =>
      NumberFormat.currency(locale: locale, symbol: symbol, decimalDigits: 0)
          .format(v);

  /// 1.234,56 (sem símbolo)
  static String number(num v, {int decimals = 2}) =>
      NumberFormat.decimalPatternDigits(
              locale: locale, decimalDigits: decimals)
          .format(v);

  /// 1.235 (sem símbolo, sem centavos)
  static String integer(num v) => number(v, decimals: 0);

  /// 1.234,5 — mostra o centavo só quando ele existe.
  static String flexible(num v) => NumberFormat('#,##0.##', locale).format(v);

  /// 12,5%
  static String percent(num fraction) =>
      NumberFormat.decimalPercentPattern(locale: locale, decimalDigits: 1)
          .format(fraction);

  static String date(DateTime d) => DateFormat('dd/MM/yyyy', locale).format(d);
  static String dayMonth(DateTime d) => DateFormat('dd/MM', locale).format(d);
  static String monthYear(DateTime d) => DateFormat('MMMM \'de\' yyyy', locale).format(d);
  static String monthShort(DateTime d) => DateFormat('MMM', locale).format(d);
  static String weekday(DateTime d) => DateFormat('EEEE', locale).format(d);

  /// Lê "1.234,56" ou "1234.56" digitado pelo usuário.
  static double? parse(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[^\d,\.\-]'), '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    return double.tryParse(cleaned);
  }

  // ── Datas ───────────────────────────────────────────────────────────────

  /// 19 de dezembro de 2026
  static String fullDate(DateTime d) =>
      DateFormat("d 'de' MMMM 'de' y", locale).format(d);

  /// 19 dez 2026
  static String dayMonthYear(DateTime d) => DateFormat('d MMM y', locale).format(d);

  /// seg, 19 dez · 19:00 — para reunião, onde a hora é o essencial e o dia
  /// da semana é como as pessoas de fato combinam.
  static String dayMonthHour(DateTime d) =>
      DateFormat("EEE, d MMM '·' HH:mm", locale).format(d);

  /// dezembro 2026 — dois tokens de propósito: `filterTransactionsByMonth`
  /// quebra essa string no espaço e lê o ano em `parts[1]`. Pôr "de" no meio
  /// quebraria o filtro de mês da home.
  static String fullMonthYear(DateTime d) => DateFormat('MMMM y', locale).format(d);

  /// dezembro
  static String monthName(DateTime d) => DateFormat('MMMM', locale).format(d);

  /// sex., 19 dez 2026
  static String weekdayDate(DateTime d) => DateFormat('EEE, d MMM y', locale).format(d);

  /// sex.
  static String weekdayShort(DateTime d) => DateFormat('E', locale).format(d);

  /// sexta-feira, 19 de dez
  static String weekdayLong(DateTime d) =>
      DateFormat("EEEE, d 'de' MMM", locale).format(d);

  /// Lê o mês a partir do nome, por extenso ou abreviado ("dezembro", "dez").
  /// Aceita as duas formas porque `fullMonthYear` escreve por extenso e há
  /// chaves antigas gravadas com abreviação.
  static int parseMonthAbbr(String raw) {
    final alvo = _semAcento(raw.toLowerCase().replaceAll('.', '').trim());
    for (var m = 1; m <= 12; m++) {
      final d = DateTime(2000, m);
      final porExtenso = _semAcento(DateFormat('MMMM', locale).format(d).toLowerCase());
      final abreviado =
          _semAcento(DateFormat('MMM', locale).format(d).toLowerCase().replaceAll('.', ''));
      if (alvo == porExtenso || alvo == abreviado) return m;
    }
    // Último recurso: inglês, para chaves gravadas antes da virada para pt-BR.
    const ingles = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    };
    final chave = alvo.length >= 3 ? alvo.substring(0, 3) : alvo;
    return ingles[chave] ?? DateTime.now().month;
  }

  static String _semAcento(String s) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
    const para = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
    final sb = StringBuffer();
    for (final ch in s.split('')) {
      final i = de.indexOf(ch);
      sb.write(i == -1 ? ch : para[i]);
    }
    return sb.toString();
  }
}

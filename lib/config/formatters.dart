import 'package:intl/intl.dart';

/// Formatação única do app. Antes isso estava repetido em ~20 arquivos com
/// `NumberFormat('#,##0', 'en_IN')`; qualquer mudança de moeda ou separador
/// passa a acontecer só aqui.
class Fmt {
  Fmt._();

  static const String locale = 'pt_BR';
  static const String currencyCode = 'BRL';
  static const String symbol = r'R$';

  // Montar um formatador custa mais que formatar, e a rolagem formata dezenas
  // de valores por quadro: cada um é montado uma vez.
  static final _dinheiro =
      NumberFormat.currency(locale: locale, symbol: symbol, decimalDigits: 2);
  static final _dinheiroSemCentavos =
      NumberFormat.currency(locale: locale, symbol: symbol, decimalDigits: 0);
  static final _flexivel = NumberFormat('#,##0.##', locale);
  static final _porcentagem =
      NumberFormat.decimalPercentPattern(locale: locale, decimalDigits: 1);
  static final _numeros = <int, NumberFormat>{};
  static final _datas = <String, DateFormat>{};

  /// O formatador de [forma], para quem tem um jeito só seu de escrever a data.
  static DateFormat data(String forma) =>
      _datas[forma] ??= DateFormat(forma, locale);

  /// R$ 1.234,56
  static String money(num v) => _dinheiro.format(v);

  /// R$ 1.235 — para cartões e totais onde o centavo polui.
  static String moneyShort(num v) => _dinheiroSemCentavos.format(v);

  /// 1.234,56 (sem símbolo)
  static String number(num v, {int decimals = 2}) =>
      (_numeros[decimals] ??= NumberFormat.decimalPatternDigits(
              locale: locale, decimalDigits: decimals))
          .format(v);

  /// 1.235 (sem símbolo, sem centavos)
  static String integer(num v) => number(v, decimals: 0);

  /// 1.234,5 — mostra o centavo só quando ele existe.
  static String flexible(num v) => _flexivel.format(v);

  /// 12,5%
  static String percent(num fraction) => _porcentagem.format(fraction);

  static String date(DateTime d) => data('dd/MM/yyyy').format(d);
  static String dayMonth(DateTime d) => data('dd/MM').format(d);
  static String monthYear(DateTime d) => data('MMMM \'de\' yyyy').format(d);
  static String monthShort(DateTime d) => data('MMM').format(d);
  static String weekday(DateTime d) => data('EEEE').format(d);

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
      data("d 'de' MMMM 'de' y").format(d);

  /// 19 dez 2026
  static String dayMonthYear(DateTime d) => data('d MMM y').format(d);

  /// seg, 19 dez · 19:00 — para reunião, onde a hora é o essencial e o dia
  /// da semana é como as pessoas de fato combinam.
  static String dayMonthHour(DateTime d) =>
      data("EEE, d MMM '·' HH:mm").format(d);

  /// dezembro 2026 — dois tokens de propósito: `filterTransactionsByMonth`
  /// quebra essa string no espaço e lê o ano em `parts[1]`. Pôr "de" no meio
  /// quebraria o filtro de mês da home.
  static String fullMonthYear(DateTime d) => data('MMMM y').format(d);

  /// dezembro
  static String monthName(DateTime d) => data('MMMM').format(d);

  /// sex., 19 dez 2026
  static String weekdayDate(DateTime d) => data('EEE, d MMM y').format(d);

  /// sex.
  static String weekdayShort(DateTime d) => data('E').format(d);

  /// sexta-feira, 19 de dez
  static String weekdayLong(DateTime d) =>
      data("EEEE, d 'de' MMM").format(d);

  /// Lê o mês a partir do nome, por extenso ou abreviado ("dezembro", "dez").
  /// Aceita as duas formas porque `fullMonthYear` escreve por extenso e há
  /// chaves antigas gravadas com abreviação.
  static int parseMonthAbbr(String raw) {
    final alvo = _semAcento(raw.toLowerCase().replaceAll('.', '').trim());
    for (var m = 1; m <= 12; m++) {
      final d = DateTime(2000, m);
      final porExtenso = _semAcento(data('MMMM').format(d).toLowerCase());
      final abreviado =
          _semAcento(data('MMM').format(d).toLowerCase().replaceAll('.', ''));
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

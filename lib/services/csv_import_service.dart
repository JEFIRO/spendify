import 'package:spendify/model/csv/formato_csv.dart';

/// Leitura de uma célula de extrato: valor e data.
///
/// Tudo aqui é função pura. Banco brasileiro exporta de um jeito cada um, e
/// o que quebra não é a importação — é a interpretação: data virada,
/// vírgula lida como ponto, valor negativo entendido como receita. Separado
/// da tela e do banco, dá para testar cada formato antes de o cliente ver.
class CsvImportService {
  static final _enfeite = RegExp(r'[R$\s\u00a0]');
  static final _debitoOuCredito = RegExp(r'([DC])$', caseSensitive: false);
  static final _soNumero = RegExp(r'^\d[\d.,]*$');

  /// Valor no formato brasileiro, e também no americano.
  ///
  /// "1.234,56" e "1234.56" significam a mesma coisa; quem decide é a
  /// posição do último separador. Parênteses, sinal (antes ou depois) e o "D" do
  /// extrato viram valor negativo.
  ///
  /// [formato] só muda o caso ambíguo, o de três dígitos no fim.
  static double? parseValor(String bruto, [FormatoDeNumero? formato]) {
    var s = bruto.trim().replaceAll('\u2212', '-');
    if (s.isEmpty) return null;

    var negativo = false;
    if (s.startsWith('(') && s.endsWith(')')) {
      negativo = true;
      s = s.substring(1, s.length - 1);
    }
    s = s.replaceAll(_enfeite, '');
    final letra = _debitoOuCredito.firstMatch(s);
    if (letra != null) {
      negativo = letra[1]!.toUpperCase() == 'D';
      s = s.substring(0, s.length - 1);
    }
    if (s.endsWith('-')) {
      negativo = true;
      s = s.substring(0, s.length - 1);
    }
    if (s.startsWith('-')) {
      negativo = true;
      s = s.substring(1);
    } else if (s.startsWith('+')) {
      s = s.substring(1);
    }
    // "1e5" e "NaN" são números para o Dart, não para um extrato.
    if (!_soNumero.hasMatch(s)) return null;

    final ultimaVirgula = s.lastIndexOf(',');
    final ultimoPonto = s.lastIndexOf('.');
    final ultimo = ultimaVirgula > ultimoPonto ? ultimaVirgula : ultimoPonto;

    if (ultimo < 0) {
      // Nem ponto nem vírgula: inteiro.
    } else {
      // Quantos dígitos vêm depois do último separador decide o que ele é.
      //
      // "1.500" é ambíguo: mil e quinhentos no extrato brasileiro, um e meio
      // na notação americana. Três dígitos depois do separador são um grupo
      // de milhar — centavo tem dois. Ler "1.500" como 1,50 transformaria
      // mil e quinhentos reais em um e cinquenta, que é o tipo de erro que
      // só aparece quando o cliente confere o saldo.
      final depois = s.length - ultimo - 1;
      final decimalDoFormato = switch (formato) {
        FormatoDeNumero.brasileiro => ',',
        FormatoDeNumero.americano => '.',
        null => null,
      };
      final milhar = depois == 3 && s[ultimo] != decimalDoFormato;

      if (milhar) {
        s = s.replaceAll('.', '').replaceAll(',', '');
      } else if (ultimaVirgula > ultimoPonto) {
        // Vírgula é o decimal: 1.234,56
        s = s.replaceAll('.', '').replaceAll(',', '.');
      } else {
        // Ponto é o decimal: 1,234.56
        s = s.replaceAll(',', '');
      }
    }

    final v = double.tryParse(s);
    if (v == null) return null;
    return negativo ? -v : v;
  }

  static final _hora = RegExp(r'[T ]\d{1,2}:.*$');
  static final _divisor = RegExp(r'[/\-. ]+');
  static final _oitoDigitos = RegExp(r'^\d{8}$');
  static const _meses = [
    'jan', 'fev', 'mar', 'abr', 'mai', 'jun', //
    'jul', 'ago', 'set', 'out', 'nov', 'dez',
  ];

  /// As três partes de uma data, na ordem em que aparecem; [anoNaFrente] diz se a
  /// primeira é o ano.
  static ({int a, int b, int c, bool anoNaFrente})? partesDaData(String bruto) {
    var s = bruto.trim().replaceFirst(_hora, '');
    if (s.isEmpty) return null;
    if (_oitoDigitos.hasMatch(s)) {
      s = '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6)}';
    }
    final partes = s.split(_divisor);
    if (partes.length != 3) return null;

    int? numero(String p) {
      final n = int.tryParse(p);
      if (n != null) return n < 0 ? null : n;
      if (p.length < 3) return null;
      final mes = _meses.indexOf(p.substring(0, 3).toLowerCase());
      return mes < 0 ? null : mes + 1;
    }

    final a = numero(partes[0]), b = numero(partes[1]), c = numero(partes[2]);
    if (a == null || b == null || c == null) return null;
    return (a: a, b: b, c: c, anoNaFrente: partes[0].length == 4);
  }

  /// Data em dia/mês/ano, ano-mês-dia, com barra, traço ou ponto, e com o mês
  /// por extenso.
  ///
  /// Na dúvida entre dia e mês, **assume dia primeiro**: é o que o banco
  /// brasileiro exporta. Trocar isso silenciosamente jogaria a movimentação
  /// para outro mês, e o cliente só descobriria no fechamento.
  static DateTime? parseData(String bruto, [FormatoDeData? formato]) {
    final p = partesDaData(bruto);
    if (p == null) return null;

    final (int dia, int mes, int ano) = p.anoNaFrente
        ? (p.c, p.b, p.a)
        : switch (formato) {
            FormatoDeData.mesDiaAno => (p.b, p.a, p.c),
            FormatoDeData.anoMesDia => (p.c, p.b, p.a),
            _ => (p.a, p.b, p.c),
          };

    if (mes < 1 || mes > 12) return null;
    if (dia < 1 || dia > 31) return null;

    final d = DateTime(ano < 100 ? 2000 + ano : ano, mes, dia);
    // Rejeita 31 de fevereiro em vez de deixar virar 3 de março.
    if (d.day != dia || d.month != mes) return null;
    return d;
  }
}

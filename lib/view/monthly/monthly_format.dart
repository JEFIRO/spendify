// Formatação pt-BR num lugar só.

import 'package:intl/intl.dart';

class MonthlyFmt {
  MonthlyFmt._();

  static final NumberFormat _moeda =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);

  /// "R$ 1.234,56" — com o símbolo.
  static String moeda(double v) => _moeda.format(v);

  /// "1.234,56" — sem o símbolo, para quando o "R$" é desenhado à parte,
  /// num tamanho menor, como no bloco do saldo final.
  static String semSimbolo(double v) =>
      NumberFormat('#,##0.00', 'pt_BR').format(v);

  static String diaMes(DateTime d) => DateFormat('dd/MM', 'pt_BR').format(d);

  static String hora(DateTime d) => DateFormat('HH:mm', 'pt_BR').format(d);

  /// "Janeiro" — primeira letra maiúscula, como o briefing pede.
  static String nomeDoMes(DateTime m) {
    final nome = DateFormat.MMMM('pt_BR').format(m);
    return nome[0].toUpperCase() + nome.substring(1);
  }

  /// "QUINTA, 18 DE DEZEMBRO" — cabeçalho de grupo na lista.
  static String diaPorExtenso(DateTime d) {
    final texto = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(d);
    return texto.toUpperCase();
  }
}

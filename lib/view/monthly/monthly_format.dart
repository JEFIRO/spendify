// Formatação pt-BR num lugar só.

import 'package:intl/intl.dart';

class MonthlyFmt {
  MonthlyFmt._();

  static final NumberFormat _moeda =
      NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);

  static final _semSimbolo = NumberFormat('#,##0.00', 'pt_BR');
  static final _diaMes = DateFormat('dd/MM', 'pt_BR');
  static final _hora = DateFormat('HH:mm', 'pt_BR');
  static final _mes = DateFormat.MMMM('pt_BR');
  static final _porExtenso = DateFormat("EEEE, d 'de' MMMM", 'pt_BR');

  /// "R$ 1.234,56" — com o símbolo.
  static String moeda(double v) => _moeda.format(v);

  /// "1.234,56" — sem o símbolo, para quando o "R$" é desenhado à parte,
  /// num tamanho menor, como no bloco do saldo final.
  static String semSimbolo(double v) => _semSimbolo.format(v);

  static String diaMes(DateTime d) => _diaMes.format(d);

  static String hora(DateTime d) => _hora.format(d);

  /// "Janeiro" — primeira letra maiúscula, como o briefing pede.
  static String nomeDoMes(DateTime m) {
    final nome = _mes.format(m);
    return nome[0].toUpperCase() + nome.substring(1);
  }

  /// "QUINTA, 18 DE DEZEMBRO" — cabeçalho de grupo na lista.
  static String diaPorExtenso(DateTime d) {
    return _porExtenso.format(d).toUpperCase();
  }
}

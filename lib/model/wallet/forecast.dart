// A previsão das contas fixas que ainda não viraram linha no banco.
//
// O gerador só materializa o mês corrente, e só depois que o dia chega. Quem
// abre Janeiro em Dezembro, ou Dezembro no dia 21 com uma fixa do dia 28, não
// via nada — e concluía que a fixa tinha sumido. Aqui a lista completa o que
// falta, só para mostrar: nada disto existe no banco, nada disto é efetivável.

import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';

/// Uma ocorrência que ainda vai existir.
///
/// Carrega a recorrência inteira porque a previsão não é só um texto na
/// tela: quando o cliente age sobre ela, é dela que sai a linha de verdade.
class LancamentoPrevisto {
  final RecurrenceModel recorrencia;
  final DateTime data;

  const LancamentoPrevisto({required this.recorrencia, required this.data});

  String get recorrenciaId => recorrencia.id!;
  String get descricao => recorrencia.description;
  double get valor => recorrencia.amount;
  String get categoria => recorrencia.category;
}

/// O dia da recorrência dentro do mês, sem estourar o fim dele: dia 31 em
/// fevereiro cai no dia 28.
DateTime diaNoMes(DateTime mes, int dia) {
  final ultimo = DateTime(mes.year, mes.month + 1, 0).day;
  return DateTime(mes.year, mes.month, dia > ultimo ? ultimo : dia);
}

/// O que falta aparecer no mês escolhido.
///
/// Regras, todas aqui para poderem ser testadas sem banco:
/// - só recorrências ativas do tipo pedido;
/// - nada no passado: mês anterior ao corrente mostra só o que de fato houve,
///   senão a lista inventaria um salário que nunca foi pago;
/// - nada que já tenha ocorrência no mês (a comparação é pelo recurrence_id);
/// - respeita o começo e o fim da série;
/// - no mês corrente, só os dias que ainda não chegaram — o que já venceu e
///   não foi gerado é problema do gerador, não previsão.
List<LancamentoPrevisto> previstosDoMes({
  required List<RecurrenceModel> ativas,
  required List<TransactionModel> jaNoMes,
  required DateTime mes,
  required DateTime hoje,
  required String tipo,
}) {
  final primeiroDoMes = DateTime(mes.year, mes.month);
  final mesCorrente = DateTime(hoje.year, hoje.month);
  if (primeiroDoMes.isBefore(mesCorrente)) return const [];

  final jaTem = <String>{
    for (final t in jaNoMes)
      if (t.recurrenceId != null) t.recurrenceId!,
  };

  final saida = <LancamentoPrevisto>[];
  for (final r in ativas) {
    if (r.id == null || !r.active || r.type != tipo) continue;
    if (jaTem.contains(r.id)) continue;

    final quando = diaNoMes(primeiroDoMes, r.dayOfMonth);
    if (quando.isBefore(_soData(r.startDate))) continue;
    if (r.endDate != null && quando.isAfter(_soData(r.endDate!))) continue;
    // No mês corrente, o dia que já passou sem virar linha não é previsão.
    if (primeiroDoMes == mesCorrente && r.dayOfMonth <= hoje.day) continue;

    saida.add(LancamentoPrevisto(recorrencia: r, data: quando));
  }
  saida.sort((a, b) => b.data.compareTo(a.data));
  return saida;
}

DateTime _soData(DateTime d) => DateTime(d.year, d.month, d.day);

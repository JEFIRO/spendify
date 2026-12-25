// O extrato do mês: os lançamentos por dia e o saldo ao fim de cada um.
//
// Função pura, sem rede e sem relógio: por isso ela pode rodar em outra isolate
// e o teste afirma a regra sem subir tela (test/extrato_mensal_test.dart).
//
// O resumo do topo é o de `computeAccountMonth`, o mesmo de Contas. Aqui só se
// acumula, a partir do inicial dele, o que cada linha mexe em conta. Daí a regra
// que não pode quebrar: o saldo do último dia é o Previsto, e o de antes do
// primeiro é o Inicial.
//
// A soma corre em centavos inteiros: em ponto flutuante, mil lançamentos
// terminariam a um centavo do Previsto.

import 'package:flutter/foundation.dart' show setEquals;
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance/account_month.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/settlement.dart';

enum TipoDoExtrato { receita, despesa, transferencia }

/// Uma linha da lista: um lançamento, ou as duas pernas de uma transferência.
class LinhaDoExtrato {
  final TransactionModel t;

  /// A outra perna, quando as duas aparecem como uma linha só. [t] é a saída.
  final TransactionModel? entrada;
  final DateTime dia;
  final Situacao situacao;

  /// Quanto ela mexe no saldo das contas do extrato. Zero para a compra no
  /// cartão, para o que está sem conta e para a transferência entre duas delas.
  final int efeito;

  const LinhaDoExtrato({
    required this.t,
    required this.dia,
    required this.situacao,
    required this.efeito,
    this.entrada,
  });

  TipoDoExtrato get tipo => switch (t.type) {
        'income' => TipoDoExtrato.receita,
        'expense' => TipoDoExtrato.despesa,
        _ => TipoDoExtrato.transferencia,
      };

  bool get efetivada => situacao == Situacao.efetivada;

  /// Com sinal. A transferência entre duas contas próprias não tem: ela não
  /// entra nem sai.
  double get valor => entrada == null ? t.signedAmount : t.amount;

  bool get semSinal => entrada != null;

  /// "3/12" na parcela, "Fixa" no que se repete sem fim.
  String? get selo => t.installmentsTotal != null
      ? '${t.installmentNumber ?? 1}/${t.installmentsTotal}'
      : t.ehFixa
          ? 'Fixa'
          : null;
}

class DiaDoExtrato {
  final DateTime dia;
  final List<LinhaDoExtrato> linhas;

  /// Acumulado ao fim do dia, com os pendentes.
  final double saldo;

  /// Verdadeiro quando há pendente neste dia ou antes: o saldo é uma previsão.
  final bool comPendentes;

  const DiaDoExtrato({
    required this.dia,
    required this.linhas,
    required this.saldo,
    required this.comPendentes,
  });
}

/// O que o cliente pediu para ver. Vazio em cada campo é "tanto faz".
class FiltroDoExtrato {
  final String busca;
  final Set<TipoDoExtrato> tipos;

  /// Verdadeiro só efetivados, falso só pendentes.
  final bool? efetivados;
  final String? categoria;
  final String? subcategoria;
  final double? minimo;
  final double? maximo;

  const FiltroDoExtrato({
    this.busca = '',
    this.tipos = const {},
    this.efetivados,
    this.categoria,
    this.subcategoria,
    this.minimo,
    this.maximo,
  });

  static const nenhum = FiltroDoExtrato();

  bool get vazio => this == nenhum;

  /// O mesmo filtro com outra busca.
  FiltroDoExtrato buscando(String texto) =>
      com(busca: texto.trim().toLowerCase());

  /// O mesmo filtro com estes campos no lugar. Os que aceitam nulo vêm por
  /// função: é o que separa "tirar" de "não mexer".
  FiltroDoExtrato com({
    String? busca,
    Set<TipoDoExtrato>? tipos,
    bool? Function()? efetivados,
    String? Function()? categoria,
    String? Function()? subcategoria,
    double? Function()? minimo,
    double? Function()? maximo,
  }) =>
      FiltroDoExtrato(
        busca: busca ?? this.busca,
        tipos: tipos ?? this.tipos,
        efetivados: efetivados == null ? this.efetivados : efetivados(),
        categoria: categoria == null ? this.categoria : categoria(),
        subcategoria:
            subcategoria == null ? this.subcategoria : subcategoria(),
        minimo: minimo == null ? this.minimo : minimo(),
        maximo: maximo == null ? this.maximo : maximo(),
      );

  bool aceita(LinhaDoExtrato l) {
    final valor = l.t.amount;
    return (tipos.isEmpty || tipos.contains(l.tipo)) &&
        (efetivados == null || efetivados == l.efetivada) &&
        (categoria == null || categoria == l.t.category) &&
        (subcategoria == null || subcategoria == l.t.subcategory) &&
        (minimo == null || valor >= minimo!) &&
        (maximo == null || valor <= maximo!) &&
        (busca.isEmpty || l.t.description.toLowerCase().contains(busca));
  }

  @override
  bool operator ==(Object other) =>
      other is FiltroDoExtrato &&
      other.busca == busca &&
      setEquals(other.tipos, tipos) &&
      other.efetivados == efetivados &&
      other.categoria == categoria &&
      other.subcategoria == subcategoria &&
      other.minimo == minimo &&
      other.maximo == maximo;

  @override
  int get hashCode => Object.hash(busca, Object.hashAllUnordered(tipos),
      efetivados, categoria, subcategoria, minimo, maximo);
}

/// A soma do que passou pelo filtro. Nunca é saldo: fica ao lado dele.
class ResumoDoFiltro {
  final int quantos;
  final double receitas;
  final double despesas;
  final double transferencias;

  const ResumoDoFiltro({
    required this.quantos,
    required this.receitas,
    required this.despesas,
    required this.transferencias,
  });
}

/// Tudo de que a conta precisa. Uma classe só porque atravessa a isolate.
class EntradaDoExtrato {
  final DateTime mes;
  final DateTime hoje;
  final List<Account> contas;

  /// Nulo é "Todas as contas".
  final String? contaId;

  /// O que `computeAccountMonth` lê: a abertura de cada conta e o mês.
  final List<Transaction> historico;

  /// As linhas do mês inteiras, com as compras no cartão.
  final List<TransactionModel> lancamentos;
  final FiltroDoExtrato filtro;

  const EntradaDoExtrato({
    required this.mes,
    required this.hoje,
    required this.contas,
    required this.historico,
    required this.lancamentos,
    this.contaId,
    this.filtro = FiltroDoExtrato.nenhum,
  });
}

class ExtratoMensal {
  final double inicial;

  /// Só o efetivado.
  final double atual;
  final double previsto;

  /// Do dia mais recente para o mais antigo, só com o que passou pelo filtro. O
  /// saldo de cada dia é o real, filtrado ou não.
  final List<DiaDoExtrato> dias;

  /// Nulo sem filtro.
  final ResumoDoFiltro? filtrado;

  /// Quantas linhas o mês tem antes do filtro.
  final int total;

  const ExtratoMensal({
    required this.inicial,
    required this.atual,
    required this.previsto,
    required this.dias,
    required this.total,
    this.filtrado,
  });
}

int _centavos(double v) => (v * 100).round();

/// O dia em que a linha aparece: o da efetivação, ou o do vencimento enquanto
/// pendente. A compra no cartão fica no dia da compra.
///
/// Quem diz a que mês ela pertence é `date`, no app inteiro. Se a outra data cair
/// fora dele, vale `date`: senão a linha sumiria do mês que a soma.
DateTime diaDoLancamento(TransactionModel t) {
  final outra = t.cardId != null
      ? null
      : t.isPending
          ? t.dueDate
          : t.settledDate;
  final d = outra != null &&
          outra.year == t.date.year &&
          outra.month == t.date.month
      ? outra
      : t.date;
  return DateTime(d.year, d.month, d.day);
}

/// Pagamento recusado não é lançamento. O banco só aceita estes dois estados;
/// qualquer outro que um dia apareça fica fora da lista e da soma.
bool _vale(TransactionModel t) =>
    t.confirmationStatus == 'confirmed' || t.confirmationStatus == 'pending';

LinhaDoExtrato _linha(TransactionModel t, DateTime hoje, bool Function(String?) soma,
    [TransactionModel? entrada]) {
  int efeito(TransactionModel? x) =>
      x != null && soma(x.accountId) ? _centavos(x.signedAmount) : 0;
  return LinhaDoExtrato(
    t: t,
    entrada: entrada,
    dia: diaDoLancamento(t),
    situacao: situacaoDe(
      confirmada: !t.isPending,
      vencimento: t.dueDate ?? t.date,
      hoje: hoje,
    ),
    efeito: efeito(t) + efeito(entrada),
  );
}

/// As linhas da lista, com as duas pernas de cada transferência numa só. A que
/// tem uma perna aqui (fatura, meta, conta de fora) segue sozinha.
List<LinhaDoExtrato> _linhas(Iterable<TransactionModel> lancamentos,
    DateTime hoje, bool Function(String?) soma) {
  final pernas = <String, List<TransactionModel>>{};
  for (final t in lancamentos) {
    if (t.isTransfer && t.transferGroupId != null) {
      (pernas[t.transferGroupId!] ??= []).add(t);
    }
  }
  final linhas = <LinhaDoExtrato>[];
  for (final t in lancamentos) {
    final grupo = t.isTransfer ? pernas[t.transferGroupId] : null;
    if (grupo == null || grupo.length != 2) {
      linhas.add(_linha(t, hoje, soma));
    } else if (identical(t, grupo.first)) {
      final saida = grupo.firstWhere((p) => p.flow != 'in', orElse: () => t);
      final entrada = grupo.firstWhere((p) => !identical(p, saida));
      linhas.add(_linha(saida, hoje, soma, entrada));
    }
  }
  return linhas;
}

/// Efetivados primeiro, na ordem em que entraram; depois os pendentes, por
/// vencimento.
int _noDia(LinhaDoExtrato a, LinhaDoExtrato b) {
  if (a.efetivada != b.efetivada) return a.efetivada ? -1 : 1;
  DateTime quando(LinhaDoExtrato l) =>
      (l.efetivada ? l.t.settledDate : l.t.dueDate) ?? l.t.date;
  final porData = quando(a).compareTo(quando(b));
  if (porData != 0) return porData;
  final (ca, cb) = (a.t.createdAt, b.t.createdAt);
  final porCriacao = ca != null && cb != null ? ca.compareTo(cb) : 0;
  // O id desempata: sem ele, duas iguais trocariam de lugar entre leituras.
  return porCriacao != 0 ? porCriacao : (a.t.id ?? '').compareTo(b.t.id ?? '');
}

Map<DateTime, List<LinhaDoExtrato>> _porDia(List<LinhaDoExtrato> linhas) {
  final dias = <DateTime, List<LinhaDoExtrato>>{};
  for (final l in linhas) {
    (dias[l.dia] ??= []).add(l);
  }
  for (final l in dias.values) {
    l.sort(_noDia);
  }
  return dias;
}

ExtratoMensal montarExtrato(EntradaDoExtrato e) {
  // As mesmas contas no resumo e nas linhas: uma conta fora dos totais contaria
  // de um lado e não do outro.
  final contas = [
    for (final c in e.contas)
      if (e.contaId == null ? !c.ignorarNosTotais : c.id == e.contaId) c,
  ];
  final ids = {for (final c in contas) c.id};
  bool soma(String? conta) => conta != null && ids.contains(conta);

  final resumo = contas
      .map((c) => computeAccountMonth(c, e.historico, e.mes))
      .fold(AccountMonthSummary.vazio, (a, b) => a + b);

  final linhas = _linhas(
    e.lancamentos.where((t) =>
        _vale(t) &&
        (soma(t.accountId) || e.contaId == null && t.accountId == null)),
    e.hoje,
    soma,
  );
  final porDia = _porDia(linhas);
  final datas = porDia.keys.toList()..sort();

  var saldo = _centavos(resumo.saldoInicial);
  var comPendentes = false;
  final semFiltro = e.filtro.vazio;
  final dias = <DiaDoExtrato>[];
  for (final dia in datas) {
    final doDia = porDia[dia]!;
    for (final l in doDia) {
      saldo += l.efeito;
      comPendentes |= l.efeito != 0 && !l.efetivada;
    }
    final mostra =
        semFiltro ? doDia : doDia.where(e.filtro.aceita).toList();
    if (mostra.isEmpty) continue;
    dias.add(DiaDoExtrato(
      dia: dia,
      linhas: mostra,
      saldo: saldo / 100,
      comPendentes: comPendentes,
    ));
  }

  return ExtratoMensal(
    inicial: _centavos(resumo.saldoInicial) / 100,
    atual: _centavos(resumo.saldoFinal) / 100,
    previsto: _centavos(resumo.saldoPrevisto) / 100,
    dias: dias.reversed.toList(),
    total: linhas.length,
    filtrado: semFiltro ? null : somarLinhas(dias.expand((d) => d.linhas)),
  );
}

/// Quanto somam estas linhas, por tipo.
ResumoDoFiltro somarLinhas(Iterable<LinhaDoExtrato> linhas) {
  final soma = {for (final t in TipoDoExtrato.values) t: 0};
  var quantos = 0;
  for (final l in linhas) {
    quantos++;
    soma[l.tipo] = soma[l.tipo]! + _centavos(l.t.amount);
  }
  return ResumoDoFiltro(
    quantos: quantos,
    receitas: soma[TipoDoExtrato.receita]! / 100,
    despesas: soma[TipoDoExtrato.despesa]! / 100,
    transferencias: soma[TipoDoExtrato.transferencia]! / 100,
  );
}

/// As transferências do mês, da mais recente para a mais antiga, de qualquer
/// conta. Pagar fatura e guardar em meta são transferências também.
List<LinhaDoExtrato> transferenciasDoMes(
    Iterable<TransactionModel> lancamentos, DateTime hoje) {
  final porDia = _porDia(_linhas(
      lancamentos.where((t) => t.isTransfer && _vale(t)), hoje, (_) => true));
  final datas = porDia.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final d in datas) ...porDia[d]!];
}

/// O extrato pronto para virar arquivo. Só tem o que a tela mostra da conta
/// escolhida: nenhum nome nem saldo de outra.
class ExtratoParaExportar {
  final DateTime mes;
  final String conta;
  final ExtratoMensal extrato;

  /// O nome da conta, do cartão, ou das duas contas da transferência.
  final String Function(LinhaDoExtrato) contaDe;

  const ExtratoParaExportar({
    required this.mes,
    required this.conta,
    required this.extrato,
    required this.contaDe,
  });

  Iterable<LinhaDoExtrato> get linhas => extrato.dias.expand((d) => d.linhas);
  ResumoDoFiltro get totais => somarLinhas(linhas);

  /// O arquivo se lê de cima para baixo: do dia 1 ao último.
  Iterable<DiaDoExtrato> get dias => extrato.dias.reversed;
}

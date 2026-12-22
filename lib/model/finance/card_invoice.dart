// As regras da fatura do cartão, puras: sem Flutter, sem banco, sem relógio
// escondido. A lista, os detalhes, a tela inicial e o repositório chamam estas
// mesmas funções, e é isso que impede duas telas de discordarem do valor.
//
// O que o PRD define: conta e cartão são separados, a compra parcelada vira um
// compromisso por mês e pagar a fatura não pode duplicar despesa. O resto ele
// não diz, e foi decidido assim:
//
//  * A compra do dia do fechamento ENTRA na fatura que fecha nele
//    ([compraNoDiaDoFechamentoEntraNaFatura]).
//  * Vencimento em dia menor ou igual ao do fechamento cai no mês seguinte.
//  * O que sobrou de uma fatura parcial ou vencida é cobrado na próxima. Nada
//    disso é gravado: o saldo anterior é derivado dos lançamentos, e apagar um
//    pagamento desfaz a conta inteira sozinho.
//  * Sem juros nem multa calculados — o PRD não os prevê. Quem quiser
//    registrá-los lança a despesa numa categoria de juros ou multa, e ela
//    aparece separada no detalhamento.
//  * Lançamento a confirmar (SMS, planilha, conta fixa) não soma na fatura nem
//    no limite até o cliente confirmar.

import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/transaction_model.dart';

/// Compra feita no próprio dia do fechamento: entra na fatura que fecha (true)
/// ou já vai para a próxima (false). Alguns bancos fazem de um jeito, outros do
/// outro; a regra do app é uma só e mora aqui.
const bool compraNoDiaDoFechamentoEntraNaFatura = true;

/// Meio centavo: abaixo disso é sobra de conta em ponto flutuante, não dívida.
const double _tolerancia = 0.005;

// ───────────────────────────────────────────────────────────── datas

DateTime soODia(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _mesDe(DateTime d) => DateTime(d.year, d.month);

DateTime _mesSeguinte(DateTime d) => DateTime(d.year, d.month + 1);

bool _mesmoMes(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// Dia 29, 30 ou 31 em mês curto vira o último dia do mês.
DateTime diaNoMes(DateTime mes, int dia) {
  final ultimo = DateTime(mes.year, mes.month + 1, 0).day;
  return DateTime(mes.year, mes.month, dia > ultimo ? ultimo : dia);
}

/// Dias de calendário entre duas datas. Passa por UTC porque a diferença em
/// hora local come um dia na virada do horário de verão.
int diasEntre(DateTime de, DateTime ate) =>
    DateTime.utc(ate.year, ate.month, ate.day)
        .difference(DateTime.utc(de.year, de.month, de.day))
        .inDays;

// ───────────────────────────────────────────────────────────── ciclo

/// Um ciclo: de quando fecha a quando vence. A referência é o mês do
/// fechamento, a mesma chave da coluna `reference_month`.
class CicloDaFatura {
  final DateTime referencia;
  final DateTime fechamento;
  final DateTime vencimento;

  /// Preenchido quando o ciclo já tem linha em `card_invoices`.
  final String? faturaId;

  const CicloDaFatura({
    required this.referencia,
    required this.fechamento,
    required this.vencimento,
    this.faturaId,
  });

  factory CicloDaFatura.gravado(CardInvoiceModel f) => CicloDaFatura(
        referencia: _mesDe(f.referenceMonth),
        fechamento: soODia(f.closingDate),
        vencimento: soODia(f.dueDate),
        faturaId: f.id,
      );

  /// O primeiro dia que já cai na fatura seguinte: comprar nele é ganhar o
  /// maior prazo possível até pagar.
  DateTime get melhorDiaDeCompra => compraNoDiaDoFechamentoEntraNaFatura
      ? DateTime(fechamento.year, fechamento.month, fechamento.day + 1)
      : fechamento;
}

/// O ciclo que fecha no mês [referencia], pelos dias do cartão.
CicloDaFatura cicloDaReferencia(CardModel cartao, DateTime referencia) {
  final mes = _mesDe(referencia);
  final mesDoVencimento =
      cartao.dueDay > cartao.closingDay ? mes : _mesSeguinte(mes);
  return CicloDaFatura(
    referencia: mes,
    fechamento: diaNoMes(mes, cartao.closingDay),
    vencimento: diaNoMes(mesDoVencimento, cartao.dueDay),
  );
}

/// O ciclo cujo vencimento cai em [mes] — a "fatura do mês" das telas.
CicloDaFatura cicloQueVenceEm(CardModel cartao, DateTime mes) =>
    cicloDaReferencia(
      cartao,
      cartao.dueDay > cartao.closingDay
          ? _mesDe(mes)
          : DateTime(mes.year, mes.month - 1),
    );

bool _cabeNoFechamento(DateTime compra, DateTime fechamento, bool noDiaEntra) {
  final dia = soODia(compra);
  return noDiaEntra ? !dia.isAfter(fechamento) : dia.isBefore(fechamento);
}

/// A fatura de uma compra, só pela regra do cartão.
///
/// Compara dia com dia: a hora da compra não pode empurrar para a próxima
/// fatura o que foi comprado no dia do fechamento.
CicloDaFatura invoiceFor(
  CardModel cartao,
  DateTime compra, {
  bool noDiaEntra = compraNoDiaDoFechamentoEntraNaFatura,
}) {
  final doMes = cicloDaReferencia(cartao, compra);
  return _cabeNoFechamento(compra, doMes.fechamento, noDiaEntra)
      ? doMes
      : cicloDaReferencia(cartao, _mesSeguinte(compra));
}

/// A fatura de uma compra, respeitando as que já existem.
///
/// A regra sozinha basta enquanto os dias do cartão nunca mudam. Quando mudam,
/// as faturas já gravadas seguem com as datas delas, e daí saem duas proteções:
/// a compra não entra numa fatura que fechou antes dela, e o cartão não ganha
/// duas faturas vencendo no mesmo mês.
CicloDaFatura cicloDaCompra(
  CardModel cartao,
  DateTime compra, {
  List<CardInvoiceModel> faturas = const [],
}) {
  final gravados = _gravadosDe(cartao, faturas);
  var ciclo = invoiceFor(cartao, compra);
  for (var i = 0; i < 24; i++) {
    for (final g in gravados) {
      final alcanca = _mesmoMes(g.referencia, ciclo.referencia) ||
          !g.fechamento.isAfter(ciclo.fechamento);
      if (alcanca &&
          _cabeNoFechamento(compra, g.fechamento,
              compraNoDiaDoFechamentoEntraNaFatura)) {
        return g;
      }
    }
    if (!_ocupado(ciclo, gravados)) return ciclo;
    ciclo = cicloDaReferencia(cartao, _mesSeguinte(ciclo.referencia));
  }
  return ciclo;
}

/// Uma parcela por fatura, em faturas seguidas.
///
/// Atribuir cada parcela pela data dela falharia em mês curto: num cartão que
/// fecha dia 28, a parcela de 31/jan e a de 28/fev caem as duas na fatura de
/// fevereiro. Aqui só a primeira olha a data; as outras seguem em fila.
List<CicloDaFatura> ciclosDasParcelas(
  CardModel cartao,
  DateTime compra,
  int parcelas, {
  List<CardInvoiceModel> faturas = const [],
}) {
  final primeira = cicloDaCompra(cartao, compra, faturas: faturas);
  return _fila(cartao, primeira, parcelas, _gravadosDe(cartao, faturas));
}

List<CicloDaFatura> _fila(CardModel cartao, CicloDaFatura primeira,
    int quantas, List<CicloDaFatura> gravados) {
  final fila = [primeira];
  while (fila.length < quantas) {
    fila.add(_seguinte(cartao, fila.last, gravados));
  }
  return fila;
}

CicloDaFatura _seguinte(
    CardModel cartao, CicloDaFatura atual, List<CicloDaFatura> gravados) {
  var ref = _mesSeguinte(atual.referencia);
  for (var i = 0; i < 24; i++) {
    final gravado =
        gravados.where((g) => _mesmoMes(g.referencia, ref)).firstOrNull;
    if (gravado != null) return gravado;
    final ciclo = cicloDaReferencia(cartao, ref);
    if (!_mesmoMes(ciclo.vencimento, atual.vencimento) &&
        !_ocupado(ciclo, gravados)) {
      return ciclo;
    }
    ref = _mesSeguinte(ref);
  }
  return cicloDaReferencia(cartao, ref);
}

bool _ocupado(CicloDaFatura c, List<CicloDaFatura> gravados) =>
    gravados.any((g) =>
        _mesmoMes(g.referencia, c.referencia) ||
        _mesmoMes(g.vencimento, c.vencimento));

List<CicloDaFatura> _gravadosDe(
        CardModel cartao, List<CardInvoiceModel> faturas) =>
    [
      for (final f in faturas)
        if (f.cardId == cartao.id) CicloDaFatura.gravado(f),
    ]..sort((a, b) => a.fechamento.compareTo(b.fechamento));

// ───────────────────────────────────────────────────────────── fatura

enum StatusDaFatura { aberta, fechada, vencida, paga, parcial }

extension StatusDaFaturaX on StatusDaFatura {
  String get rotulo => switch (this) {
        StatusDaFatura.aberta => 'Aberta',
        StatusDaFatura.fechada => 'Fechada',
        StatusDaFatura.vencida => 'Vencida',
        StatusDaFatura.paga => 'Paga',
        StatusDaFatura.parcial => 'Parcial',
      };
}

/// Estorno no cartão: a loja devolveu, e o crédito abate a fatura.
bool ehEstornoNoCartao(TransactionModel t) => t.type == 'income';

/// Juros, multa e encargos lançados pelo cliente, pela categoria.
bool ehEncargo(TransactionModel t) {
  final c = t.category.toLowerCase();
  return t.type == 'expense' &&
      (c.contains('juros') || c.contains('multa') || c.contains('encargo'));
}

/// Uma fatura já calculada. Os cinco componentes somam no total, e é essa a
/// ordem em que o detalhamento os mostra.
class FaturaDoCartao {
  final CardModel cartao;
  final CicloDaFatura ciclo;

  /// O que veio da fatura anterior. Negativo quando sobrou crédito.
  final double saldoAnterior;
  final double compras;
  final double parcelas;
  final double estornos;
  final double encargos;
  final double pagamentos;

  /// Compras ainda por confirmar: aparecem na lista, não somam no total.
  final double aConfirmar;
  final double? minimo;

  /// Compras e estornos, do mais recente para o mais antigo.
  final List<TransactionModel> lancamentos;
  final List<TransactionModel> listaDePagamentos;

  final StatusDaFatura status;

  /// O que ainda dá para pagar NESTA fatura. Zero quando ela está paga ou
  /// quando o restante já é cobrado na seguinte.
  final double aPagar;

  /// O restante passou para a próxima fatura.
  final bool rolou;

  const FaturaDoCartao({
    required this.cartao,
    required this.ciclo,
    this.saldoAnterior = 0,
    this.compras = 0,
    this.parcelas = 0,
    this.estornos = 0,
    this.encargos = 0,
    this.pagamentos = 0,
    this.aConfirmar = 0,
    this.minimo,
    this.lancamentos = const [],
    this.listaDePagamentos = const [],
    this.status = StatusDaFatura.aberta,
    this.aPagar = 0,
    this.rolou = false,
  });

  double get total => saldoAnterior + compras + parcelas + encargos - estornos;
  double get restante => total - pagamentos;
  bool get podePagar => aPagar > _tolerancia;
}

/// Todas as faturas do cartão em ordem, da primeira com lançamento até a que
/// vence em [ate], ou além, se houver parcela mais à frente.
///
/// A conta é sempre da cadeia inteira porque o saldo anterior de uma fatura
/// depende de todas as que vieram antes.
List<FaturaDoCartao> faturasDoCartao(
  CardModel cartao,
  List<TransactionModel> txs, {
  List<CardInvoiceModel> faturas = const [],
  required DateTime ate,
  DateTime? hoje,
}) {
  final dia = soODia(hoje ?? DateTime.now());
  final minhas = {
    for (final f in faturas)
      if (f.cardId == cartao.id && f.id != null) f.id!: f,
  };

  // 1. Cada lançamento no seu ciclo: o que está gravado manda; sem fatura
  //    gravada, vale a regra.
  final ciclos = <DateTime, CicloDaFatura>{
    for (final f in minhas.values)
      _mesDe(f.referenceMonth): CicloDaFatura.gravado(f),
  };
  final porCiclo = <DateTime, List<TransactionModel>>{};
  for (final t in txs) {
    final gravada = minhas[t.cardInvoiceId];
    if (gravada == null && t.cardId != cartao.id) continue;
    final ciclo = gravada != null
        ? CicloDaFatura.gravado(gravada)
        : cicloDaCompra(cartao, t.date, faturas: faturas);
    ciclos.putIfAbsent(ciclo.referencia, () => ciclo);
    porCiclo.putIfAbsent(ciclo.referencia, () => []).add(t);
  }

  // 2. Os meses sem nada entre um ciclo e outro também existem: é por eles que
  //    o saldo anterior atravessa.
  for (final alvo in [cicloQueVenceEm(cartao, ate), invoiceFor(cartao, dia)]) {
    if (!_ocupado(alvo, ciclos.values.toList())) {
      ciclos[alvo.referencia] = alvo;
    }
  }
  final refs = ciclos.keys.toList()..sort();
  for (var r = refs.first; r.isBefore(refs.last); r = _mesSeguinte(r)) {
    final c = cicloDaReferencia(cartao, r);
    if (!_ocupado(c, ciclos.values.toList())) ciclos[c.referencia] = c;
  }
  final ordem = ciclos.values.toList()
    ..sort((a, b) => a.fechamento.compareTo(b.fechamento));

  // 3. De frente para trás no tempo: totais e o saldo que passa adiante.
  final rascunhos = <_Rascunho>[];
  var saldo = 0.0;
  for (final c in ordem) {
    final r = _Rascunho(c, porCiclo[c.referencia] ?? const [], saldo,
        minhas[c.faturaId]?.minimumPayment, dia);
    rascunhos.add(r);
    saldo = r.rola ? r.restante : 0;
  }

  // 4. De trás para a frente: o status e o que ainda se paga em cada uma
  //    dependem do que aconteceu com a seguinte.
  final prontas = <FaturaDoCartao>[];
  var seguinteQuitada = false;
  _Rascunho? seguinte;
  for (final r in rascunhos.reversed) {
    final cobradaAdiante = r.rola &&
        r.restante > _tolerancia &&
        seguinte != null &&
        (seguinte.fechou || seguinte.pagamentos > 0);
    final quitada =
        r.restante <= _tolerancia || (cobradaAdiante && seguinteQuitada);
    prontas.add(r.pronta(cartao, quitada: quitada, cobrada: cobradaAdiante));
    seguinte = r;
    seguinteQuitada = quitada;
  }
  return prontas.reversed.toList();
}

/// A fatura que vence em [mes]. Sempre devolve uma: sem lançamento nenhum, ela
/// vem zerada, com as datas do cartão.
FaturaDoCartao computeInvoice(
  CardModel cartao,
  List<TransactionModel> txs,
  DateTime mes, {
  List<CardInvoiceModel> faturas = const [],
  DateTime? hoje,
}) =>
    faturaQueVenceEm(
      cartao,
      faturasDoCartao(cartao, txs, faturas: faturas, ate: mes, hoje: hoje),
      mes,
    );

/// O mesmo que [computeInvoice], sobre a cadeia que já foi calculada.
FaturaDoCartao faturaQueVenceEm(
        CardModel cartao, List<FaturaDoCartao> cadeia, DateTime mes) =>
    cadeia.where((f) => _mesmoMes(f.ciclo.vencimento, mes)).firstOrNull ??
    FaturaDoCartao(cartao: cartao, ciclo: cicloQueVenceEm(cartao, mes));

/// As parcelas que caem nas faturas depois de [atual] — o "Previsto".
List<({CicloDaFatura ciclo, double valor})> parcelasSeguintes(
        List<FaturaDoCartao> cadeia, FaturaDoCartao atual) =>
    [
      for (final f in cadeia)
        if (f.ciclo.fechamento.isAfter(atual.ciclo.fechamento) &&
            f.parcelas > _tolerancia)
          (ciclo: f.ciclo, valor: f.parcelas),
    ];

class _Rascunho {
  final CicloDaFatura ciclo;
  final List<TransactionModel> txs;
  final double saldoAnterior;
  final double? minimo;
  final DateTime hoje;

  double compras = 0;
  double parcelas = 0;
  double estornos = 0;
  double encargos = 0;
  double pagamentos = 0;
  double aConfirmar = 0;
  final lancamentos = <TransactionModel>[];
  final listaDePagamentos = <TransactionModel>[];

  _Rascunho(this.ciclo, this.txs, this.saldoAnterior, this.minimo, this.hoje) {
    for (final t in txs) {
      if (t.isTransfer) {
        if (t.isPending || t.flow != 'out') continue;
        pagamentos += t.amount;
        listaDePagamentos.add(t);
        continue;
      }
      lancamentos.add(t);
      if (t.isPending) {
        if (!ehEstornoNoCartao(t)) aConfirmar += t.amount;
      } else if (ehEstornoNoCartao(t)) {
        estornos += t.amount;
      } else if (ehEncargo(t)) {
        encargos += t.amount;
      } else if (t.isInstallment) {
        parcelas += t.amount;
      } else {
        compras += t.amount;
      }
    }
    lancamentos.sort(_maisRecentePrimeiro);
    listaDePagamentos.sort(_maisRecentePrimeiro);
  }

  static int _maisRecentePrimeiro(TransactionModel a, TransactionModel b) {
    final porData = b.date.compareTo(a.date);
    if (porData != 0) return porData;
    final ca = a.createdAt, cb = b.createdAt;
    return ca == null || cb == null ? 0 : cb.compareTo(ca);
  }

  double get total => saldoAnterior + compras + parcelas + encargos - estornos;
  double get restante => total - pagamentos;
  bool get fechou => hoje.isAfter(ciclo.fechamento);
  bool get venceu => hoje.isAfter(ciclo.vencimento);

  /// Passa o restante adiante? Só depois de fechar. Dívida rola quando houve
  /// pagamento parcial ou quando venceu; crédito rola sempre. Uma fatura
  /// fechada e ainda no prazo não rola: ela vai ser paga nela mesma.
  bool get rola =>
      fechou &&
      (restante < -_tolerancia ||
          (restante > _tolerancia && (pagamentos > 0 || venceu)));

  FaturaDoCartao pronta(CardModel cartao,
      {required bool quitada, required bool cobrada}) {
    final StatusDaFatura status;
    if (quitada && (total > _tolerancia || (fechou && lancamentos.isNotEmpty))) {
      status = StatusDaFatura.paga;
    } else if (pagamentos > 0 && restante > _tolerancia) {
      status = StatusDaFatura.parcial;
    } else if (venceu && restante > _tolerancia) {
      status = StatusDaFatura.vencida;
    } else {
      status = fechou ? StatusDaFatura.fechada : StatusDaFatura.aberta;
    }
    return FaturaDoCartao(
      cartao: cartao,
      ciclo: ciclo,
      saldoAnterior: saldoAnterior,
      compras: compras,
      parcelas: parcelas,
      estornos: estornos,
      encargos: encargos,
      pagamentos: pagamentos,
      aConfirmar: aConfirmar,
      minimo: minimo,
      lancamentos: lancamentos,
      listaDePagamentos: listaDePagamentos,
      status: status,
      aPagar: cobrada || restante <= _tolerancia ? 0 : restante,
      rolou: cobrada,
    );
  }
}

// ───────────────────────────────────────────────────────────── limite

class LimiteDoCartao {
  /// Null quando o cliente não informou: sem limite não há barra a desenhar.
  final double? total;
  final double usado;

  const LimiteDoCartao({this.total, this.usado = 0});

  bool get informado => (total ?? 0) > 0;
  double get disponivel => informado ? total! - usado : 0;

  /// Pode passar de 1: é o cartão estourado, e a tela precisa saber.
  double get fracao => informado ? usado / total! : 0;
}

/// Quanto do limite está tomado: faturas abertas, fechadas por pagar e parcelas
/// futuras. As três são a mesma conta — tudo que foi comprado, menos o que foi
/// estornado e pago —, e fazê-la assim impede o saldo que rolou de uma fatura
/// para a outra de ser contado duas vezes.
LimiteDoCartao computeLimit(
  CardModel cartao,
  List<TransactionModel> txs, {
  List<CardInvoiceModel> faturas = const [],
}) {
  final minhas = {
    for (final f in faturas)
      if (f.cardId == cartao.id && f.id != null) f.id!,
  };
  var usado = 0.0;
  for (final t in txs) {
    if (t.isPending) continue;
    if (t.cardId != cartao.id && !minhas.contains(t.cardInvoiceId)) continue;
    if (t.type == 'expense') {
      usado += t.amount;
    } else if (ehEstornoNoCartao(t) || t.flow == 'out') {
      usado -= t.amount;
    }
  }
  return LimiteDoCartao(
    total: cartao.creditLimit,
    usado: usado > _tolerancia ? usado : 0,
  );
}

/// O card-resumo da lista e o da tela inicial.
class ResumoDosCartoes {
  final double faturas;
  final double limite;
  final double usado;

  const ResumoDosCartoes({this.faturas = 0, this.limite = 0, this.usado = 0});

  bool get temLimite => limite > 0;
  double get disponivel => limite - usado;
  double get fracao => temLimite ? usado / limite : 0;
}

/// Soma os cartões que contam: "Ignorar nos totais" e "Arquivado" ficam de
/// fora. Cartão sem limite informado soma na fatura e não na barra — senão o
/// uso dele comeria o limite dos outros.
ResumoDosCartoes resumirCartoes(
    Iterable<({FaturaDoCartao fatura, LimiteDoCartao limite})> itens) {
  var faturas = 0.0, limite = 0.0, usado = 0.0;
  for (final i in itens) {
    final c = i.fatura.cartao;
    if (c.ignoreInTotals || c.archived) continue;
    faturas += i.fatura.total;
    if (!i.limite.informado) continue;
    limite += i.limite.total!;
    usado += i.limite.usado;
  }
  return ResumoDosCartoes(faturas: faturas, limite: limite, usado: usado);
}

// ───────────────────────────────────────────────── mudança de fechamento

/// Para onde vão os lançamentos das faturas ainda abertas quando o cliente
/// corrige o dia de fechamento ou de vencimento.
typedef PlanoDeFatura = ({CicloDaFatura ciclo, List<String> lancamentos});

/// Refaz as faturas abertas com os dias novos.
///
/// Fatura fechada ou que já recebeu pagamento não muda: ela aconteceu com as
/// datas que tinha, e mexer nela criaria um atraso que nunca houve. Pelo mesmo
/// motivo, uma compra cujo ciclo novo já teria fechado vai para a fatura aberta
/// de hoje, e não para uma vencida.
List<PlanoDeFatura> replanejarFaturas(
  CardModel novo, {
  required List<CardInvoiceModel> faturas,
  required List<TransactionModel> txs,
  required DateTime hoje,
}) {
  final dia = soODia(hoje);
  final comPagamento = {
    for (final t in txs)
      if (t.isTransfer) t.cardInvoiceId,
  };
  final minhas = faturas.where((f) => f.cardId == novo.id && f.id != null);
  final abertas = {
    for (final f in minhas)
      if (!soODia(f.closingDate).isBefore(dia) && !comPagamento.contains(f.id))
        f.id!,
  };
  final fixas = minhas.where((f) => !abertas.contains(f.id)).toList();

  final mover = txs
      .where((t) =>
          t.id != null && !t.isTransfer && abertas.contains(t.cardInvoiceId))
      .toList()
    ..sort((a, b) => a.date.compareTo(b.date));

  CicloDaFatura cicloNovo(DateTime data) {
    final c = cicloDaCompra(novo, data, faturas: fixas);
    return c.fechamento.isBefore(dia)
        ? cicloDaCompra(novo, dia, faturas: fixas)
        : c;
  }

  final destino = <DateTime, PlanoDeFatura>{};
  void por(CicloDaFatura c, TransactionModel t) => destino
      .putIfAbsent(c.referencia, () => (ciclo: c, lancamentos: <String>[]))
      .lancamentos
      .add(t.id!);

  final series = <String, List<TransactionModel>>{};
  for (final t in mover) {
    if (t.installmentPurchaseId != null) {
      series.putIfAbsent(t.installmentPurchaseId!, () => []).add(t);
    } else {
      por(cicloNovo(t.date), t);
    }
  }
  // Parcelas em fila, uma por fatura, a partir da primeira ainda aberta.
  for (final s in series.values) {
    s.sort((a, b) =>
        (a.installmentNumber ?? 0).compareTo(b.installmentNumber ?? 0));
    final fila = _fila(
        novo, cicloNovo(s.first.date), s.length, _gravadosDe(novo, fixas));
    for (var i = 0; i < s.length; i++) {
      por(fila[i], s[i]);
    }
  }
  return destino.values.toList()
    ..sort((a, b) => a.ciclo.referencia.compareTo(b.ciclo.referencia));
}

// ──────────────────────────────────────────── reconhecer pelo final

/// Os quatro dígitos que o banco usa para dizer qual cartão foi: "final 1234",
/// "cartão 1234", "terminado em 1234", "**** 1234".
///
/// "valor final 1234,56" não passa: o que vem depois dos quatro dígitos não
/// pode continuar um número.
String? finalDoCartao(String texto) {
  final limpo = texto.toLowerCase();
  for (final padrao in _padroesDeFinal) {
    final m = padrao.firstMatch(limpo);
    if (m != null) return m.group(1);
  }
  return null;
}

final _padroesDeFinal = [
  RegExp(r'(?:final|terminad[oa] em|term\.?)\s*(?:n[ºo°.]?\s*)?[*x•\s:-]*'
      r'(\d{4})(?!\d|[.,]\d)'),
  RegExp(r'cart[aã]o\s*(?:de cr[eé]dito\s*)?[*x•\s:-]*(\d{4})(?!\d|[.,]\d)'),
  RegExp(r'(?:\*{2,}|x{2,}|•{2,})[\s-]*(\d{4})(?!\d|[.,]\d)'),
];

/// O cartão do texto. Null quando nenhum bate ou quando dois têm o mesmo final:
/// na dúvida, quem escolhe é o cliente.
CardModel? cartaoPeloFinal(String texto, Iterable<CardModel> cartoes) {
  final digitos = finalDoCartao(texto);
  if (digitos == null) return null;
  final achados = cartoes.where((c) => c.last4 == digitos).toList();
  return achados.length == 1 ? achados.single : null;
}

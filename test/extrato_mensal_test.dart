// O extrato do mês: a lista por dia e o saldo acumulado.
//
// O que se afirma aqui é a regra que a tela promete: o saldo do último dia é o
// Previsto, o de antes do primeiro é o Inicial, e nenhum dos dois discorda do
// que Contas mostra. Os dados são fictícios.

import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/extrato_mensal.dart';
import 'package:spendify/model/wallet/settlement.dart';

final _dezembro = DateTime(2026, 12);
final _hoje = DateTime(2026, 12, 20);

const _nubank = Account(id: 'c1', userId: 'u', nome: 'Conta A');
const _itau = Account(id: 'c2', userId: 'u', nome: 'Conta B');

var _n = 0;

TransactionModel _t(
  String descricao,
  int dia,
  double valor, {
  String tipo = 'expense',
  String? conta = 'c1',
  String? cartao,
  bool pendente = false,
  String? status,
  int? venceu,
  int? efetivou,
  String? grupo,
  String? flow,
  String categoria = 'Casa',
  int? parcela,
  int? de,
  String? fixa,
  int mes = 12,
}) =>
    TransactionModel(
      id: 't${_n++}',
      userId: 'u',
      amount: valor,
      description: descricao,
      type: tipo,
      category: categoria,
      date: DateTime(2026, mes, dia),
      accountId: cartao == null ? conta : null,
      cardId: cartao,
      dueDate: venceu == null ? null : DateTime(2026, mes, venceu),
      settledDate: efetivou == null ? null : DateTime(2026, mes, efetivou),
      transferGroupId: grupo,
      flow: flow,
      installmentNumber: parcela,
      installmentsTotal: de,
      recurrenceId: fixa,
      confirmationStatus: status ?? (pendente ? 'pending' : 'confirmed'),
    );

List<TransactionModel> _transferencia(String grupo, int dia, double valor,
        {bool pendente = false}) =>
    [
      for (final (conta, flow) in [('c1', 'out'), ('c2', 'in')])
        _t('Transferência', dia, valor,
            tipo: 'transfer',
            conta: conta,
            flow: flow,
            grupo: grupo,
            pendente: pendente),
    ];

/// O extrato como o app o monta: o histórico das contas sai das mesmas linhas,
/// pela função do repositório.
ExtratoMensal _extrato(
  List<TransactionModel> lancamentos, {
  List<Account> contas = const [_nubank, _itau],
  Map<String, double> inicial = const {},
  String? conta,
  FiltroDoExtrato filtro = FiltroDoExtrato.nenhum,
}) =>
    montarExtrato(EntradaDoExtrato(
      mes: _dezembro,
      hoje: _hoje,
      contas: contas,
      contaId: conta,
      filtro: filtro,
      lancamentos: lancamentos,
      historico: [
        for (final MapEntry(:key, :value) in inicial.entries)
          Transaction(
            id: 'abertura-$key',
            data: DateTime(2026, 11, 30),
            valor: value,
            descricao: 'Saldo anterior',
            categoria: 'Outros',
            contaId: key,
          ),
        for (final t in lancamentos)
          if (t.accountId != null)
            if (AccountsRepository.movimentacao(t.toLinha()) case final m?) m,
      ],
    ));

/// As duas pontas da regra do saldo.
void _confere(ExtratoMensal e) {
  if (e.dias.isEmpty) {
    expect(e.previsto, e.inicial);
    return;
  }
  expect(e.dias.first.saldo, e.previsto, reason: 'último dia = Previsto');
  final primeiro = e.dias.last;
  final doDia = primeiro.linhas.fold<int>(0, (s, l) => s + l.efeito);
  expect(((primeiro.saldo * 100).round() - doDia) / 100, e.inicial,
      reason: 'antes do primeiro dia = Inicial');
}

void main() {
  group('casos de referência', () {
    final lancamentos = [
      _t('Freela', 5, 775, tipo: 'income', pendente: true),
      _t('Farmácia', 15, 75, pendente: true),
      _t('Padaria', 15, 56, pendente: true),
      _t('Salário Q', 28, 800, tipo: 'income', pendente: true),
      _t('Spotify', 28, 13, pendente: true),
    ];

    test('-899,20 vira -255,20 no dia 15 e 531,80 no dia 28', () {
      final e = _extrato(lancamentos, inicial: {'c1': -899.20});
      expect(e.inicial, -899.20);
      expect(e.atual, -899.20, reason: 'nada efetivado');
      expect(e.dias.map((d) => d.dia.day), [28, 15, 5]);
      expect(e.dias.map((d) => d.saldo), [531.80, -255.20, -124.20]);
      expect(e.previsto, 531.80);
      _confere(e);
    });

    test('conta de teste: -899,20 no fim, -268,20 previsto, 800 no mês', () {
      final e = _extrato([
        _t('Salário', 1, 800, tipo: 'income'),
        _t('Salário 2', 28, 800, tipo: 'income', pendente: true),
        _t('Luz', 29, 169, pendente: true),
      ], inicial: {'c1': -1699.20});
      expect(e.atual, -899.20);
      expect(e.previsto, -268.20);
      expect(((e.atual - e.inicial) * 100).round() / 100, 800);
      _confere(e);
    });
  });

  test('efetivar muda o Saldo atual e mantém o Previsto', () {
    TransactionModel luz(bool pendente) => TransactionModel(
          id: 'luz',
          userId: 'u',
          amount: 169,
          description: 'Luz',
          type: 'expense',
          category: 'Casa',
          date: DateTime(2026, 12, 10),
          accountId: 'c1',
          confirmationStatus: pendente ? 'pending' : 'confirmed',
        );
    final antes = _extrato([luz(true)], inicial: {'c1': 500});
    final depois = _extrato([luz(false)], inicial: {'c1': 500});
    expect((antes.atual, antes.previsto), (500, 331));
    expect((depois.atual, depois.previsto), (331, 331));
    expect(antes.dias.single.comPendentes, isTrue);
    expect(depois.dias.single.comPendentes, isFalse);
  });

  group('transferência entre contas próprias', () {
    test('uma linha em "Todas", sem mexer no consolidado', () {
      final e = _extrato(_transferencia('g', 10, 300),
          inicial: {'c1': 1000, 'c2': 50});
      expect(e.dias.single.linhas, hasLength(1));
      expect(e.dias.single.linhas.single.entrada, isNotNull);
      expect((e.inicial, e.atual, e.previsto), (1050, 1050, 1050));
      _confere(e);
    });

    test('saída numa conta, entrada na outra', () {
      final linhas = _transferencia('g', 10, 300);
      final a = _extrato(linhas, inicial: {'c1': 1000}, conta: 'c1');
      final b = _extrato(linhas, inicial: {'c2': 50}, conta: 'c2');
      expect(a.dias.single.linhas.single.valor, -300);
      expect(b.dias.single.linhas.single.valor, 300);
      expect((a.previsto, b.previsto), (700, 350));
      _confere(a);
      _confere(b);
    });

    test('para uma conta fora dos totais, sai do consolidado', () {
      const fora =
          Account(id: 'c2', userId: 'u', nome: 'B', ignorarNosTotais: true);
      final e = _extrato(_transferencia('g', 10, 300),
          contas: const [_nubank, fora], inicial: {'c1': 1000, 'c2': 50});
      expect(e.dias.single.linhas.single.valor, -300);
      expect((e.inicial, e.previsto), (1000, 700));
      _confere(e);
    });
  });

  test('compra no cartão aparece no dia da compra e não mexe no saldo', () {
    final e = _extrato([
      _t('Mercado', 12, 90, cartao: 'k1', venceu: 28),
      _t('Fatura', 20, 90,
          tipo: 'transfer', flow: 'out', grupo: 'f', categoria: 'Cartão'),
    ], inicial: {'c1': 500});
    final compra = e.dias.last.linhas.single;
    expect(compra.dia.day, 12);
    expect(compra.efeito, 0);
    expect(e.dias.last.saldo, 500);
    final fatura = e.dias.first.linhas.single;
    expect(fatura.tipo, TipoDoExtrato.transferencia);
    expect(e.previsto, 410, reason: 'o dinheiro sai uma vez só');
    _confere(e);
  });

  test('com uma conta escolhida, a compra no cartão não aparece', () {
    final e = _extrato([_t('Mercado', 12, 90, cartao: 'k1')], conta: 'c1');
    expect(e.dias, isEmpty);
  });

  test('pagamento recusado não aparece nem conta', () {
    final e = _extrato([
      _t('Loja', 12, 90, status: 'refused'),
      _t('Padaria', 12, 10),
    ], inicial: {'c1': 100});
    expect(e.dias.single.linhas.single.t.description, 'Padaria');
    expect(e.previsto, 90);
    _confere(e);
  });

  test('o dia é o da efetivação ou o do vencimento, sem sair do mês', () {
    final novembro = DateTime(2026, 11, 28);
    final antiga = TransactionModel(
      id: 'x',
      userId: 'u',
      amount: 10,
      description: 'Dentista',
      type: 'expense',
      category: 'Saúde',
      date: DateTime(2026, 12, 3),
      dueDate: novembro,
      settledDate: novembro,
      accountId: 'c1',
    );
    expect(diaDoLancamento(antiga).day, 3);
    expect(diaDoLancamento(_t('a', 3, 1, efetivou: 7, venceu: 9)).day, 7);
    expect(
        diaDoLancamento(_t('a', 3, 1, pendente: true, venceu: 9)).day, 9);
    _confere(_extrato([antiga], inicial: {'c1': 5}));
  });

  test('no dia: efetivados primeiro, depois pendentes por vencimento', () {
    final e = _extrato([
      _t('pendente', 10, 1, pendente: true),
      _t('efetivado', 10, 1),
    ]);
    expect(e.dias.single.linhas.map((l) => l.t.description),
        ['efetivado', 'pendente']);
  });

  test('vencido, a vencer e efetivado', () {
    final e = _extrato([
      _t('venceu', 10, 1, pendente: true),
      _t('vence', 25, 1, pendente: true),
      _t('pago', 12, 1),
    ]);
    expect(
      {
        for (final d in e.dias)
          for (final l in d.linhas) l.t.description: l.situacao,
      },
      {
        'venceu': Situacao.atrasada,
        'vence': Situacao.pendente,
        'pago': Situacao.efetivada,
      },
    );
  });

  test('selo da parcela e da fixa', () {
    final e = _extrato([
      _t('tv', 1, 1, parcela: 3, de: 12),
      _t('luz', 2, 1, fixa: 'r'),
      _t('pão', 3, 1),
    ]);
    expect(e.dias.map((d) => d.linhas.single.selo), [null, 'Fixa', '3/12']);
  });

  test('mês vazio: os três números são o Inicial', () {
    final e = _extrato(const [], inicial: {'c1': 42});
    expect((e.inicial, e.atual, e.previsto), (42, 42, 42));
    _confere(e);
  });

  group('filtro', () {
    final linhas = [
      _t('Salário', 5, 800, tipo: 'income'),
      _t('Padaria', 10, 30, pendente: true),
      _t('Mercado', 12, 200),
    ];
    ExtratoMensal com(FiltroDoExtrato f) =>
        _extrato(linhas, inicial: {'c1': 100}, filtro: f);

    test('não muda o saldo real, e a soma dele vem à parte', () {
      final e = com(const FiltroDoExtrato(tipos: {TipoDoExtrato.despesa}));
      expect(e.previsto, 670);
      expect(e.dias.map((d) => d.saldo), [670, 870]);
      expect(e.filtrado!.quantos, 2);
      expect(e.filtrado!.despesas, 230);
      expect(e.filtrado!.receitas, 0);
    });

    test('busca, situação e faixa de valor', () {
      List<String> achados(FiltroDoExtrato f) => [
            for (final d in com(f).dias)
              for (final l in d.linhas) l.t.description,
          ];
      expect(achados(FiltroDoExtrato.nenhum.buscando(' PADA ')), ['Padaria']);
      expect(achados(const FiltroDoExtrato(efetivados: true)),
          ['Mercado', 'Salário']);
      expect(achados(const FiltroDoExtrato(minimo: 100, maximo: 500)),
          ['Mercado']);
    });

    test('sem resultado: lista vazia, saldo intacto', () {
      final e = com(FiltroDoExtrato.nenhum.buscando('nada disso'));
      expect(e.dias, isEmpty);
      expect(e.filtrado!.quantos, 0);
      expect(e.previsto, 670);
      expect(e.total, 3);
    });
  });

  test('transferências do mês: cada uma conta uma vez', () {
    final l = transferenciasDoMes([
      ..._transferencia('g', 10, 300),
      _t('Fatura', 20, 90, tipo: 'transfer', flow: 'out', grupo: 'f'),
      _t('Padaria', 5, 8),
    ], _hoje);
    expect(l.map((x) => x.t.amount), [90, 300]);
  });

  test('mil lançamentos com centavos quebrados fecham no centavo', () {
    final e = _extrato([
      for (var i = 0; i < 1000; i++)
        _t('x$i', i % 31 + 1, 0.1 + i % 7 * 0.33,
            tipo: i.isEven ? 'income' : 'expense', pendente: i % 3 == 0),
    ], inicial: {'c1': -0.07});
    expect(e.total, 1000);
    _confere(e);
  });
}

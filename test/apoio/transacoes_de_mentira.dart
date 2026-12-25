// O mês da referência do extrato, com dados inventados, e o banco que efetiva
// na hora. Serve aos testes de tela de Transações.

import 'package:spendify/data/repositories/settlement_repository.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/model/wallet/settlement.dart';

import 'banco_de_mentira.dart';
import 'supabase_de_mentira.dart';

final hoje = DateTime.now();
DateTime diaDoMes(int dia, [int mes = 0]) =>
    DateTime(hoje.year, hoje.month + mes, dia);

LinhaDoBanco conta(String id, String nome, num inicial) => {
      'id': id,
      'user_id': usuarioDeTeste,
      'name': nome,
      'type': 'checking',
      'initial_balance': inicial,
      'archived': false,
    };

LinhaDoBanco lancamento(
  String id,
  String descricao,
  num valor,
  DateTime dia, {
  bool receita = false,
  bool efetivado = false,
  String? conta = 'c1',
  String categoria = 'Casa',
  Map<String, dynamic> mais = const {},
}) =>
    {
      'id': id,
      'user_id': usuarioDeTeste,
      'type': receita ? 'income' : 'expense',
      'amount': valor,
      'category': categoria,
      'description': descricao,
      'date': diaNoBanco(dia),
      'due_date': diaNoBanco(dia),
      'settled_date': efetivado ? diaNoBanco(dia) : null,
      'account_id': conta,
      'confirmation_status': efetivado ? 'confirmed' : 'pending',
      'created_at': '2026-01-01T00:00:00Z',
      ...mais,
    };

/// As duas pernas de uma transferência.
List<LinhaDoBanco> transferencia(
        String id, num valor, DateTime dia, String de, String para,
        {bool efetivada = true}) =>
    [
      for (final (conta, flow) in [(de, 'out'), (para, 'in')])
        lancamento('$id-$flow', 'Transferência', valor, dia,
            conta: conta,
            efetivado: efetivada,
            categoria: 'Transferência',
            mais: {
              'type': 'transfer',
              'flow': flow,
              'transfer_group_id': id,
            }),
    ];

/// Inicial -899,20; dois gastos no dia 15; salário e assinatura no 28.
BancoDeMentira bancoDaReferencia() => BancoDeMentira()
  ..tabelas.addAll({
    'accounts': [conta('c1', 'Nubank', -899.20), conta('c2', 'Carteira', 0)],
    'transactions': [
      lancamento('a', 'Freela', 775, diaDoMes(5), receita: true),
      lancamento('b', 'Mercado', 75, diaDoMes(15)),
      lancamento('c', 'Farmácia', 56, diaDoMes(15)),
      lancamento('d', 'Salário Q', 800, diaDoMes(28), receita: true),
      lancamento('e', 'Spotify', 13, diaDoMes(28)),
    ],
  })
  ..comSaldos();

/// Efetiva na tabela do [banco], ou falha quando mandam.
class EfetivacaoDeMentira implements SettlementGateway {
  EfetivacaoDeMentira(this.banco);

  final BancoDeMentira banco;
  Object? falha;

  Future<TransactionModel> _gravar(String id, Map<String, dynamic> campos) async {
    if (falha case final f?) throw f;
    final l = banco.tabelas['transactions']!.firstWhere((l) => l['id'] == id)
      ..addAll(campos);
    return TransactionModel.fromJson({...l});
  }

  @override
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo) =>
      _gravar(id, {
        'confirmation_status': 'confirmed',
        'settled_date': diaNoBanco(hoje),
      });
  @override
  Future<TransactionModel> desfazer(String id) => _gravar(
      id, {'confirmation_status': 'pending', 'settled_date': null});
  @override
  Future<TransactionModel> refazer(String id, TransactionModel efetivada) =>
      _gravar(id, efetivada.toLinha());
  @override
  Future<TransactionModel?> efetivadaDe(String id) async => null;
  @override
  Future<TransactionModel?> pendente(String id) async => null;
}

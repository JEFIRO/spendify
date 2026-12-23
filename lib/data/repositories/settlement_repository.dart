// Efetivar e desfazer, do lado do app.
//
// Quem escreve é o Postgres (0022_settlement.sql): as duas funções fazem
// apagar-e-criar num commit só, coisa que o REST não consegue. Se o app
// fizesse isso em dois passos, um erro no meio deixaria o cliente sem a
// ocorrência e sem a nova linha — dinheiro sumido da tela.
//
// A interface existe para o teste poder imitar o banco sem subir nada.

import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart' show diaNoBanco;
import 'package:spendify/model/wallet/settlement.dart';

abstract class SettlementGateway {
  /// Efetiva e devolve a linha que ficou valendo. No modo `mover` ela é
  /// outra linha, com outro id: quem guardou o id antigo precisa reler.
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo);

  /// Volta ao estado anterior. Devolve a linha restaurada.
  Future<TransactionModel> desfazer(String id);

  /// Repõe em [id] a efetivação que acabou de ser desfeita, com as datas que
  /// ela tinha: a de hoje nem sempre é a mesma.
  Future<TransactionModel> refazer(String id, TransactionModel efetivada);

  /// A linha em que [id] foi efetivada, se a gravação chegou ao banco. A
  /// resposta de um pedido pode se perder depois de ele ter sido atendido, e
  /// repetir sem perguntar daria erro numa coisa que deu certo.
  Future<TransactionModel?> efetivadaDe(String id);

  /// A linha [id], se ela está pendente no banco.
  Future<TransactionModel?> pendente(String id);
}

class SettlementRepository implements SettlementGateway {
  /// O dia vai do aparelho, não do servidor: é o dia que o cliente vê na tela
  /// quando toca em "efetivar", e é por ele que o mês tem de bater.
  @override
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo) =>
      _efetivar(id, modo, DateTime.now());

  Future<TransactionModel> _efetivar(
      String id, ModoDeEfetivacao modo, DateTime dia) => audited('efetivar', () async {
    final row = await supabaseC.rpc('settle_transaction', params: {
      'p_id': id,
      'p_modo': modo.valorNoBanco,
      'p_hoje': diaNoBanco(dia),
    });
    return _naFaturaCerta(TransactionModel.fromJson(_umaLinha(row)));
  }, dados: {'entidade_id': id});

  @override
  Future<TransactionModel> desfazer(String id) => audited('voltar_a_pendente', () async {
    final row =
        await supabaseC.rpc('unsettle_transaction', params: {'p_id': id});
    return _naFaturaCerta(TransactionModel.fromJson(_umaLinha(row)));
  }, dados: {'entidade_id': id});

  @override
  Future<TransactionModel> refazer(
      String id, TransactionModel efetivada) => audited('efetivar', () async {
    // Nasceu de uma ocorrência apagada: só a função do banco apaga e cria no
    // mesmo passo.
    if (efetivada.settledFrom != null) {
      return _efetivar(id, ModoDeEfetivacao.mover, efetivada.date);
    }
    final como = efetivada.toLinha();
    final linha = await supabaseC
        .from('transactions')
        .update({
          for (final c in const [
            'confirmation_status',
            'date',
            'due_date',
            'settled_date',
            'card_invoice_id',
          ])
            c: como[c],
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .select()
        .single();
    return TransactionModel.fromJson(linha);
  }, dados: {'entidade_id': id});

  @override
  Future<TransactionModel?> efetivadaDe(String id) async {
    final achadas = await Future.wait([
      _buscar({'id': id}, 'confirmed'),
      _buscar({'settled_from->>id': id}, 'confirmed'),
    ]);
    return achadas[0] ?? achadas[1];
  }

  @override
  Future<TransactionModel?> pendente(String id) =>
      _buscar({'id': id}, 'pending');

  Future<TransactionModel?> _buscar(
      Map<String, Object> onde, String situacao) async {
    final linhas = await supabaseC
        .from('transactions')
        .select()
        .match(onde)
        .eq('confirmation_status', situacao)
        .limit(1);
    return linhas.isEmpty ? null : TransactionModel.fromJson(linhas.first);
  }

  /// Efetivar pode mudar a data, e a data é o que decide a fatura de uma compra
  /// no cartão.
  Future<TransactionModel> _naFaturaCerta(TransactionModel t) async =>
      t.cardId == null
          ? t
          : await TransactionRepository().acertarFatura(t.id!) ?? t;

  /// A função devolve um registro; o PostgREST ora entrega o objeto, ora uma
  /// lista de um. Aceitar os dois evita um erro de casting por versão.
  Map<String, dynamic> _umaLinha(dynamic row) {
    if (row is List) return Map<String, dynamic>.from(row.first as Map);
    return Map<String, dynamic>.from(row as Map);
  }
}

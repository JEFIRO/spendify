// Efetivar e desfazer, do lado do app.
//
// Quem escreve é o Postgres (0022_settlement.sql): as duas funções fazem
// apagar-e-criar num commit só, coisa que o REST não consegue. Se o app
// fizesse isso em dois passos, um erro no meio deixaria o cliente sem a
// ocorrência e sem a nova linha — dinheiro sumido da tela.
//
// A interface existe para o teste poder imitar o banco sem subir nada.

import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/settlement.dart';

abstract class SettlementGateway {
  /// Efetiva e devolve a linha que ficou valendo. No modo `mover` ela é
  /// outra linha, com outro id: quem guardou o id antigo precisa reler.
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo);

  /// Volta ao estado anterior. Devolve a linha restaurada.
  Future<TransactionModel> desfazer(String id);
}

class SettlementRepository implements SettlementGateway {
  @override
  Future<TransactionModel> efetivar(String id, ModoDeEfetivacao modo) async {
    final row = await supabaseC.rpc('settle_transaction', params: {
      'p_id': id,
      'p_modo': modo.valorNoBanco,
      'p_hoje': _hoje(),
    });
    return _naFaturaCerta(TransactionModel.fromJson(_umaLinha(row)));
  }

  @override
  Future<TransactionModel> desfazer(String id) async {
    final row =
        await supabaseC.rpc('unsettle_transaction', params: {'p_id': id});
    return _naFaturaCerta(TransactionModel.fromJson(_umaLinha(row)));
  }

  /// Efetivar pode mudar a data, e a data é o que decide a fatura de uma compra
  /// no cartão.
  Future<TransactionModel> _naFaturaCerta(TransactionModel t) async {
    if (t.cardId != null) await TransactionRepository().acertarFatura(t.id!);
    return t;
  }

  /// A função devolve um registro; o PostgREST ora entrega o objeto, ora uma
  /// lista de um. Aceitar os dois evita um erro de casting por versão.
  Map<String, dynamic> _umaLinha(dynamic row) {
    if (row is List) return Map<String, dynamic>.from(row.first as Map);
    return Map<String, dynamic>.from(row as Map);
  }

  /// O dia do aparelho, não o do servidor: é o dia que o cliente vê na tela
  /// quando toca em "efetivar", e é por ele que o mês tem de bater.
  String _hoje() {
    final h = DateTime.now();
    return '${h.year.toString().padLeft(4, '0')}-'
        '${h.month.toString().padLeft(2, '0')}-'
        '${h.day.toString().padLeft(2, '0')}';
  }
}

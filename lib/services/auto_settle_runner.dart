import 'package:flutter/foundation.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/settlement_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/settlement.dart';

/// Efetiva na abertura o que o cliente mandou efetivar sozinho.
///
/// Só mexe em linhas marcadas com `auto_settle` cujo vencimento já passou, e
/// sempre no modo `vencimento`: a data de efetivação é a do vencimento, então
/// a linha continua no mês em que sempre esteve. É o único caminho que pode
/// rodar sem ninguém olhando — mover dinheiro de mês sem perguntar seria
/// mudar o fechamento de um mês fechado.
class AutoSettleRunner {
  static final _repo = SettlementRepository();

  /// Quantas foram efetivadas agora.
  static Future<int> rodar({DateTime? hoje}) =>
      audited('efetivar_sozinho', () async {
    final uid = supabaseC.auth.currentUser?.id;
    if (uid == null) return 0;

    final agora = hoje ?? DateTime.now();
    try {
      final rows = await supabaseC
          .from('transactions')
          .select()
          .eq('user_id', uid)
          .eq('auto_settle', true)
          .eq('confirmation_status', 'pending')
          .limit(200);

      var feitas = 0;
      for (final linha in rows) {
        final t = TransactionModel.fromJson(linha);
        final venceu = situacaoDe(
              confirmada: false,
              vencimento: t.dueDate ?? t.date,
              hoje: agora,
            ) ==
            Situacao.atrasada;
        // Sem conta nem cartão ninguém efetiva por ela: fica pendente até o
        // cliente dizer de onde sai.
        if (!venceu || !t.temDestino) continue;
        await _repo.efetivar(t.id!, ModoDeEfetivacao.vencimento);
        feitas++;
      }
      return feitas;
    } catch (e) {
      AuditLogger.marcarFalha(e);
      // Falhar aqui não trava a abertura: o cliente ainda efetiva na mão.
      debugPrint('AutoSettleRunner: $e');
      return 0;
    }
  });
}

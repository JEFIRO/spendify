import 'package:flutter/foundation.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/transaction_repository.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance_models.dart';

/// Gera as ocorrências das contas fixas do mês corrente.
///
/// Roda na abertura do app. Não é `pg_cron`: com um cliente só, cobrar do
/// banco um agendador significa cuidar de fuso e de reentrância para resolver
/// um problema que ainda não existe. Quando houver muitos clientes, isto vira
/// uma função agendada no Supabase — a consulta de idempotência abaixo serve
/// aos dois casos sem mudar.
class RecurrenceRunner {
  static final _fin = FinanceRepository();
  static final _tx = TransactionRepository();

  /// Quantas ocorrências foram criadas agora.
  ///
  /// É idempotente: abrir o app três vezes no dia 1º cria uma ocorrência só.
  /// A trava não é uma flag de "já rodei este mês" — é a própria presença da
  /// linha no banco. Uma flag mente quando a geração falha no meio, quando o
  /// cliente troca de aparelho, ou quando ele apaga uma ocorrência de
  /// propósito e ela volta sozinha. Perguntar ao banco o que já existe
  /// acerta nos três casos.
  static Future<int> gerarDoMes() => audited('gerar_contas_fixas', () async {
    if (supabaseC.auth.currentUser == null) return 0;

    try {
      final agora = DateTime.now();
      final inicio = DateTime(agora.year, agora.month, 1);
      final fim = DateTime(agora.year, agora.month + 1, 0);

      final (ativas, existentes) = await (
        _fin.recurrences(onlyActive: true),
        // O que este mês já tem, de uma vez só.
        supabaseC
            .from('transactions')
            .select('recurrence_id')
            .not('recurrence_id', 'is', null)
            .gte('date', inicio.toIso8601String().split('T').first)
            .lte('date', fim.toIso8601String().split('T').first),
      ).wait;

      final jaFeitas = <String>{
        for (final linha in existentes)
          if (linha['recurrence_id'] != null)
            linha['recurrence_id'] as String,
      };

      final criadas = await Future.wait([
        for (final r in aGerar(ativas, jaFeitas, agora))
          _tx.materializeRecurrence(r, inicio),
      ]);
      return criadas.length;
    } catch (e) {
      AuditLogger.marcarFalha(e);
      // Falhar aqui não pode travar a abertura do app: a geração é uma
      // conveniência, e o cliente ainda tem "Lançar neste mês" na mão.
      debugPrint('RecurrenceRunner: $e');
      return 0;
    }
  });

  /// Quais recorrências ainda faltam gerar hoje.
  ///
  /// Pura de propósito: é a regra toda da geração, e é o que quebra em
  /// silêncio se estiver errada — uma duplicata aqui vira despesa dobrada no
  /// mês do cliente. Separada do banco, dá para testá-la.
  static List<RecurrenceModel> aGerar(
    List<RecurrenceModel> ativas,
    Set<String> jaFeitas,
    DateTime hoje,
  ) {
    return ativas.where((r) {
      if (r.id == null) return false;
      // Já existe linha desta recorrência neste mês: não repete.
      if (jaFeitas.contains(r.id)) return false;
      // Só depois que o dia chega. Antes disso a conta ainda não venceu, e
      // encher "A confirmar" com o mês inteiro no dia 1º faria o cliente
      // confirmar coisa que ainda não aconteceu.
      if (hoje.day < r.dayOfMonth) return false;
      // A que começa num mês à frente ainda não vale neste.
      if (DateTime(r.startDate.year, r.startDate.month)
          .isAfter(DateTime(hoje.year, hoje.month))) {
        return false;
      }
      return true;
    }).toList();
  }
}

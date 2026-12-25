// O mês como o banco o tem, lido de um jeito só.
//
// A tela inicial, Contas, Despesas, Receitas e os detalhes partem das mesmas
// linhas. Pedindo exatamente a mesma consulta, a resposta de uma serve a todas
// (services/cache_de_leitura.dart), e adiantar um mês adianta as cinco.

import 'package:spendify/main.dart';
import 'package:spendify/model/wallet/mudanca.dart';

abstract final class LivroDoMes {
  static String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  /// O que `TransactionModel.fromJson` lê.
  static const colunas = 'id, user_id, amount, description, type, category, '
      'date, source, created_at, account_id, card_id, card_invoice_id, '
      'installment_purchase_id, recurrence_id, debt_id, payment_method, '
      'confirmation_status, installment_number, installments_total, '
      'transfer_group_id, flow, subcategory, notes, tags, due_date, '
      'settled_date, is_refund, auto_settle, count_in_stats, count_in_total, '
      'count_in_budget, count_in_savings, settled_from, split_group';

  /// Tudo que tem data no mês, da mais nova para a mais antiga: receitas,
  /// despesas e transferências, previstas inclusive.
  static Future<List<Linha>> linhasDe(DateTime mes) =>
      paginado((de, ate) => supabaseC
          .from('transactions')
          .select(colunas)
          .eq('user_id', _uid)
          .gte('date', diaNoBanco(DateTime(mes.year, mes.month)))
          .lt('date', diaNoBanco(DateTime(mes.year, mes.month + 1)))
          .order('date', ascending: false)
          .order('created_at', ascending: false)
          // Sem desempate, duas da mesma hora poderiam repetir numa página e
          // faltar na outra.
          .order('id', ascending: true)
          .range(de, ate));

  /// O que mexeu em conta depois do mês. O saldo com que um mês abre é o de hoje
  /// menos tudo que veio do primeiro dia dele em diante.
  static Future<List<Linha>> depoisDe(DateTime mes) =>
      paginado((de, ate) => supabaseC
          .from('transactions')
          .select('id, date, account_id, type, amount, flow, '
              'confirmation_status')
          .eq('user_id', _uid)
          .gte('date', diaNoBanco(DateTime(mes.year, mes.month + 1)))
          .eq('confirmation_status', 'confirmed')
          .not('account_id', 'is', null)
          .order('date', ascending: true)
          .order('id', ascending: true)
          .range(de, ate));

  /// Do primeiro dia do mês em diante.
  static Future<List<Linha>> desde(DateTime mes) async {
    final (doMes, depois) = await (linhasDe(mes), depoisDe(mes)).wait;
    return [...doMes, ...depois];
  }
}

/// O PostgREST corta em 1000 linhas por resposta, sem avisar: sem as páginas, um
/// cliente antigo veria somas menores do que são.
Future<List<Linha>> paginado(
    Future<List<Linha>> Function(int de, int ate) pagina) async {
  const tamanho = 1000;
  final todas = <Linha>[];
  while (true) {
    final linhas = await pagina(todas.length, todas.length + tamanho - 1);
    todas.addAll(linhas);
    if (linhas.length < tamanho) return todas;
  }
}

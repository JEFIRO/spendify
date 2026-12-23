// Acesso às contas do módulo "Contas".
//
// Fica ao lado de FinanceRepository em vez de dentro dele porque este fala o
// modelo de domínio `Account` (com imagem, ordem, chaves e agrupamento) e
// porque carrega o histórico que `computeAccountMonth` precisa — duas coisas
// que o repositório financeiro geral não tem por que conhecer.

import 'package:flutter/foundation.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

class AccountsRepository {
  String get _uid {
    final id = supabaseC.auth.currentUser?.id;
    if (id == null) throw StateError('Sem sessão ativa');
    return id;
  }

  /// Contas na ordem do "Configurar ordem". `sort_order` empatado cai no nome,
  /// para a lista não trocar de ordem a cada carga.
  Future<List<Account>> contas({bool incluirArquivadas = false}) async {
    var q = supabaseC.from('accounts').select().eq('user_id', _uid);
    if (!incluirArquivadas) q = q.eq('archived', false);
    final linhas = await q.order('sort_order').order('name');
    return (linhas as List)
        .cast<Map<String, dynamic>>()
        .map(Account.fromJson)
        .toList();
  }

  Future<Account> criar(Account conta) =>
      audited('criar_conta_bancaria', () async {
    if (conta.padrao) await _desligarPadraoAtual();
    final linha = await supabaseC
        .from('accounts')
        .insert(conta.toRow())
        .select()
        .single();
    return Account.fromJson(linha);
  });

  Future<Account> atualizar(Account conta) =>
      audited('editar_conta_bancaria', () async {
    final id = conta.id;
    if (id == null) throw ArgumentError('Conta sem id não pode ser atualizada');
    if (conta.padrao) await _desligarPadraoAtual(exceto: id);
    final linha = await supabaseC
        .from('accounts')
        .update(conta.toRow())
        .eq('id', id)
        .select()
        .single();
    return Account.fromJson(linha);
  });

  Future<void> arquivar(String id) => audited('arquivar_conta', () => supabaseC
      .from('accounts')
      .update({'archived': true, 'is_default': false}).eq('id', id));

  Future<void> desarquivar(String id) =>
      audited('desarquivar_conta', () =>
          supabaseC.from('accounts').update({'archived': false}).eq('id', id));

  /// As movimentações da conta não são apagadas: o `on delete set null` da
  /// 0005 as deixa sem conta. Elas continuam no histórico e param de mexer em
  /// saldo de conta — é exatamente o que o diálogo de confirmação avisa.
  Future<void> excluir(String id) =>
      audited('excluir_conta_bancaria', () =>
          supabaseC.from('accounts').delete().eq('id', id));

  /// Grava a ordem arrastada. Uma chamada por conta, mas só das que mudaram.
  Future<void> reordenar(List<Account> naNovaOrdem) =>
      audited('reordenar_contas', () async {
    for (var i = 0; i < naNovaOrdem.length; i++) {
      final c = naNovaOrdem[i];
      if (c.id == null || c.ordem == i) continue;
      await supabaseC
          .from('accounts')
          .update({'sort_order': i}).eq('id', c.id!);
    }
  });

  /// Só uma conta pode ser padrão: desliga a anterior antes de ligar esta.
  Future<void> definirPadrao(String id) =>
      audited('definir_conta_padrao', () async {
    await _desligarPadraoAtual(exceto: id);
    await supabaseC.from('accounts').update({'is_default': true}).eq('id', id);
  });

  Future<void> _desligarPadraoAtual({String? exceto}) async {
    var q = supabaseC
        .from('accounts')
        .update({'is_default': false})
        .eq('user_id', _uid)
        .eq('is_default', true);
    if (exceto != null) q = q.neq('id', exceto);
    await q;
  }

  /// Ajuste de saldo: a diferença entre o saldo que o usuário diz ter e o que
  /// o app calculou vira saldo inicial. Mexer no inicial recalcula todos os
  /// meses de uma vez, que é o que a tela promete.
  Future<void> ajustarSaldoInicial(String id, double novoSaldoInicial) =>
      audited('ajustar_saldo', () => supabaseC
          .from('accounts')
          .update({'initial_balance': novoSaldoInicial}).eq('id', id));

  /// Todo o histórico de conta até o fim de `mes`, que é o recorte que
  /// `computeAccountMonth` espera: ele separa sozinho o que virou saldo de
  /// abertura do que aconteceu dentro do mês.
  ///
  /// Compra no cartão (sem `account_id`) nem é trazida: ela não mexe em saldo
  /// de conta nenhuma.
  Future<List<Transaction>> historicoAteOFimDe(DateTime mes) async {
    final inicioDoProximo = DateTime(mes.year, mes.month + 1);
    try {
      final linhas = await supabaseC
          .from('transactions')
          .select(
            'id, date, type, amount, description, category, '
            'account_id, confirmation_status, flow',
          )
          .eq('user_id', _uid)
          .not('account_id', 'is', null)
          .lt('date', inicioDoProximo.toIso8601String())
          .order('date');

      return (linhas as List)
          .cast<Map<String, dynamic>>()
          .map(movimentacao)
          .whereType<Transaction>()
          .toList();
    } catch (e) {
      debugPrint('AccountsRepository: falha ao carregar o histórico — $e');
      return const [];
    }
  }

  /// Mesmas regras de sinal da view `transaction_effects`, repetidas aqui pelo
  /// mesmo motivo que em MonthlyLedgerRepository: income soma, expense
  /// subtrai, transfer segue o `flow`.
  static Transaction? movimentacao(Map<String, dynamic> l) {
    final data = DateTime.tryParse('${l['date']}');
    if (data == null) return null;

    final bruto = ((l['amount'] as num?) ?? 0).toDouble().abs();
    final tipo = '${l['type']}';
    final valor = switch (tipo) {
      'income' => bruto,
      'expense' => -bruto,
      'transfer' => '${l['flow']}' == 'in' ? bruto : -bruto,
      _ => 0.0,
    };

    final descricao = '${l['description'] ?? ''}'.trim();

    return Transaction(
      id: '${l['id']}',
      data: data,
      valor: valor,
      descricao: descricao.isNotEmpty
          ? descricao
          : switch (tipo) {
              'income' => 'Receita',
              'transfer' => 'Transferência',
              _ => 'Despesa',
            },
      categoria: '${l['category'] ?? 'Outros'}',
      pendente: '${l['confirmation_status']}' == 'pending',
      afetaSaldoDeConta: true,
      ehTransferencia: tipo == 'transfer',
      contaId: l['account_id'] as String?,
    );
  }
}

// Acesso às contas do módulo "Contas".
//
// Fica ao lado de FinanceRepository em vez de dentro dele porque este fala o
// modelo de domínio `Account` (com imagem, ordem, chaves e agrupamento) e
// porque carrega o histórico que `computeAccountMonth` precisa — duas coisas
// que o repositório financeiro geral não tem por que conhecer.

import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/data/repositories/finance_repository.dart';
import 'package:spendify/data/repositories/livro_do_mes.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/transaction_model.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';

/// O que o banco respondeu para um mês, para quem, e de quando é cada resposta.
typedef _Leitura = ({
  String usuario,
  DateTime mes,
  List<Linha> linhas,
  int linhasEm,
  List<AccountModel> saldos,
  int saldosEm,
});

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
    // `ascending` explícito: o padrão do cliente é decrescente, e a ordem que o
    // cliente arrastou voltaria de trás para a frente.
    final linhas = await q
        .order('sort_order', ascending: true)
        .order('name', ascending: true);
    return (linhas as List)
        .cast<Map<String, dynamic>>()
        .map(Account.fromJson)
        .toList();
  }

  Future<Account> criar(Account conta) => audited('criar_conta_bancaria', () async {
    if (conta.padrao) await _desligarPadraoAtual();
    final linha = await supabaseC
        .from('accounts')
        .insert(conta.toRow())
        .select()
        .single();
    return Account.fromJson(linha);
  });

  Future<Account> atualizar(Account conta) => audited('editar_conta_bancaria', () async {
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

  Future<void> arquivar(String id) =>
      audited('arquivar_conta', () => supabaseC
      .from('accounts')
      .update({'archived': true, 'is_default': false}).eq('id', id));

  Future<void> desarquivar(String id) =>
      audited('desarquivar_conta', () => supabaseC.from('accounts').update({'archived': false}).eq('id', id));

  /// As movimentações da conta não são apagadas: o `on delete set null` da
  /// 0005 as deixa sem conta. Elas continuam no histórico e param de mexer em
  /// saldo de conta — é exatamente o que o diálogo de confirmação avisa.
  Future<void> excluir(String id) =>
      audited('excluir_conta_bancaria', () => supabaseC.from('accounts').delete().eq('id', id));

  /// Grava a ordem arrastada. Uma chamada por conta, mas só das que mudaram, e
  /// todas ao mesmo tempo.
  Future<void> reordenar(List<Account> naNovaOrdem) =>
      audited('reordenar_contas', () => Future.wait([
        for (var i = 0; i < naNovaOrdem.length; i++)
          if (naNovaOrdem[i] case final c when c.id != null && c.ordem != i)
            supabaseC
                .from('accounts')
                .update({'sort_order': i}).eq('id', c.id!),
      ]));

  /// Só uma conta pode ser padrão: desliga a anterior antes de ligar esta.
  Future<void> definirPadrao(String id) => audited('definir_conta_padrao', () async {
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

  /// Os últimos meses lidos, do mesmo jeito que em MonthlyLedgerRepository.
  static final _lidos = <DateTime, _Leitura>{};
  static final _montados = <DateTime, ((int, int, int), List<Transaction>)>{};

  /// O que `computeAccountMonth` precisa para o mês: as movimentações dele e, no
  /// lugar de tudo que veio antes, uma linha de abertura por conta.
  ///
  /// A abertura é o saldo de hoje (view `account_balances`) menos o que
  /// aconteceu do primeiro dia do mês em diante, como na tela inicial. Trazer o
  /// histórico inteiro só para somá-lo ficava maior a cada mês de uso.
  ///
  /// Compra no cartão (sem `account_id`) fica de fora: ela não mexe em saldo de
  /// conta nenhuma.
  Future<List<Transaction>> historicoAteOFimDe(DateTime mes) async {
    final inicio = DateTime(mes.year, mes.month);
    final usuario = _uid;
    final ((linhas, linhasEm), (saldos, saldosEm)) = await (
      datado(() => LivroDoMes.desde(inicio)),
      datado(FinanceRepository().accountsWithBalance),
    ).wait;

    _montados.remove(inicio);
    _lidos.remove(inicio);
    if (_lidos.length > 5) _lidos.remove(_lidos.keys.first);
    return _montar(_lidos[inicio] = (
      usuario: usuario,
      mes: inicio,
      linhas: linhas,
      linhasEm: linhasEm,
      saldos: saldos,
      saldosEm: saldosEm,
    ));
  }

  /// O mês já lido, com o que o cliente mudou na tela por cima. Nulo quando ele
  /// ainda não foi lido.
  static List<Transaction>? recalcular(DateTime mes) {
    final lido = _lidos[mes];
    if (lido == null || lido.usuario != supabaseC.auth.currentUser?.id) {
      return null;
    }
    return _montar(lido);
  }

  /// As linhas inteiras do mês já lido, com as compras no cartão e com as
  /// mudanças da tela por cima. Vêm da mesma leitura que [recalcular], e por
  /// isso a lista do extrato nunca discorda do saldo dele.
  static List<TransactionModel> lancamentosDe(DateTime mes) {
    final lido = _lidos[mes];
    if (lido == null || lido.usuario != supabaseC.auth.currentUser?.id) {
      return const [];
    }
    final proximo = DateTime(mes.year, mes.month + 1);
    return [
      for (final l in comMudancas(
        lido.linhas,
        Mudancas.instancia.depoisDe(lido.linhasEm),
        id: (x) => x['id'] as String?,
        de: (x) => x,
        cabe: (x) => entreDatas(x, de: mes),
      ))
        if (entreDatas(l, ate: proximo)) TransactionModel.fromJson(l),
    ];
  }

  /// Ao sair da conta.
  static void esquecer() {
    _lidos.clear();
    _montados.clear();
  }

  static List<Transaction> _montar(_Leitura l) {
    final de = (l.linhasEm, l.saldosEm, Mudancas.instancia.versao);
    if (_montados[l.mes] case (final antes, final pronto) when antes == de) {
      return pronto;
    }
    if (_montados.length > 5) _montados.remove(_montados.keys.first);
    final pronto = _calcular(l);
    _montados[l.mes] = (de, pronto);
    return pronto;
  }

  static List<Transaction> _calcular(_Leitura l) {
    final mudancas = Mudancas.instancia;
    final linhas = comMudancas(
      l.linhas,
      mudancas.depoisDe(l.linhasEm),
      id: (x) => x['id'] as String?,
      de: (x) => x,
      cabe: (x) => entreDatas(x, de: l.mes),
    );
    final mudou = mudancas.depoisDe(l.saldosEm);
    final proximo = DateTime(l.mes.year, l.mes.month + 1);

    final doMes = <Transaction>[];
    final desdeOInicio = <String, double>{};
    for (final x in linhas) {
      final conta = x['account_id'] as String?;
      if (conta == null) continue;
      desdeOInicio[conta] = (desdeOInicio[conta] ?? 0) + efeitoEmConta(x);
      if (!entreDatas(x, ate: proximo)) continue;
      if (movimentacao(x) case final t?) doMes.add(t);
    }

    // Em centavos inteiros: o resto da conta em ponto flutuante apareceria como
    // "-R$ 0,00".
    double emCentavos(double v) => (v * 100).round() / 100;
    return [
      for (final c in l.saldos)
        Transaction(
          id: 'abertura-${c.id}',
          data: DateTime(l.mes.year, l.mes.month, 0),
          valor: emCentavos((c.balance ?? 0) +
              deltaEmConta(mudou, conta: c.id) -
              c.initialBalance -
              (desdeOInicio[c.id] ?? 0)),
          descricao: 'Saldo anterior',
          categoria: 'Outros',
          contaId: c.id,
        ),
      ...doMes,
    ];
  }

  /// Mesmas regras de sinal da view `transaction_effects`, repetidas aqui pelo
  /// mesmo motivo que em MonthlyLedgerRepository: income soma, expense
  /// subtrai, transfer segue o `flow`.
  static Transaction? movimentacao(Map<String, dynamic> l) {
    final data = DateTime.tryParse('${l['date']}');
    if (data == null) return null;
    // Pagamento recusado não move dinheiro. O banco só tem estes dois estados.
    if (!const {'pending', 'confirmed'}.contains(l['confirmation_status'])) {
      return null;
    }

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

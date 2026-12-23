// Fonte real do cabeçalho mensal: o ledger no Supabase.
//
// Regra que manda aqui, e que vem da view `user_balances`: só entra no saldo
// de conta o efeito CONFIRMADO e COM CONTA. Compra no cartão não tem
// account_id — ela é despesa na data da compra, entra na fatura, e o dinheiro
// só sai quando a fatura é paga. Se o gráfico somasse a compra no cartão, o
// "Saldo final" do cabeçalho divergiria do saldo que o resto do app mostra.
//
// O sinal de cada movimentação reproduz a view `transaction_effects`:
//   income   → +amount
//   expense  → −amount
//   transfer → +amount se flow = 'in', −amount se 'out'

import 'package:flutter/foundation.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/main.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';
import 'package:spendify/model/wallet/mudanca.dart';
import 'package:spendify/services/mudancas.dart';

/// O que o banco respondeu para um mês, para quem, e de quando é cada resposta.
typedef _Leitura = ({
  String usuario,
  DateTime mes,
  List<Linha> linhas,
  int linhasEm,
  double saldo,
  int saldoEm,
});

class MonthlyLedgerRepository implements MonthlySource, MesRecalculavel {
  MonthlyLedgerRepository();

  _Leitura? _lido;

  /// Dois anos para trás é o bastante para o piloto, e evita varrer o ledger
  /// inteiro só para desabilitar uma seta.
  @override
  DateTime get primeiroMes {
    final agora = DateTime.now();
    return DateTime(agora.year - 2, agora.month);
  }

  /// Mês atual + 12, como pede o limite de navegação.
  @override
  DateTime get ultimoMes {
    final agora = DateTime.now();
    return DateTime(agora.year, agora.month + 12);
  }

  @override
  Future<MesCarregado> carregar(DateTime mes) async {
    final usuario = supabaseC.auth.currentUser;
    if (usuario == null) return MesCarregado.vazio;

    final inicioDoMes = DateTime(mes.year, mes.month);

    try {
      // Uma consulta só: tudo a partir do início do mês escolhido. Serve para
      // as duas contas — o que aconteceu DENTRO do mês (lista e gráfico) e o
      // que aconteceu DEPOIS dele (para voltar do saldo de hoje até o saldo
      // de abertura daquele mês).
      final (linhas, linhasEm) = await datado(() => supabaseC
          .from('transactions')
          .select(
            'id, date, type, amount, description, category, '
            'account_id, card_id, confirmation_status, flow, '
            // Para os cards do Resumo: a economia mensal filtra por
            // count_in_savings, e "Últimas despesas" mostra a hashtag.
            'count_in_savings, tags',
          )
          .eq('user_id', usuario.id)
          .gte('date', inicioDoMes.toIso8601String())
          .order('date', ascending: true));

      final (saldo, saldoEm) =
          await datado(() => _saldoConsolidado(usuario.id));

      return _montar(_lido = (
        usuario: usuario.id,
        mes: inicioDoMes,
        linhas: linhas,
        linhasEm: linhasEm,
        saldo: saldo,
        saldoEm: saldoEm,
      ));
    } catch (e) {
      debugPrint('MonthlyLedgerRepository: falha ao carregar o mês — $e');
      return MesCarregado.vazio;
    }
  }

  @override
  MesCarregado? recalcular(DateTime mes) {
    final lido = _lido;
    if (lido == null ||
        lido.mes != mes ||
        lido.usuario != supabaseC.auth.currentUser?.id) {
      return null;
    }
    return _montar(lido);
  }

  /// O mês a partir do que foi lido, com as mudanças que ainda não estavam lá.
  MesCarregado _montar(_Leitura l) {
    final mudancas = Mudancas.instancia;
    final linhas = comMudancas(
      l.linhas,
      mudancas.depoisDe(l.linhasEm),
      id: (x) => x['id'] as String?,
      de: (x) => x,
      cabe: (x) => entreDatas(x, de: l.mes),
    );
    final saldoDeHoje = l.saldo + deltaEmConta(mudancas.depoisDe(l.saldoEm));

    // Saldo de abertura do mês = saldo de hoje menos tudo o que mexeu em
    // conta do início do mês para cá. Anda o ledger de trás para frente.
    final inicioDoProximo = DateTime(l.mes.year, l.mes.month + 1);
    var efeitosDesdeOInicio = 0.0;
    final doMes = <Transaction>[];

    for (final linha in linhas) {
      final t = _paraTransacao(linha);
      if (t == null) continue;

      if (t.entraNaLinha) efeitosDesdeOInicio += t.valor;

      final dentroDoMes = t.data.isBefore(inicioDoProximo);
      if (dentroDoMes) doMes.add(t);
    }

    return MesCarregado(
      saldoInicial: saldoDeHoje - efeitosDesdeOInicio,
      transacoes: doMes,
    );
  }

  /// Saldo consolidado de hoje, da view derivada. Mesmo número que a home já
  /// usa — nenhuma segunda contabilidade.
  Future<double> _saldoConsolidado(String userId) async {
    final linha = await supabaseC
        .from('user_balances')
        .select('balance')
        .eq('user_id', userId)
        .maybeSingle();
    return ((linha?['balance'] as num?) ?? 0).toDouble();
  }

  Transaction? _paraTransacao(Map<String, dynamic> l) {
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

    return Transaction(
      id: '${l['id']}',
      data: data,
      valor: valor,
      descricao: _descricao(l, tipo),
      categoria: '${l['category'] ?? 'Outros'}',
      pendente: '${l['confirmation_status']}' == 'pending',
      afetaSaldoDeConta: l['account_id'] != null,
      noCartao: l['card_id'] != null,
      ehTransferencia: tipo == 'transfer',
      contaId: l['account_id'] as String?,
      consideraNaEconomia: l['count_in_savings'] as bool? ?? true,
      marcadores: _marcadores(l['tags']),
    );
  }

  /// `tags` vem como `text[]`. Linha antiga pode não ter a coluna ainda, e
  /// um cast cru derrubaria a carga do mês inteiro por causa de um marcador.
  static List<String> _marcadores(dynamic bruto) {
    if (bruto is! List) return const [];
    return [
      for (final t in bruto)
        if (t != null && '$t'.trim().isNotEmpty) '$t'.trim(),
    ];
  }

  /// Movimentação sem descrição acontece — importação de CSV costuma vir
  /// assim. Mostrar vazio seria pior que mostrar o tipo.
  String _descricao(Map<String, dynamic> l, String tipo) {
    final texto = '${l['description'] ?? ''}'.trim();
    if (texto.isNotEmpty) return texto;
    return switch (tipo) {
      'income' => 'Receita',
      'transfer' => 'Transferência',
      _ => 'Despesa',
    };
  }
}

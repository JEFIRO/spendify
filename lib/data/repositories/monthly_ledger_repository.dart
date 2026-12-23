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

import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/livro_do_mes.dart';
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

  /// Os últimos meses lidos: voltar a um deles não espera nem o disco.
  final _lidos = <DateTime, _Leitura>{};

  /// O último cálculo de cada mês e o que entrou nele. Trocar de mês e voltar
  /// não refaz a conta, só mostra.
  final _montados = <DateTime, ((int, int, int), MesCarregado)>{};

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

    // O que aconteceu DENTRO do mês (lista e gráfico), o que aconteceu DEPOIS
    // dele (para voltar do saldo de hoje até o de abertura) e o saldo de hoje.
    final ((linhas, linhasEm), (saldo, saldoEm)) = await (
      datado(() => LivroDoMes.desde(inicioDoMes)),
      datado(() => _saldoConsolidado(usuario.id)),
    ).wait;

    _montados.remove(inicioDoMes);
    _lidos.remove(inicioDoMes);
    if (_lidos.length > 5) _lidos.remove(_lidos.keys.first);
    return _montar(_lidos[inicioDoMes] = (
      usuario: usuario.id,
      mes: inicioDoMes,
      linhas: linhas,
      linhasEm: linhasEm,
      saldo: saldo,
      saldoEm: saldoEm,
    ));
  }

  @override
  MesCarregado? recalcular(DateTime mes) {
    final lido = _lidos[mes];
    if (lido == null || lido.usuario != supabaseC.auth.currentUser?.id) {
      return null;
    }
    return _montar(lido);
  }

  @override
  Linha? linhaDe(String id) => _lidos.values
      .expand(_comMudancas)
      // As de depois do mês vêm só com o que a conta do saldo usa.
      .where((l) => l['id'] == id && l.containsKey('description'))
      .firstOrNull;

  @override
  void esquecer() {
    _lidos.clear();
    _montados.clear();
  }

  List<Linha> _comMudancas(_Leitura l) => comMudancas(
        l.linhas,
        Mudancas.instancia.depoisDe(l.linhasEm),
        id: (x) => x['id'] as String?,
        de: (x) => x,
        cabe: (x) => entreDatas(x, de: l.mes),
      );

  /// O mês a partir do que foi lido, com as mudanças que ainda não estavam lá.
  MesCarregado _montar(_Leitura l) {
    final de = (l.linhasEm, l.saldoEm, Mudancas.instancia.versao);
    if (_montados[l.mes] case (final antes, final pronto) when antes == de) {
      return pronto;
    }
    if (_montados.length > 5) _montados.remove(_montados.keys.first);
    final pronto = _calcular(l);
    _montados[l.mes] = (de, pronto);
    return pronto;
  }

  MesCarregado _calcular(_Leitura l) {
    final linhas = _comMudancas(l);
    final saldoDeHoje =
        l.saldo + deltaEmConta(Mudancas.instancia.depoisDe(l.saldoEm));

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

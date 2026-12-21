// Repositório mockado: quatro meses seguidos com dados diferentes, para dar
// o que testar na troca de mês.
//
// Os meses são ancorados no mês corrente (−2, −1, 0, +1), então o app sempre
// abre num mês que tem dados, seja qual for a data de hoje.

import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/model/monthly/monthly_transaction.dart';

class MockTransactionRepository implements MonthlySource {
  MockTransactionRepository();

  @override
  DateTime get primeiroMes => mesComDeslocamento(-2);

  @override
  DateTime get ultimoMes => mesComDeslocamento(12);

  @override
  Future<MesCarregado> carregar(DateTime mes) async {
    final resultado = await Future.wait([
      transacoesDoMes(mes),
      saldoInicialDoMes(mes),
    ]);
    return MesCarregado(
      saldoInicial: resultado[1] as double,
      transacoes: resultado[0] as List<Transaction>,
    );
  }

  /// Saldo que existia antes do primeiro mês com dados. Tudo o mais é derivado
  /// daqui somando as transações confirmadas — nenhum saldo é digitado.
  static const double saldoDeAbertura = 2150.00;

  static DateTime get _mesAtual {
    final agora = DateTime.now();
    return DateTime(agora.year, agora.month);
  }

  static DateTime mesComDeslocamento(int offset) {
    final base = _mesAtual;
    return DateTime(base.year, base.month + offset);
  }

  // Os limites viraram os getters de MonthlySource, no topo da classe.

  static String _chave(DateTime mes) =>
      '${mes.year}-${mes.month.toString().padLeft(2, '0')}';

  /// Simula latência de rede, para o estado de carregamento ser visível.
  Future<List<Transaction>> transacoesDoMes(DateTime mes) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    return _dados[_chave(DateTime(mes.year, mes.month))] ?? const [];
  }

  /// Saldo com que o mês começa = saldo final do mês anterior. Reproduz a
  /// cadeia desde o saldo de abertura, somando só o que está confirmado.
  Future<double> saldoInicialDoMes(DateTime mes) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final alvo = DateTime(mes.year, mes.month);
    var saldo = saldoDeAbertura;
    for (final entrada in _dados.entries) {
      final partes = entrada.key.split('-');
      final m = DateTime(int.parse(partes[0]), int.parse(partes[1]));
      if (m.isBefore(alvo)) {
        for (final t in entrada.value) {
          if (!t.pendente) saldo += t.valor;
        }
      }
    }
    return saldo;
  }

  // ── Dados ────────────────────────────────────────────────────────────────

  static Transaction _t(
    String id,
    DateTime mes,
    int dia,
    int hora,
    int minuto,
    double valor,
    String descricao,
    String categoria, {
    bool pendente = false,
  }) =>
      Transaction(
        id: id,
        data: DateTime(mes.year, mes.month, dia, hora, minuto),
        valor: valor,
        descricao: descricao,
        categoria: categoria,
        pendente: pendente,
      );

  static final Map<String, List<Transaction>> _dados = () {
    final m2 = mesComDeslocamento(-2);
    final m1 = mesComDeslocamento(-1);
    final m0 = mesComDeslocamento(0);
    final mf = mesComDeslocamento(1);

    return <String, List<Transaction>>{
      // Mês fechado e tranquilo: sobra no fim.
      _chave(m2): [
        _t('m2-1', m2, 5, 9, 10, 4200.00, 'Salário', 'Salário'),
        _t('m2-2', m2, 5, 18, 40, -1450.00, 'Aluguel', 'Moradia'),
        _t('m2-3', m2, 9, 11, 25, -312.80, 'Compra do mês', 'Mercado'),
        _t('m2-4', m2, 14, 20, 5, -89.90, 'Streaming e nuvem', 'Assinaturas'),
        _t('m2-5', m2, 18, 8, 30, -210.00, 'Combustível', 'Transporte'),
        _t('m2-6', m2, 23, 13, 15, -156.40, 'Farmácia', 'Saúde'),
        _t('m2-7', m2, 27, 19, 50, -98.00, 'Cinema e jantar', 'Lazer'),
      ],

      // Mês apertado: entra um freelance, mas o cartão e a escola pesam.
      _chave(m1): [
        _t('m1-1', m1, 5, 9, 5, 4200.00, 'Salário', 'Salário'),
        _t('m1-2', m1, 5, 18, 35, -1450.00, 'Aluguel', 'Moradia'),
        _t('m1-3', m1, 7, 10, 0, -780.00, 'Matrícula da escola', 'Educação'),
        _t('m1-4', m1, 11, 16, 20, -421.65, 'Compra do mês', 'Mercado'),
        _t('m1-5', m1, 12, 9, 45, 950.00, 'Freelance de projeto', 'Freelance'),
        _t('m1-6', m1, 15, 21, 10, -89.90, 'Streaming e nuvem', 'Assinaturas'),
        _t('m1-7', m1, 19, 7, 55, -265.30, 'Combustível', 'Transporte'),
        _t('m1-8', m1, 22, 12, 40, -138.70, 'Consulta', 'Saúde'),
        _t('m1-9', m1, 26, 20, 15, -302.10, 'Aniversário em casa', 'Lazer'),
        _t('m1-10', m1, 28, 14, 5, -189.90, 'Compra da semana', 'Mercado'),
      ],

      // Mês corrente: tem uma sequência de cinco dias seguidos com
      // movimentação (17 a 21), vários deles com mais de um lançamento. É o
      // caso que mostra a soma por dia virando um único ponto e a curva
      // ligando os dias sem quebrar.
      _chave(m0): [
        _t('m0-1', m0, 3, 9, 0, 4200.00, 'Salário', 'Salário'),
        _t('m0-2', m0, 3, 18, 30, -1450.00, 'Aluguel', 'Moradia'),
        _t('m0-3', m0, 6, 11, 10, -398.40, 'Compra do mês', 'Mercado'),
        _t('m0-4', m0, 8, 19, 25, -1280.00, 'Fatura do cartão', 'Moradia'),
        _t('m0-5', m0, 13, 13, 0, -89.90, 'Streaming e nuvem', 'Assinaturas'),

        // ── Cinco dias seguidos ────────────────────────────────────────────
        _t('m0-6', m0, 17, 7, 40, -62.30, 'Padaria', 'Alimentação'),
        _t('m0-7', m0, 17, 19, 5, -148.90, 'Compra da semana', 'Mercado'),

        _t('m0-8', m0, 18, 10, 30, -920.00, 'Conserto do carro', 'Transporte'),

        _t('m0-9', m0, 19, 8, 15, -38.00, 'Estacionamento', 'Transporte'),
        _t('m0-10', m0, 19, 14, 20, -210.00, 'Presente', 'Lazer'),
        _t('m0-11', m0, 19, 18, 50, -77.40, 'Farmácia', 'Saúde'),

        _t('m0-12', m0, 20, 9, 40, 600.00, 'Freelance de projeto',
            'Freelance'),

        _t('m0-13', m0, 21, 15, 20, -284.70, 'Compra da semana', 'Mercado'),
        _t('m0-14', m0, 21, 20, 10, -96.00, 'Cinema', 'Lazer'),
        // ───────────────────────────────────────────────────────────────────

        _t('m0-15', m0, 26, 17, 5, -312.00, 'Dentista', 'Saúde'),

        // Previstos: entram no Previsto, não no Saldo final, e não viram
        // ponto no gráfico.
        _t('m0-16', m0, 28, 10, 0, -149.90, 'Internet', 'Moradia',
            pendente: true),
        _t('m0-17', m0, 29, 10, 0, -320.00, 'Parcela da geladeira', 'Moradia',
            pendente: true),
      ],

      // Mês à frente: quase só previsto, para exercitar o estado de "ainda não
      // aconteceu" sem cair no estado vazio.
      _chave(mf): [
        _t('mf-1', mf, 5, 9, 0, 4200.00, 'Salário', 'Salário', pendente: true),
        _t('mf-2', mf, 5, 18, 30, -1450.00, 'Aluguel', 'Moradia',
            pendente: true),
        _t('mf-3', mf, 10, 10, 0, -89.90, 'Streaming e nuvem', 'Assinaturas',
            pendente: true),
      ],
    };
  }();
}

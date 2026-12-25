/// O relatório do mês, como ele chega do banco.
///
/// A classe tem dois formatos possíveis, e isso é de propósito: ou o mês foi
/// aprovado e há relatório, ou não foi e há apenas o estado em que ele parou.
/// Modelar como "relatório com campos vazios" seria convidar a tela a mostrar
/// R$ 0,00 para um mês que ninguém conferiu — um número inventado tem a mesma
/// aparência de um número apurado.
library;

class MonthReport {
  /// Um profissional revisou e aprovou.
  final bool liberado;

  /// O mês foi encerrado por quem não tem revisor: há números, mas nenhum
  /// profissional olhou, e nada pode dizer o contrário (seção 7 do PRD).
  final bool resumoProprio;

  final DateTime mes;

  /// Em que ponto o mês parou, quando não está liberado: `open`, `submitted`
  /// ou `changes_requested`. É o que a tela usa para dizer o que falta.
  final String estado;

  final ReportResumo? resumo;
  final List<ReportCategoria> categorias;
  final List<ReportFatura> faturas;
  final List<ReportDivida> dividas;
  final List<ReportFixa> fixas;
  final ReportMesAnterior? mesAnterior;
  final List<ReportRecomendacao> recomendacoes;

  /// Bloco 6 do PRD: o que o profissional identificou olhando este mês.
  final String? pontosIdentificados;

  /// Bloco 8 do PRD: o que fazer no próximo período.
  final String? planoDeAcoes;

  final ReportAprovacao? aprovacao;

  const MonthReport({
    required this.liberado,
    this.resumoProprio = false,
    required this.mes,
    required this.estado,
    this.resumo,
    this.categorias = const [],
    this.faturas = const [],
    this.dividas = const [],
    this.fixas = const [],
    this.mesAnterior,
    this.recomendacoes = const [],
    this.pontosIdentificados,
    this.planoDeAcoes,
    this.aprovacao,
  });

  factory MonthReport.fromJson(Map<String, dynamic> j) {
    final liberado = j['liberado'] == true;
    final mes = DateTime.parse(j['mes'] as String);
    final estado = (j['estado'] as String?) ?? 'open';

    final resumoProprio = !liberado && j['resumo_proprio'] == true;

    if (!liberado && !resumoProprio) {
      return MonthReport(liberado: false, mes: mes, estado: estado);
    }

    List<T> lista<T>(String chave, T Function(Map<String, dynamic>) de) =>
        ((j[chave] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(de)
            .toList();

    return MonthReport(
      liberado: liberado,
      resumoProprio: resumoProprio,
      mes: mes,
      estado: estado,
      resumo: j['resumo'] == null
          ? null
          : ReportResumo.fromJson(j['resumo'] as Map<String, dynamic>),
      categorias: lista('categorias', ReportCategoria.fromJson),
      faturas: lista('faturas', ReportFatura.fromJson),
      dividas: lista('dividas', ReportDivida.fromJson),
      fixas: lista('fixas', ReportFixa.fromJson),
      mesAnterior: j['mes_anterior'] == null
          ? null
          : ReportMesAnterior.fromJson(j['mes_anterior'] as Map<String, dynamic>),
      recomendacoes: lista('recomendacoes', ReportRecomendacao.fromJson),
      pontosIdentificados: _texto(j['pontos_identificados']),
      planoDeAcoes: _texto(j['plano_de_acoes']),
      aprovacao: j['aprovacao'] == null
          ? null
          : ReportAprovacao.fromJson(j['aprovacao'] as Map<String, dynamic>),
    );
  }

  /// Texto em branco é o mesmo que texto ausente.
  ///
  /// O profissional que abre o campo, pensa e sai sem escrever deixa string
  /// vazia, não null. Sem isto o relatório ganharia um bloco com título e
  /// nada embaixo, que é pior do que não ter o bloco.
  static String? _texto(Object? v) {
    final s = (v as String?)?.trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  /// Há o que mostrar e exportar, revisado ou não.
  bool get temNumeros => liberado || resumoProprio;

  /// O que falta para o relatório existir, dito ao cliente.
  String get oQueFalta => switch (estado) {
        'open' => 'Primeiro encerre o mês, em Fechamento do mês.',
        'submitted' => 'Seu profissional está conferindo este mês.',
        'changes_requested' => 'Ele pediu complementação antes de aprovar.',
        _ => 'Este mês ainda não foi aprovado.',
      };
}

double _num(dynamic v) => v == null ? 0 : (v as num).toDouble();
DateTime? _data(dynamic v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

class ReportResumo {
  final double entrou, saiu, margem, saldo;
  const ReportResumo(this.entrou, this.saiu, this.margem, this.saldo);
  factory ReportResumo.fromJson(Map<String, dynamic> j) => ReportResumo(
      _num(j['entrou']), _num(j['saiu']), _num(j['margem']), _num(j['saldo']));
}

class ReportCategoria {
  final String categoria;
  final double total;
  const ReportCategoria(this.categoria, this.total);
  factory ReportCategoria.fromJson(Map<String, dynamic> j) =>
      ReportCategoria(j['categoria'] as String? ?? '—', _num(j['total']));
}

class ReportFatura {
  final String cartao, situacao;
  final double total;
  final DateTime? vencimento;
  const ReportFatura(this.cartao, this.total, this.vencimento, this.situacao);
  factory ReportFatura.fromJson(Map<String, dynamic> j) => ReportFatura(
      j['cartao'] as String? ?? '—',
      _num(j['total']),
      _data(j['vencimento']),
      j['situacao'] as String? ?? 'open');
  bool get paga => situacao == 'paid';
}

class ReportDivida {
  final String nome;
  final double falta, parcela;
  final int pagas, total;
  const ReportDivida(this.nome, this.falta, this.parcela, this.pagas, this.total);
  factory ReportDivida.fromJson(Map<String, dynamic> j) => ReportDivida(
      j['nome'] as String? ?? '—',
      _num(j['falta']),
      _num(j['parcela']),
      (j['pagas'] as num?)?.toInt() ?? 0,
      (j['total'] as num?)?.toInt() ?? 0);
}

class ReportFixa {
  final String descricao, tipo;
  final double valor;
  final int dia;
  const ReportFixa(this.descricao, this.valor, this.dia, this.tipo);
  factory ReportFixa.fromJson(Map<String, dynamic> j) => ReportFixa(
      j['descricao'] as String? ?? '—',
      _num(j['valor']),
      (j['dia'] as num?)?.toInt() ?? 1,
      j['tipo'] as String? ?? 'expense');
}

class ReportMesAnterior {
  final DateTime mes;
  final double entrou, saiu, margem;
  const ReportMesAnterior(this.mes, this.entrou, this.saiu, this.margem);
  factory ReportMesAnterior.fromJson(Map<String, dynamic> j) =>
      ReportMesAnterior(DateTime.parse(j['mes'] as String), _num(j['entrou']),
          _num(j['saiu']), _num(j['margem']));
}

class ReportRecomendacao {
  final String titulo, estado;
  final String? resposta;
  final DateTime? decidida;
  const ReportRecomendacao(
      this.titulo, this.estado, this.resposta, this.decidida);
  factory ReportRecomendacao.fromJson(Map<String, dynamic> j) =>
      ReportRecomendacao(j['titulo'] as String? ?? '—',
          j['estado'] as String? ?? 'pending',
          j['resposta'] as String?, _data(j['decidida']));
}

class ReportAprovacao {
  final DateTime? aprovadoEm, enviadoEm;
  final String? revisadoPor, nota;
  const ReportAprovacao(
      this.aprovadoEm, this.enviadoEm, this.revisadoPor, this.nota);
  factory ReportAprovacao.fromJson(Map<String, dynamic> j) => ReportAprovacao(
      _data(j['aprovado_em']),
      _data(j['enviado_em']),
      j['revisado_por'] as String?,
      j['nota'] as String?);
}

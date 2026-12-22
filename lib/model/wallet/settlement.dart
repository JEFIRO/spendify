// A regra de efetivar, separada do banco e da tela.
//
// Aqui mora a decisão: em que situação a movimentação está, e o que fazer
// quando o cliente toca no ícone de status. A execução — escrever no banco —
// é do SettlementRepository; o diálogo é da tela. Esta parte é pura para
// poder ser testada sem Supabase e sem Flutter, porque é ela que erra em
// silêncio: efetivar no mês errado só aparece no fechamento do mês.
//
// A regra do razão (PRODUCT.md, nº 1) continua valendo: o mês em que a linha
// aparece é o da efetivação quando efetivada, e o do vencimento quando não.
// Por isso efetivar pode mudar o mês — e por isso existe o diálogo.

/// Em que pé está a movimentação, do ponto de vista de quem olha a lista.
enum Situacao { atrasada, pendente, efetivada }

extension SituacaoX on Situacao {
  String get rotulo => switch (this) {
        Situacao.atrasada => 'Atrasado',
        Situacao.pendente => 'Pendente',
        Situacao.efetivada => 'Efetivada',
      };
}

/// Atrasada = venceu e ninguém confirmou. Pendente = ainda tem prazo.
///
/// `hoje` entra como argumento, nunca `DateTime.now()` aqui dentro: é o que
/// permite testar a virada do dia sem mexer no relógio da máquina.
Situacao situacaoDe({
  required bool confirmada,
  required DateTime vencimento,
  required DateTime hoje,
}) {
  if (confirmada) return Situacao.efetivada;
  final v = _dia(vencimento);
  final h = _dia(hoje);
  return v.isBefore(h) ? Situacao.atrasada : Situacao.pendente;
}

/// Quantos dias se passaram do vencimento. Zero quando ainda não venceu.
int diasDeAtraso({required DateTime vencimento, required DateTime hoje}) {
  final dias = _dia(hoje).difference(_dia(vencimento)).inDays;
  return dias > 0 ? dias : 0;
}

/// Como a efetivação vai ser gravada. Os nomes são os mesmos que a função
/// `settle_transaction` entende, para não haver tradução pelo caminho.
enum ModoDeEfetivacao {
  /// Data de efetivação = o próprio vencimento: conta no mês de origem.
  vencimento,

  /// Data de efetivação = hoje: conta no mês corrente, no lugar onde está.
  agora,

  /// A ocorrência do mês de vencimento sai e nasce uma efetivada no mês
  /// corrente, com os mesmos dados. Só para fixas.
  mover,
}

extension ModoDeEfetivacaoX on ModoDeEfetivacao {
  String get valorNoBanco => name;
}

/// O que fazer quando o cliente pede para efetivar.
sealed class PlanoDeEfetivacao {
  const PlanoDeEfetivacao();
}

/// Vence no mês que está na tela: não há o que perguntar.
class EfetivarDireto extends PlanoDeEfetivacao {
  final ModoDeEfetivacao modo;
  const EfetivarDireto([this.modo = ModoDeEfetivacao.agora]);
}

/// Vence em outro mês: o cliente escolhe em qual mês isso vai contar.
class PerguntarOndeContabilizar extends PlanoDeEfetivacao {
  final DateTime mesDeVencimento;

  /// O mês em que a efetivação cairia se fosse hoje. É o que o botão da
  /// direita oferece, e o que o cliente precisa reconhecer para escolher.
  final DateTime mesSelecionado;

  /// Fixa muda o texto do diálogo e o modo do segundo botão: só numa série
  /// faz sentido apagar a ocorrência de um mês e lançá-la noutro.
  final bool ehFixa;

  const PerguntarOndeContabilizar({
    required this.mesDeVencimento,
    required this.mesSelecionado,
    required this.ehFixa,
  });

  /// O que o botão "Contabilizar em <mês>" faz. Fora de uma série não há
  /// ocorrência para apagar: basta a data de efetivação ser hoje.
  ModoDeEfetivacao get modoDoMesCorrente =>
      ehFixa ? ModoDeEfetivacao.mover : ModoDeEfetivacao.agora;
}

/// A decisão. Compara mês com mês — o dia não importa aqui.
PlanoDeEfetivacao decidirEfetivacao({
  required DateTime vencimento,
  required DateTime hoje,
  required bool ehFixa,
}) {
  final doVencimento = DateTime(vencimento.year, vencimento.month);
  final deHoje = DateTime(hoje.year, hoje.month);

  // A pergunta é sobre o mês em que o dinheiro vai contar, e quem decide
  // isso é a data da efetivação — hoje. O mês que está na tela não entra:
  // comparar com ele fazia uma receita de Janeiro, aberta em Janeiro, ser
  // efetivada sem pergunta e cair em Dezembro, porque "agora" é Dezembro.
  if (doVencimento == deHoje) return const EfetivarDireto();

  return PerguntarOndeContabilizar(
    mesDeVencimento: doVencimento,
    mesSelecionado: deHoje,
    ehFixa: ehFixa,
  );
}

/// Em que mês a linha vai aparecer depois de efetivada por este modo. É a
/// regra do razão aplicada ao resultado — e o que os testes checam.
DateTime mesContabilizado({
  required ModoDeEfetivacao modo,
  required DateTime vencimento,
  required DateTime hoje,
}) {
  final d = modo == ModoDeEfetivacao.vencimento ? vencimento : hoje;
  return DateTime(d.year, d.month);
}

DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

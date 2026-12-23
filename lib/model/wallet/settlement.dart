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

import 'package:spendify/model/wallet/mudanca.dart';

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

/// Vence no mês de hoje ou no que está na tela: não há o que perguntar.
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
///
/// [mesNaTela] é o mês que o cliente está vendo. Vencer nele dispensa a
/// pergunta: a linha continua contando onde ele a vê. Quando esse mês não é o de
/// hoje, a efetivação leva a data do vencimento — com a de hoje, uma receita de
/// Janeiro, aberta em Janeiro, cairia em Dezembro sem ninguém perguntar nada.
PlanoDeEfetivacao decidirEfetivacao({
  required DateTime vencimento,
  required DateTime hoje,
  required bool ehFixa,
  DateTime? mesNaTela,
}) {
  final doVencimento = DateTime(vencimento.year, vencimento.month);
  final deHoje = DateTime(hoje.year, hoje.month);

  if (doVencimento == deHoje) return const EfetivarDireto();
  if (mesNaTela != null &&
      doVencimento == DateTime(mesNaTela.year, mesNaTela.month)) {
    return const EfetivarDireto(ModoDeEfetivacao.vencimento);
  }

  return PerguntarOndeContabilizar(
    mesDeVencimento: doVencimento,
    mesSelecionado: deHoje,
    ehFixa: ehFixa,
  );
}

/// Como a linha fica ao efetivar, sem esperar o servidor: a mesma conta que
/// `settle_transaction` faz lá (0023). As duas precisam dar igual, porque a
/// resposta dele entra no lugar desta previsão.
///
/// [idProvisorio] só é usado no modo `mover`, em que nasce outra linha.
List<LinhaMudada> linhasAoEfetivar(
  Linha origem,
  ModoDeEfetivacao modo, {
  required DateTime hoje,
  required String idProvisorio,
}) {
  final vencimento = origem['due_date'] ?? origem['date'];
  final quando =
      modo == ModoDeEfetivacao.vencimento ? vencimento : diaNoBanco(hoje);
  final efetivada = <String, dynamic>{
    'date': quando,
    'due_date': vencimento,
    'settled_date': quando,
    'confirmation_status': 'confirmed',
    // Outra data pode ser outra fatura. Sem fatura gravada, a compra cai na que
    // a data pede; a certa vem na resposta.
    if (origem['card_id'] != null && quando != origem['date'])
      'card_invoice_id': null,
  };
  return [
    LinhaMudada(
      antes: origem,
      depois: modo == ModoDeEfetivacao.mover
          ? {
              for (final coluna in _copiadasAoMover)
                if (origem[coluna] != null) coluna: origem[coluna],
              'id': idProvisorio,
              ...efetivada,
              'settled_from': origem,
            }
          : {...origem, ...efetivada},
    ),
  ];
}

/// Como a linha fica ao voltar para pendente ou ao desfazer: a conta de
/// `unsettle_transaction`. A que nasceu de uma ocorrência apagada sai, e a
/// ocorrência volta com o id que tinha.
List<LinhaMudada> linhasAoDesfazer(Linha atual) {
  final apagada = atual['settled_from'] as Map?;
  return [
    LinhaMudada(
      antes: atual,
      depois: apagada != null
          ? apagada.cast<String, dynamic>()
          : {
              ...atual,
              'confirmation_status': 'pending',
              'settled_date': null,
              'date': atual['due_date'] ?? atual['date'],
            },
    ),
  ];
}

/// O que `settle_transaction` leva da ocorrência apagada para a nova linha.
const _copiadasAoMover = [
  'user_id',
  'amount',
  'description',
  'type',
  'category',
  'subcategory',
  'account_id',
  'card_id',
  'source',
  'notes',
  'tags',
  'installment_number',
  'installments_total',
  'is_refund',
  'count_in_stats',
  'count_in_total',
  'count_in_budget',
  'count_in_savings',
];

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

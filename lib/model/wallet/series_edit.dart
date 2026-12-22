// O que uma correção alcança quando a linha é de uma conta fixa.
//
// Uma série tem duas naturezas misturadas. O que ela DESCREVE — o nome, o
// valor, a categoria, a conta de onde sai — é o mesmo mês a mês: é a conta
// de luz, o aluguel, o salário. O que ela MARCA no tempo — a data de cada
// ocorrência, se aquela já foi paga — é de cada mês, e de mais ninguém.
//
// Corrigir "esta e as próximas" só pode tocar na primeira natureza. Levar a
// data junto emparelharia todas as ocorrências no mesmo dia, e levar a
// efetivação daria por pagos meses que ninguém pagou.

import 'package:spendify/model/transaction_model.dart';

/// Até onde uma correção alcança numa série.
enum AlcanceDaEdicao { soEsta, estaEAsProximas, todas }

extension AlcanceDaEdicaoX on AlcanceDaEdicao {
  String get rotulo => switch (this) {
        AlcanceDaEdicao.soEsta => 'Só esta',
        AlcanceDaEdicao.estaEAsProximas => 'Esta e as próximas',
        AlcanceDaEdicao.todas => 'Todas',
      };

  /// Alcança outras linhas além da que está aberta?
  bool get vaiAlemDesta => this != AlcanceDaEdicao.soEsta;
}

/// As colunas que a série inteira compartilha.
///
/// Fora desta lista fica tudo o que pertence a um mês só: `date`,
/// `due_date`, `settled_date` e `confirmation_status`.
const camposQueASerieCompartilha = <String>{
  'amount',
  'description',
  'category',
  'subcategory',
  'account_id',
  'card_id',
  'payment_method',
  'notes',
  'tags',
};

/// Dos campos gravados na linha aberta, os que também valem para as outras.
Map<String, dynamic> oQueVaiParaASerie(Map<String, dynamic> campos) => {
      for (final e in campos.entries)
        if (camposQueASerieCompartilha.contains(e.key)) e.key: e.value,
    };

/// As ocorrências que a correção alcança, além da que está aberta.
///
/// "Esta e as próximas" conta pela data da ocorrência, não pela ordem em
/// que foram criadas: é o calendário que o cliente tem na cabeça. O mês
/// aberto fica de fora porque já foi gravado antes, direto.
List<TransactionModel> ocorrenciasAlcancadas({
  required AlcanceDaEdicao alcance,
  required List<TransactionModel> serie,
  required TransactionModel atual,
}) {
  if (!alcance.vaiAlemDesta) return const [];

  return serie.where((o) {
    if (o.id == null || o.id == atual.id) return false;
    if (alcance == AlcanceDaEdicao.todas) return true;
    return o.date.isAfter(atual.date);
  }).toList();
}

/// O molde da recorrência, atualizado com o que a correção mudou.
///
/// É ele que vai gerar os meses que ainda não existem. Sem isto, corrigir
/// "esta e as próximas" arrumaria as ocorrências já criadas e o mês
/// seguinte voltaria errado.
///
/// O dia do vencimento não entra: mudar o dia é mudar o calendário da
/// série, e isso se faz na tela de recorrências, com as perguntas que o
/// caso pede.
Map<String, dynamic> moldeAtualizado(Map<String, dynamic> campos) => {
      for (final chave in const ['amount', 'description', 'category'])
        if (campos.containsKey(chave)) chave: campos[chave],
      if (campos.containsKey('account_id')) 'account_id': campos['account_id'],
      if (campos.containsKey('card_id')) 'card_id': campos['card_id'],
    };

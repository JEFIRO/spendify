// O que uma ação muda nos lançamentos, antes de o servidor responder.
//
// A tela não espera a rede: a ação descreve como as linhas vão ficar, e quem
// mostra lançamentos põe essa descrição por cima do que leu do banco. Se a
// gravação falhar, a descrição sai e a conta refeita volta sozinha ao que era;
// nenhuma tela precisa saber desfazer.
//
// Funções puras: sem rede, sem GetX, sem relógio.

/// Uma linha de `transactions`, com os nomes das colunas. É o formato comum aos
/// controladores, que guardam cada um a sua versão do lançamento.
typedef Linha = Map<String, dynamic>;

/// Uma linha antes e depois. Sem [antes], nasceu; sem [depois], saiu.
class LinhaMudada {
  final Linha? antes;
  final Linha? depois;

  const LinhaMudada({this.antes, this.depois})
      : assert(antes != null || depois != null);

  LinhaMudada get inversa => LinhaMudada(antes: depois, depois: antes);

  Iterable<String> get ids => {
        if (antes?['id'] case final String id) id,
        if (depois?['id'] case final String id) id,
      };
}

/// Uma ação do cliente, com todas as linhas que ela mexe.
class Mudanca {
  Mudanca(this.linhas);

  List<LinhaMudada> linhas;

  /// Quando o servidor confirmou, no relógio de `Mudancas`. Nulo enquanto a
  /// gravação está no ar.
  int? confirmadaEm;

  bool get noAr => confirmadaEm == null;
}

/// [l] com [campos] trocados.
///
/// A compra que muda de dia ou de cartão larga a fatura: até o banco dizer a
/// nova, ela se encaixa pela data. Parcela só larga se trocar de cartão, porque
/// segue a fila do parcelamento.
Linha corrigida(Linha l, Linha campos) {
  final nova = {...l, ...campos};
  final outroCartao = nova['card_id'] != l['card_id'];
  final outroDia = nova['date'] != l['date'] && l['installments_total'] == null;
  if (outroCartao || outroDia) nova['card_invoice_id'] = null;
  return nova;
}

/// [base] com as [mudancas] por cima, na ordem em que aconteceram.
///
/// [cabe] diz se uma linha pertence a esta lista: a que muda de mês ou de tipo
/// sai de uma lista e aparece na outra. A troca é pelo [id], então repetir a
/// conta sobre uma base que já traz a mudança dá o mesmo resultado. Só as linhas
/// mudadas são refeitas; as outras seguem sendo os mesmos objetos, e quando
/// nada disso é com esta lista volta a própria [base].
List<T> comMudancas<T>(
  List<T> base,
  Iterable<Mudanca> mudancas, {
  required String? Function(T) id,
  required T Function(Linha) de,
  required bool Function(Linha) cabe,
}) {
  var lista = base;
  for (final l in mudancas.expand((m) => m.linhas)) {
    final ids = l.ids.toSet();
    final onde = lista.indexWhere((x) => ids.contains(id(x)));
    final depois = l.depois;
    final entra = depois != null && cabe(depois);
    if (onde < 0 && !entra) continue;

    if (identical(lista, base)) lista = [...base];
    lista.removeWhere((x) => ids.contains(id(x)));
    if (entra) lista.insert(onde < 0 ? lista.length : onde, de(depois));
  }
  return lista;
}

/// [l] depois das [mudancas]; nulo se ela saiu. Efetivar em outro mês troca a
/// ocorrência por outra linha, e quem está olhando para ela segue a nova.
Linha? seguir(Linha l, Iterable<Mudanca> mudancas) {
  var id = l['id'];
  Linha? atual = l;
  for (final m in mudancas.expand((m) => m.linhas)) {
    if (!m.ids.contains(id)) continue;
    atual = m.depois;
    id = atual?['id'] ?? id;
  }
  return atual;
}

/// A linha cai entre [de], inclusive, e [ate], exclusive? As datas vêm do banco
/// como `aaaa-mm-dd`, e nesse formato a ordem do texto é a do calendário.
bool entreDatas(Linha l, {DateTime? de, DateTime? ate}) {
  final dia = '${l['date']}';
  return (de == null || dia.compareTo(diaNoBanco(de)) >= 0) &&
      (ate == null || dia.compareTo(diaNoBanco(ate)) < 0);
}

String diaNoBanco(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Quanto a linha mexe em saldo de conta: a regra de `account_balances`. Só o
/// que está confirmado, e só o que tem conta.
double efeitoEmConta(Linha? l) {
  if (l == null ||
      l['account_id'] == null ||
      l['confirmation_status'] != 'confirmed') {
    return 0;
  }
  final valor = ((l['amount'] as num?) ?? 0).toDouble();
  return switch (l['type']) {
    'income' => valor,
    'expense' => -valor,
    'transfer' => l['flow'] == 'in' ? valor : -valor,
    _ => 0,
  };
}

/// Quanto as [mudancas] movem o saldo. Com [conta], só o dela.
double deltaEmConta(Iterable<Mudanca> mudancas, {String? conta}) {
  double de(Linha? l) =>
      conta == null || l?['account_id'] == conta ? efeitoEmConta(l) : 0;
  return mudancas
      .expand((m) => m.linhas)
      .fold(0, (soma, l) => soma + de(l.depois) - de(l.antes));
}

// O que uma linha do extrato é: dinheiro que entrou, que saiu, ou que só mudou de
// lugar entre contas da mesma pessoa.
//
// É sugestão: a tela mostra e deixa trocar. O que não pode acontecer sem ninguém
// ver é o pagamento da fatura virar despesa, porque as compras já contaram.

import 'package:spendify/model/csv/texto_csv.dart';
import 'package:spendify/services/sms_parser_service.dart';

enum NaturezaCsv {
  despesa('Despesa'),
  receita('Receita'),
  transferencia('Transferência');

  const NaturezaCsv(this.rotulo);
  final String rotulo;
}

final _faturaDeCartao = [
  // "fatura CEMIG" é conta de luz; por isso a palavra sozinha não basta.
  RegExp(r'\bfatura\b.*\b(cartao|cartoes|credito|visa|master|mastercard|amex|'
      r'nubank|nu|inter|itau|itaucard|bradesco|santander|c6|caixa)\b'),
  RegExp(r'\b(cartao|cartoes|credito)\b.*\bfatura\b'),
  RegExp(r'\b(pagamento|pagto|pgto|pag|deb|debito)\b.*\bfatura$'),
  RegExp(r'\b(pagamento|pagto|pgto|pag|deb aut)( (de|do|da))? '
      r'(cartao|cartoes)( (de|do))?( (credito|cred))?\b'),
];

/// O pagamento da fatura do cartão, num extrato de conta.
bool ehPagamentoDeFatura(String descricao) {
  final t = normalizar(descricao);
  return !t.contains('compra') && _faturaDeCartao.any((r) => r.hasMatch(t));
}

final _entreContas = [
  RegExp(r'\b(resgate|resg|aplicacao|aplic|apl)\b.*\b(rdb|cdb|lci|lca|'
      r'poupanca|poup|fundo|fundos|caixinha|cofrinho|porquinho|automatica|'
      r'automatico|aut|investimento|investimentos|tesouro|renda fixa)\b'),
  RegExp(r'^(resgate|aplicacao)$'),
  RegExp(r'\b(transferencia|transf|transfer|pix|ted|doc)\b.*\b(entre contas|'
      r'poupanca|mesma titularidade|mesmo titular|contas? proprias?)\b'),
  RegExp(r'\b(entre contas|mesma titularidade|mesmo titular)\b'),
  RegExp(r'^dinheiro (guardado|retirado|reservado|resgatado)\b'),
];

/// Dinheiro que mudou de lugar sem deixar de ser da pessoa.
bool ehEntreContas(String descricao) {
  final t = normalizar(descricao);
  return _entreContas.any((r) => r.hasMatch(t));
}

final _estornada = RegExp(r'\bestornad[oa]s?\b');
final _naoFoi = RegExp(r'\bfalhou\b|\bfalha (na|no)\b|'
    r'\bnao (foi |foram )?(efetuad|realizad|efetivad|completad)');

/// Saiu no extrato, mas não valeu: recusado, falhou, não efetuado, estornado.
/// Dinheiro que voltou (valor positivo) é entrada de verdade.
bool naoAconteceu(String linha, double valor) =>
    SmsParserService.compraNaoAconteceu(linha) ||
    _naoFoi.hasMatch(normalizar(linha)) ||
    valor < 0 && _estornada.hasMatch(normalizar(linha));

final _saldo = RegExp(r'^(saldos?|s a l d o)( (anterior|do dia|em conta|em|'
    r'final|inicial|total|atual|parcial|disponivel|bloqueado|dia)\b.*)?$');
final _total = RegExp(r'^(sub)?tota(l|is)( (geral|do periodo|de entradas|'
    r'de saidas|de creditos|de debitos|entradas|saidas))?$');

/// Linha de saldo ou de soma, que alguns bancos põem no meio dos lançamentos.
bool ehSaldoOuTotal(String celula) {
  final t = normalizar(celula);
  return _saldo.hasMatch(t) || _total.hasMatch(t);
}

/// As mesmas regras do SMS, da mais longa para a mais curta: "mercado livre"
/// antes de "mercado". O espaço na frente evita achar "raia" dentro de "praia".
final _estabelecimentos = [
  for (final e in SmsParserService.categoriasPorEstabelecimento.entries)
    (' ${normalizar(e.key)}', e.value),
]..sort((a, b) => b.$1.length.compareTo(a.$1.length));

/// A categoria que o nome do lugar sugere, ou nula.
String? categoriaPeloNome(String descricao) {
  final t = ' ${normalizar(descricao)} ';
  for (final (chave, categoria) in _estabelecimentos) {
    if (t.contains(chave)) return categoria == 'Outros' ? null : categoria;
  }
  return null;
}

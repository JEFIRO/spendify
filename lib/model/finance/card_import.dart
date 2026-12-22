// O cartão de um lançamento que chegou por SMS, planilha ou ditado.
//
// Três enganos que estas funções existem para evitar: a compra no débito, que
// cita o mesmo cartão mas já saiu da conta; o pagamento da fatura, que não é
// uma compra; e o sinal da planilha, que cada banco escreve do seu jeito.

import 'package:spendify/model/finance/card_invoice.dart';
import 'package:spendify/model/finance_models.dart';

final _debito = RegExp(r'd[eé]bito', caseSensitive: false);
final _credito = RegExp(r'cr[eé]dito', caseSensitive: false);
final _fatura = RegExp(r'fatura', caseSensitive: false);
final _cartao = RegExp(r'cart[aã]o', caseSensitive: false);
final _compra = RegExp(r'compra', caseSensitive: false);
final _estorno = RegExp(r'estorn|reembols|devolu', caseSensitive: false);
final _pagamento = RegExp(r'\b(pagamento|pagto|pgto)\b', caseSensitive: false);

/// Fala da fatura do cartão (fechou, venceu, foi paga), e não de uma compra.
bool ehAvisoDeFatura(String texto) =>
    _fatura.hasMatch(texto) &&
    _cartao.hasMatch(texto) &&
    !_compra.hasMatch(texto) &&
    !_estorno.hasMatch(texto);

bool _noDebito(String texto) =>
    _debito.hasMatch(texto) && !_credito.hasMatch(texto);

/// O cartão citado pelo final numa compra no crédito.
CardModel? cartaoDaCompra(String texto, Iterable<CardModel> cartoes) =>
    _noDebito(texto) || ehAvisoDeFatura(texto)
        ? null
        : cartaoPeloFinal(texto, cartoes);

/// O cartão de um SMS: o que a mensagem cita ou, na falta, o [escolhido] na
/// tela. Dinheiro que entrou só cai no cartão quando é estorno.
CardModel? cartaoDoSms(
  String texto, {
  required bool despesa,
  required Iterable<CardModel> cartoes,
  CardModel? escolhido,
}) {
  if (!despesa && !_estorno.hasMatch(texto)) return null;
  if (_noDebito(texto) || ehAvisoDeFatura(texto)) return null;
  return cartaoPeloFinal(texto, cartoes) ?? escolhido;
}

/// O ditado sem o trecho do cartão, para "final 1234" não ser lido como valor.
String semFinalDoCartao(String texto) {
  final digitos = finalDoCartao(texto);
  return digitos == null
      ? texto
      : texto.replaceFirst(
          RegExp('(?:final|terminad[oa] em)?\\s*$digitos',
              caseSensitive: false),
          ' ');
}

enum LinhaDaFatura { compra, estorno, pagamento }

/// Se nesta planilha de cartão as compras vêm com sinal positivo. Compra é
/// sempre a maioria das linhas de uma fatura.
bool comprasVemPositivas(Iterable<double> valores) =>
    valores.where((v) => v > 0).length * 2 >= valores.length;

/// O que é uma linha da planilha de um cartão. O pagamento fica de fora da
/// importação: ele se registra em "Pagar fatura", saindo de uma conta.
LinhaDaFatura linhaDaFatura(
  double valor,
  String descricao, {
  required bool comprasPositivas,
}) {
  if ((valor > 0) == comprasPositivas) return LinhaDaFatura.compra;
  return _pagamento.hasMatch(descricao)
      ? LinhaDaFatura.pagamento
      : LinhaDaFatura.estorno;
}

// O que uma frase ditada preenche no formulário de lançamento.
//
// O ditado só sugere: quem confere e salva é a pessoa, no mesmo formulário de
// sempre. O que o app não entendeu fica vazio, em vez de inventado.

import 'package:spendify/model/finance/card_import.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/services/voice_parser_service.dart';
import 'package:spendify/view/shared/icon_catalog.dart';

class Ditado {
  Ditado(this.frase)
      : _lido = VoiceParserService.parse(semFinalDoCartao(frase));

  final String frase;
  final VoiceParseResult _lido;

  TransactionType get tipo =>
      _lido.type == 'income' ? TransactionType.income : TransactionType.expense;

  double? get valor => _lido.amount;
  String? get descricao => _lido.description;

  /// O cartão citado pelo final, quando a frase fala de uma compra no crédito.
  CardModel? cartao(Iterable<CardModel> cartoes) =>
      cartaoDaCompra(frase, cartoes);

  /// A categoria entre as que a pessoa tem: a que o app reconheceu ou, na
  /// falta, a que ela disse pelo nome. Nula quando nenhuma das duas existe.
  Categoria? categoria(List<Categoria> lista) {
    final sugerida = _lido.category;
    if (sugerida != null) {
      for (final c in lista) {
        if (semAcento(c.nome) == semAcento(sugerida)) return c;
      }
    }
    final dita = semAcento(frase);
    for (final c in lista) {
      if (c.ehOutros || c.nome.trim().isEmpty) continue;
      final nome = RegExp.escape(semAcento(c.nome.trim()));
      if (RegExp('\\b$nome\\b').hasMatch(dita)) return c;
    }
    return null;
  }
}

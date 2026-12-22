// A conta fora do módulo Contas.
//
// Lançamento, menus de "sai de qual conta" e a lista antiga trabalham com
// `AccountModel`. Estas duas peças dão a eles o mesmo retrato que a conta tem
// no módulo, para ela não ser uma figura aqui e outra ali.

import 'package:flutter/material.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';

class SeloDaConta extends StatelessWidget {
  final AccountModel conta;
  final double tamanho;
  final bool quadrado;

  const SeloDaConta({
    super.key,
    required this.conta,
    this.tamanho = 36,
    this.quadrado = false,
  });

  @override
  Widget build(BuildContext context) => AvatarDaInstituicao(
        nome: conta.name,
        imagemId: conta.imageId,
        imagemPath: conta.imagePath,
        corDeFundo: AccountCategory.corDeHex(conta.categoryColor) ??
            AccountCategory.doKind(conta.kind).cor,
        tamanho: tamanho,
        quadrado: quadrado,
      );
}

/// Item de menu suspenso: o selo e o nome. [texto] troca o nome por algo
/// maior ("Nubank · R$ 10,00"). O menu precisa de `isExpanded: true` para o
/// nome comprido encolher em vez de estourar a linha.
class RotuloDaConta extends StatelessWidget {
  final AccountModel conta;
  final String? texto;

  const RotuloDaConta({super.key, required this.conta, this.texto});

  @override
  Widget build(BuildContext context) => Row(
        children: [
          ExcludeSemantics(child: SeloDaConta(conta: conta, tamanho: 24)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto ?? conta.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
}

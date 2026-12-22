// O cartão desenhado: pequeno na lista, grande nos detalhes, o mesmo widget.
//
// A cor é a única do módulo que não vem do tema, porque é escolha do cliente.
// Por isso o texto em cima dela é medido, e não decidido no olho.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:spendify/model/finance/account.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/view/accounts/accounts_tokens.dart';
import 'package:spendify/view/accounts/bank_catalog.dart';

/// As cores que o formulário oferece: tons de cartão de verdade, mais fundos
/// que os das categorias. "Ajustar o tom" cobre o resto.
const paletaDeCartoes = <Color>[
  Color(0xFF6D28D9),
  Color(0xFF8B1FA9),
  Color(0xFFB4235A),
  Color(0xFFC62828),
  Color(0xFFE65100),
  Color(0xFFF9A825),
  Color(0xFF2E7D32),
  Color(0xFF00796B),
  Color(0xFF0277BD),
  Color(0xFF1A3E8C),
  Color(0xFF5D4037),
  Color(0xFF455A64),
  Color(0xFF1F1F23),
  Color(0xFFB9BDC4),
];

/// Razão de contraste da WCAG entre duas cores opacas.
double contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Branco sempre que ele lê (4,5:1), senão preto: quando o branco não chega lá,
/// o preto passa com folga.
Color textoSobre(Color fundo) =>
    contraste(Colors.white, fundo) >= 4.5 ? Colors.white : Colors.black;

/// A mesma cor, empurrada só o quanto precisar para ser lida sobre [fundo]. O
/// âmbar, o verde e o coral do tema não têm contraste de texto no branco.
Color tintaLegivel(Color cor, Color fundo, {double minimo = 4.5}) {
  final alvo = textoSobre(fundo);
  for (var i = 0; i <= 20; i++) {
    final c = Color.lerp(cor, alvo, i / 20)!;
    if (contraste(c, fundo) >= minimo) return c;
  }
  return alvo;
}

/// A cor do cartão, ou a primária do tema enquanto ninguém escolheu.
Color corDoCartao(CardModel c, ColorScheme cs) =>
    AccountCategory.corDeHex(c.colorHex) ?? cs.primary;

String hexDaCor(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

class CardVisual extends StatelessWidget {
  final CardModel cartao;

  /// Grande mostra nome e "Padrão"; pequeno, só logo e final.
  final bool grande;

  const CardVisual({super.key, required this.cartao, this.grande = false});

  static const double larguraMini = 76;
  static const double alturaMini = 50;

  @override
  Widget build(BuildContext context) {
    final cor = corDoCartao(cartao, Theme.of(context).colorScheme);
    final tinta = textoSobre(cor);
    // O gradiente anda para longe da tinta: texto branco, ponta mais escura.
    // Assim o contraste medido na cor vale no cartão inteiro.
    final ponta = Color.lerp(
        cor, tinta == Colors.white ? Colors.black : Colors.white, 0.22)!;
    final digitos = cartao.last4;

    return Semantics(
      label: [
        'Cartão ${cartao.name}',
        if (digitos != null) 'final $digitos',
        if (cartao.isDefault) 'padrão',
      ].join(', '),
      child: ExcludeSemantics(
        // É um desenho: o texto dele escala com o cartão, não com a fonte do
        // sistema. Nome e final aparecem como texto normal fora daqui.
        child: MediaQuery.withNoTextScaling(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(grande ? 22 : 10),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [cor, ponta],
              ),
            ),
            child: grande ? _corpoGrande(tinta) : _corpoMini(tinta),
          ),
        ),
      ),
    );
  }

  Widget _corpoMini(Color tinta) => SizedBox(
        width: larguraMini,
        height: alturaMini,
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Logo(cartao: cartao, tinta: tinta, tamanho: 18),
              if (cartao.last4 != null) _Final(cartao.last4!, tinta, 10.5),
            ],
          ),
        ),
      );

  Widget _corpoGrande(Color tinta) => SizedBox(
        width: double.infinity,
        height: 184,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Logo(cartao: cartao, tinta: tinta, tamanho: 44),
                  const Spacer(),
                  if (cartao.isDefault)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        // Contorno, não preenchimento: um fundo translúcido
                        // baixaria o contraste do texto em cima dele.
                        border: Border.all(color: tinta),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text('Padrão',
                          style: ContasTokens.rotuloPequeno(tinta)
                              .copyWith(fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                cartao.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ContasTokens.nomeDaConta(tinta).copyWith(fontSize: 20),
              ),
              if (cartao.last4 != null) ...[
                const SizedBox(height: 6),
                _Final(cartao.last4!, tinta, 15),
              ],
            ],
          ),
        ),
      );
}

class _Final extends StatelessWidget {
  final String digitos;
  final Color cor;
  final double tamanho;
  const _Final(this.digitos, this.cor, this.tamanho);

  @override
  Widget build(BuildContext context) => Text(
        '•••• $digitos',
        maxLines: 1,
        style: ContasTokens.valorPequeno(cor)
            .copyWith(fontSize: tamanho, letterSpacing: 0.4),
      );
}

class _Logo extends StatelessWidget {
  final CardModel cartao;
  final Color tinta;
  final double tamanho;
  const _Logo(
      {required this.cartao, required this.tinta, required this.tamanho});

  @override
  Widget build(BuildContext context) {
    final temImagem = (cartao.imagePath ?? '').isNotEmpty ||
        BankCatalog.porId(cartao.imageId) != null ||
        BankCatalog.porNome(cartao.name) != null;
    // Sem banco reconhecido, um ícone na tinta do cartão: as iniciais num
    // disco de outra cor brigariam com a cor que o cliente escolheu.
    if (!temImagem) {
      return Icon(PhosphorIconsLight.creditCard, size: tamanho, color: tinta);
    }
    return AvatarDaInstituicao(
      nome: cartao.name,
      imagemId: cartao.imageId,
      imagemPath: cartao.imagePath,
      tamanho: tamanho,
      quadrado: true,
    );
  }
}

/// Item de menu suspenso, par do `RotuloDaConta`: a cor do cartão, o nome e o
/// final. O menu precisa de `isExpanded: true`.
class RotuloDoCartao extends StatelessWidget {
  final CardModel cartao;
  const RotuloDoCartao({super.key, required this.cartao});

  @override
  Widget build(BuildContext context) {
    final cor = corDoCartao(cartao, Theme.of(context).colorScheme);
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: cor,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(PhosphorIconsLight.creditCard,
              size: 16, color: textoSobre(cor)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            cartao.last4 == null
                ? cartao.name
                : '${cartao.name}, final ${cartao.last4}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

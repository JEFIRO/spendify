// Um total que conta até o novo valor em vez de pular.
//
// Serve às quantias que mudam com a tela aberta: efetivar, lançar ou trocar de
// mês. Na primeira vez mostra direto, sem contar do zero.

import 'package:flutter/material.dart';

class ValorContado extends StatelessWidget {
  final double valor;
  final Widget Function(double) construir;

  const ValorContado({super.key, required this.valor, required this.construir});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: valor),
        // "Remover animações" do sistema vale aqui também.
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => construir(v),
      );
}

/// A quantia escrita em [texto] ("-R$ 1.234,56"); nulo quando ele não mostra
/// número, como nos valores escondidos.
double? quantiaDe(String texto) {
  final digitos = texto.replaceAll(RegExp(r'\D'), '');
  if (digitos.isEmpty) return null;
  final valor = int.parse(digitos) / 100;
  return texto.contains('-') ? -valor : valor;
}

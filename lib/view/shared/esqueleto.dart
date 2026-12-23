// O carregando das telas: a silhueta do que vai chegar, em vez de um círculo
// girando no vazio.

import 'package:flutter/material.dart';
import 'package:spendify/view/home/components/resumo_card.dart';

/// Um bloco para o resumo do topo e uma barra por linha, no tamanho das de
/// verdade.
///
/// Só aparece depois de um instante: com a resposta guardada o conteúdo chega
/// antes, e um esqueleto no meio seria uma piscada.
class Esqueleto extends StatelessWidget {
  final double bloco;
  final int linhas;
  final double altura;

  /// Para as telas que são escuras nos dois temas.
  final bool escuro;

  final EdgeInsets? _margem;

  /// No meio de uma tela que já tem conteúdo.
  const Esqueleto({
    super.key,
    this.bloco = 0,
    this.linhas = 6,
    this.altura = 72,
    this.escuro = false,
  }) : _margem = null;

  /// No lugar do corpo inteiro. O que não couber fica para fora.
  const Esqueleto.tela({
    super.key,
    this.bloco = 0,
    this.linhas = 6,
    this.altura = 72,
    this.escuro = false,
    EdgeInsets margem = const EdgeInsets.fromLTRB(20, 8, 20, 0),
  }) : _margem = margem;

  @override
  Widget build(BuildContext context) {
    final silhueta = EsqueletoDoCard(
      linhas: linhas,
      alturaDaLinha: altura,
      alturaDoBloco: bloco,
      escuro: escuro,
    );
    return Semantics(
      label: 'Carregando',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 230),
        // Os primeiros 80 ms são a espera.
        curve: const Interval(80 / 230, 1, curve: Curves.easeOut),
        builder: (_, v, filho) => Opacity(opacity: v, child: filho),
        child: _margem == null
            ? silhueta
            : ListView(
                padding: _margem,
                physics: const NeverScrollableScrollPhysics(),
                children: [silhueta],
              ),
      ),
    );
  }
}

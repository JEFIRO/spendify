// O botão "voltar ao topo" da tela inicial.
//
// Ele aparece depois de uma tela de rolagem e some ao voltar ao topo — some de
// verdade, com `IgnorePointer`, para não ficar um alvo invisível por cima do
// conteúdo enquanto está transparente.
//
// A rolagem vem de um `GlobalKey` no primeiro sliver, não de um
// ScrollController: a home não tem um. Ela usa notificação de rolagem porque o
// controller quebra (`_positions.length == 1`) no instante em que a gaveta
// reconstrói o corpo e duas posições existem ao mesmo tempo — o comentário
// está em home_screen.dart, e este botão segue a mesma decisão.

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

class BotaoVoltarAoTopo extends StatelessWidget {
  /// Quantos pixels a lista já rolou. Vem do mesmo ValueNotifier que encolhe
  /// o cabeçalho, de graça.
  final ValueListenable<double> deslocamento;

  /// A âncora do topo da lista.
  final GlobalKey chaveDoTopo;

  /// Distância do fundo. A home passa o bastante para o botão ficar ACIMA do
  /// FAB "+", nunca em cima dele.
  final double recuoDeBaixo;

  const BotaoVoltarAoTopo({
    super.key,
    required this.deslocamento,
    required this.chaveDoTopo,
    required this.recuoDeBaixo,
  });

  static const double tamanho = 48;

  Future<void> _subir() async {
    final ctx = chaveDoTopo.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Uma tela de rolagem: abaixo disso o botão não teria nada a encurtar.
    final limite = MediaQuery.of(context).size.height;

    return Positioned(
      right: 20,
      bottom: recuoDeBaixo,
      child: ValueListenableBuilder<double>(
        valueListenable: deslocamento,
        builder: (context, pixels, filho) {
          final visivel = pixels > limite;
          return IgnorePointer(
            ignoring: !visivel,
            child: AnimatedOpacity(
              opacity: visivel ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: AnimatedScale(
                scale: visivel ? 1 : 0.8,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: filho,
              ),
            ),
          );
        },
        // Nasce fora do builder: é sempre a mesma instância, e o Flutter pula
        // a subárvore a cada pixel de rolagem.
        child: Material(
          color: cs.surfaceContainerLow,
          shape: const CircleBorder(),
          // Sombra com deslocamento, não halo: o botão flutua sobre a lista.
          elevation: 3,
          shadowColor: Colors.black.withValues(alpha: 0.25),
          clipBehavior: Clip.antiAlias,
          child: Tooltip(
            message: 'Voltar ao topo',
            child: InkWell(
              onTap: _subir,
              child: SizedBox.square(
                dimension: tamanho,
                child: Icon(
                  Icons.keyboard_arrow_up,
                  size: 26,
                  color: cs.primary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// O intervalo em que o cliente parou de tocar na tela.
///
/// Conversar com o Android ocupa a mesma linha que desenha o app. O que ninguém
/// está esperando fica para quando a pessoa está lendo, e não no meio de um
/// toque.
abstract final class Folga {
  static DateTime? _ultimoToque;

  static const _passo = Duration(milliseconds: 500);

  static void _anotar(PointerEvent _) => _ultimoToque = DateTime.now();

  /// Espera [parado] sem nenhum toque. Fora da tela não há a quem atrapalhar.
  static Future<void> esperar(
      [Duration parado = const Duration(seconds: 10)]) async {
    if (_ultimoToque == null) {
      _ultimoToque = DateTime.now();
      GestureBinding.instance.pointerRouter.addGlobalRoute(_anotar);
    }
    // Sempre uma pausa: o toque que chegou durante a última conversa com o
    // Android só é entregue depois dela.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    while (_naTela) {
      final falta = parado - DateTime.now().difference(_ultimoToque!);
      if (falta <= Duration.zero) return;
      // Aos poucos, para notar logo quando a pessoa sai do app.
      await Future<void>.delayed(falta < _passo ? falta : _passo);
    }
  }

  static bool get _naTela =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
}

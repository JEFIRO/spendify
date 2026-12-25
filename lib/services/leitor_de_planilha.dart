// Lê a planilha fora da thread da tela.
//
// Cinco mil linhas levam mais que um quadro, e a animação de carregar pararia
// junto. O isolate também é o que permite cancelar de verdade: ele é encerrado.

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:spendify/model/csv/leitura_csv.dart';

class LeitorDePlanilha {
  /// Os testes de tela rodam com o relógio parado, onde um isolate não responde.
  @visibleForTesting
  static bool naMesmaThread = false;

  Isolate? _isolate;
  ReceivePort? _porta;
  Completer<LeituraCsv?>? _espera;

  /// Nulo quando foi cancelada, por [cancelar] ou por outra leitura.
  Future<LeituraCsv?> ler(PedidoCsv pedido,
      {void Function(double)? progresso}) async {
    cancelar();
    if (naMesmaThread) return lerPlanilha(pedido);

    final espera = _espera = Completer<LeituraCsv?>();
    final porta = _porta = ReceivePort();
    porta.listen((m) {
      if (espera.isCompleted) return;
      switch (m) {
        case final double parte:
          progresso?.call(parte);
        case final LeituraCsv pronta:
          espera.complete(pronta);
        case [final Object erro, ...]:
          espera.completeError(StateError('$erro'));
        default:
          espera.complete(null);
      }
      if (espera.isCompleted) porta.close();
    });
    final isolate = await Isolate.spawn(_correr, (porta.sendPort, pedido),
        onError: porta.sendPort, onExit: porta.sendPort);
    // Cancelada enquanto ele nascia.
    if (identical(_espera, espera)) {
      _isolate = isolate;
    } else {
      isolate.kill(priority: Isolate.immediate);
    }
    return espera.future;
  }

  void cancelar() {
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _porta?.close();
    _porta = null;
    final espera = _espera;
    _espera = null;
    if (espera != null && !espera.isCompleted) espera.complete(null);
  }

  static void _correr((SendPort, PedidoCsv) entrada) {
    final (porta, pedido) = entrada;
    // `exit` entrega o resultado sem copiar.
    Isolate.exit(porta, lerPlanilha(pedido, progresso: porta.send));
  }
}

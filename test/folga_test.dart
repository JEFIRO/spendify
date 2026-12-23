import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/services/folga.dart';

void main() {
  testWidgets('espera a pessoa parar de tocar na tela', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));

    var veio = false;
    // O relógio da Folga é o de verdade: aqui vale a ordem, não a duração.
    await tester.runAsync(() async {
      final espera = Folga.esperar(const Duration(milliseconds: 300))
          .then((_) => veio = true);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.tapAt(const Offset(50, 50));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(veio, isFalse, reason: 'houve um toque há 200 ms');
      await espera;
      expect(veio, isTrue);
    });
  });

  testWidgets('fora da tela não segura nada', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await tester.runAsync(() => Folga.esperar(const Duration(minutes: 5))
        .timeout(const Duration(seconds: 2)));
  });
}

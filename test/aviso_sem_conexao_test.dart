// O aviso de "sem conexão" não pode impedir de salvar.
//
// Ele ficava no topo enquanto durasse a queda, em cima de Salvar e do fechar.
// Sem internet é justamente quando a pessoa precisa dos dois.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/services/connectivity_service.dart';

import 'apoio/letra_de_verdade.dart';

/// Fora do ar, sem perguntar ao aparelho.
class _ForaDoAr extends ConnectivityService {
  @override
  // ignore: must_call_super
  void onInit() => isOnline.value = false;
}

void main() {
  setUpAll(carregarLetraDeVerdade);
  tearDown(() async => Get.deleteAll(force: true));

  Future<List<String>> abrir(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.padding = const FakeViewPadding(top: 72);
    addTearDown(tester.view.reset);
    Get.put<ConnectivityService>(_ForaDoAr());

    final tocados = <String>[];
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: Scaffold(
        appBar: AppBar(
          leading: CloseButton(onPressed: () => tocados.add('Fechar')),
          title: const Text('Nova Despesa'),
          actions: [
            TextButton(
              onPressed: () => tocados.add('Salvar'),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    ));
    expect(ConnectivityService.requireInternet(), isFalse);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Sem conexão com a internet'), findsOneWidget);
    return tocados;
  }

  testWidgets('sai sozinho com a queda durando, e libera Salvar e o fechar',
      (tester) async {
    final tocados = await abrir(tester);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Sem conexão com a internet'), findsNothing);

    await tester.tap(find.text('Salvar'));
    await tester.tap(find.byType(CloseButton));
    expect(tocados, ['Salvar', 'Fechar']);
  });
}

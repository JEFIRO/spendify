// BUG-28: a política dizia que o áudio era transcrito "no próprio aparelho" e
// que nada era enviado. O app usa o serviço de voz do celular sem exigir o modo
// local, e esse serviço pode mandar o áudio para a internet.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spendify/controller/privacy_controller.dart';
import 'package:spendify/view/profile/politica_privacidade.dart';

void main() {
  testWidgets('a política diz que o áudio pode sair do aparelho',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 3000);
    addTearDown(tester.view.reset);
    await tester
        .pumpWidget(const MaterialApp(home: PoliticaPrivacidadeScreen()));

    expect(find.textContaining('pode enviar o áudio pela internet'),
        findsOneWidget);
    expect(find.textContaining('no próprio aparelho'), findsNothing);
    expect(find.textContaining('nem por nós'), findsNothing);
    expect(find.text('Versão $versaoDosTextos'), findsOneWidget);
    expect(find.textContaining('termo de participação'), findsOneWidget);
    expect(find.textContaining('por 90 dias'), findsOneWidget);
    // Texto novo, versão nova: a antiga é a que diz o contrário.
    expect(versaoDosTextos, isNot('2026-12-1'));
  });

  test('o aceite diz o mesmo que a política, nas duas telas que o pedem', () {
    expect(textoDoAceiteDeAudio, contains('pode enviar o áudio pela internet'));
    for (final tela in [
      'lib/view/profile/privacy_screen.dart',
      'lib/view/wallet/aceite_de_audio.dart',
    ]) {
      final fonte = File(tela).readAsStringSync();
      expect(fonte, contains('textoDoAceiteDeAudio'), reason: tela);
      expect(fonte, isNot(contains('Nada é enviado')), reason: tela);
    }
  });
}

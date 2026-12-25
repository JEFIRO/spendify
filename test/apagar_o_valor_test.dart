// Apagar o valor tira o último número; não põe outro.
//
// O campo invisível que recebe as teclas guardava tudo o que já foi digitado,
// e a tecla de apagar era lida como "o último número de novo": o valor crescia.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late BancoDeMentira banco;

  setUpAll(() async {
    await carregarLetraDeVerdade();
    await iniciarSupabase((r) => banco.responder(r));
  });

  setUp(() => banco = BancoDeMentira());
  tearDown(() async => Get.deleteAll(force: true));

  final campo = find.byWidgetPredicate(
      (w) => w is TextField && w.keyboardType == TextInputType.number);

  Future<EntryFormController> abrir(
      WidgetTester tester, TransactionType tipo) async {
    tester.view.devicePixelRatio = 1.6;
    tester.view.physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: NewEntryScreen(tipo: tipo),
    ));
    await tester.pumpAndSettle();
    await tester.showKeyboard(campo);
    return Get.find<EntryFormController>(tag: tipo.name);
  }

  String noCampo(WidgetTester tester) =>
      tester.widget<TextField>(campo).controller?.text ??
      tester
          .widget<EditableText>(
              find.descendant(of: campo, matching: find.byType(EditableText)))
          .controller
          .text;

  /// O que o teclado do celular manda: o texto do campo com uma tecla a mais.
  Future<void> teclar(WidgetTester tester, String teclas) async {
    for (final t in teclas.split('')) {
      tester.testTextInput.enterText(noCampo(tester) + t);
      await tester.pump();
    }
  }

  Future<void> apagar(WidgetTester tester) async {
    final atual = noCampo(tester);
    if (atual.isEmpty) return;
    tester.testTextInput.enterText(atual.substring(0, atual.length - 1));
    await tester.pump();
  }

  for (final tipo in [TransactionType.income, TransactionType.expense]) {
    testWidgets('${tipo.name}: apaga número por número até zerar',
        (tester) async {
      final f = await abrir(tester, tipo);
      await teclar(tester, '1234');
      expect(f.centavos.value, 1234);

      final vistos = <int>[];
      for (var i = 0; i < 5; i++) {
        await apagar(tester);
        vistos.add(f.centavos.value);
      }
      expect(vistos, [123, 12, 1, 0, 0]);

      await teclar(tester, '90');
      expect(f.centavos.value, 90, reason: 'recomeça do zero');
    });
  }

  testWidgets('o valor que veio de fora também dá para apagar',
      (tester) async {
    final f = await abrir(tester, TransactionType.expense);
    // A calculadora, o ditado e a edição escrevem direto no formulário.
    f.definirValor(50);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await apagar(tester);
    expect(f.centavos.value, 500);
    await teclar(tester, '7');
    expect(f.centavos.value, 5007);
  });

  testWidgets('há um teto, e dá para apagar a partir dele', (tester) async {
    final f = await abrir(tester, TransactionType.expense);
    await teclar(tester, '999999999999');
    expect(f.centavos.value, 9999999999);
    await apagar(tester);
    expect(f.centavos.value, 999999999);
  });
}

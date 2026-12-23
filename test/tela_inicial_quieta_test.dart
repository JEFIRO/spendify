// A tela inicial fica por baixo de quase tudo no app. Abrir algo por cima dela,
// e voltar, não pode custar o desenho dela de novo.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/goals_controller/goals_controller.dart';
import 'package:spendify/controller/onboarding/onboarding_controller.dart';
import 'package:spendify/controller/savings_controller/savings_controller.dart';
import 'package:spendify/controller/walkthrough_controller.dart';
import 'package:spendify/main.dart';
import 'package:spendify/widgets/app_shell_keys.dart';
import 'package:spendify/services/mudancas.dart';
import 'package:spendify/view/home/home_screen.dart';
import 'package:spendify/view/onboarding/onboarding_screen.dart';

import 'apoio/banco_de_mentira.dart';
import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

void main() {
  late BancoDeMentira banco;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
    await carregarLetraDeVerdade();
    await iniciarSupabase((r) => banco.responder(r));
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Mudancas.instancia.limpar();
    banco = BancoDeMentira()..comSaldos();
  });

  tearDown(() async {
    debugOnRebuildDirtyWidget = null;
    Get.deleteAll(force: true);
  });

  void tela(WidgetTester tester) {
    tester.view.devicePixelRatio = 1.6; // o do A11
    tester.view.physicalSize = const Size(720, 1560);
    addTearDown(tester.view.reset);
  }

  testWidgets('abrir uma tela, uma folha e um diálogo não refaz a inicial',
      (tester) async {
    tela(tester);
    final chave = GlobalKey<NavigatorState>();
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      scaffoldMessengerKey: scaffoldMessengerKey,
      navigatorKey: chave,
      navigatorObservers: [observadorDeRotas],
      home: const SizedBox(),
    ));
    Get.put(GoalsController(), permanent: true);
    Get.put(SavingsController(), permanent: true);
    Get.put(WalkthroughController(), permanent: true);
    chave.currentState!.pushReplacement(MaterialPageRoute(
        builder: (_) => ShowCaseWidget(builder: (_) => const HomeScreen())));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HomeScreen)), const Size(450, 975));

    // O que o próprio Flutter refaz ao cobrir uma rota, e o widget vazio que
    // escuta a volta.
    const doFlutter = {
      'Hero',
      'TickerMode',
      '_EffectiveTickerMode',
      'KeyedSubtree',
      'Focus',
      '_FocusInheritedScope',
      '_AoVoltar',
    };
    final refeitos = <String>[];
    final inicial = tester.element(find.byType(HomeScreen));
    debugOnRebuildDirtyWidget = (e, _) {
      var dentro = e == inicial;
      e.visitAncestorElements((pai) {
        dentro = dentro || pai == inicial;
        return !dentro;
      });
      if (dentro) refeitos.add('${e.widget.runtimeType}');
    };

    final contexto = tester.element(find.byType(Scaffold).first);
    for (final abrir in [
      () => chave.currentState!.push(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('x')))),
      () => showModalBottomSheet<void>(
          context: contexto, builder: (_) => const Text('x')),
      () => showDialog<void>(
          context: contexto, builder: (_) => const AlertDialog()),
    ]) {
      refeitos.clear();
      abrir();
      await tester.pumpAndSettle();
      expect(refeitos.toSet().difference(doFlutter), isEmpty);

      banco.pedidos.clear();
      chave.currentState!.pop();
      await tester.pumpAndSettle();
      expect(refeitos, isNot(contains('HomeScreen')));
    }

    debugOnRebuildDirtyWidget = null;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('o limite de gastos do primeiro acesso aparece e responde',
      (tester) async {
    tela(tester);
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.darkTheme(),
      home: const OnboardingScreen(),
    ));
    final c = Get.find<OnboardingController>();
    c.currentStep.value = 1;
    c.pageController.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.textContaining('20,000'));
    await tester.pumpAndSettle();
    expect(c.budgetController.text, '20,000');
    expect(find.text('20,000'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}

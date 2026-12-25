// A gaveta era #121212 num app claro.
//
// O fundo preto, o texto branco e os divisores em branco translúcido estavam
// escritos à mão dentro do widget: o tema do app não tinha voz nenhuma ali.
// Aqui se prova que toda cor da gaveta sai do `colorScheme` — e que o par
// texto/fundo passa no AA, inclusive o do item selecionado e o do selo.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:spendify/config/app_color.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/pending_controller.dart';
import 'package:spendify/widgets/app_drawer.dart';
import 'package:spendify/widgets/app_navigation.dart';

/// Pendentes sem Supabase: o `onInit` de verdade sai buscando no banco.
/// `quantidade` continua lendo a lista observável para o `Obx` ter o que
/// escutar.
class _PendentesFalsas extends PendingController {
  _PendentesFalsas(this.extras);

  final int extras;

  @override
  int get quantidade => pendentes.length + extras;

  // Sem `super.onInit()` de proposito: o do PendingController sai buscando
  // pendente no Supabase, que num teste de widget nao existe.
  // ignore: must_call_super
  @override
  void onInit() {}
}

double _contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final claro = la > lb ? la : lb;
  final escuro = la > lb ? lb : la;
  return (claro + 0.05) / (escuro + 0.05);
}

Future<void> _montarGaveta(
  WidgetTester tester, {
  int pendentes = 0,
  ThemeData? tema,
}) async {
  Get.put<PendingController>(_PendentesFalsas(pendentes));
  await tester.pumpWidget(
    MaterialApp(
      theme: tema ?? AppTheme.lightTheme(),
      home: const Scaffold(drawer: AppDrawer(), body: SizedBox.shrink()),
    ),
  );
  await tester.dragFrom(const Offset(2, 300), const Offset(320, 0));
  await tester.pumpAndSettle();
}

Color? _corDoItem(WidgetTester tester, String rotulo) {
  final material = tester.widget<Material>(
    find
        .ancestor(of: find.text(rotulo), matching: find.byType(Material))
        .first,
  );
  return material.color;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  setUp(() => destinoAtual.value = null);

  tearDown(() {
    Get.reset();
    destinoAtual.value = null;
  });

  testWidgets('no tema claro, a gaveta é clara e nada é cor fixa escura',
      (tester) async {
    await _montarGaveta(tester);

    final cores = AppTheme.lightTheme().colorScheme;
    final gaveta = tester.widget<Drawer>(find.byType(Drawer));

    expect(gaveta.backgroundColor, cores.surface);
    expect(gaveta.backgroundColor, isNot(const Color(0xFF121212)));
    expect(gaveta.surfaceTintColor, Colors.transparent);

    // Os traços entre os grupos. A lista é preguiçosa: numa janela de teste
    // só os de cima estão montados, e basta — o que se checa é a cor.
    final divisores = tester.widgetList<Divider>(find.byType(Divider));
    expect(divisores, isNotEmpty);
    for (final d in divisores) {
      expect(d.color, cores.outlineVariant);
      expect(d.thickness, 1);
    }
  });

  testWidgets('o item da tela aberta fica em primaryContainer',
      (tester) async {
    await _montarGaveta(tester);
    final cores = AppTheme.lightTheme().colorScheme;

    // Sem destino empilhado, a tela aberta é o Início.
    expect(_corDoItem(tester, 'Início'), cores.primaryContainer);
    expect(tester.widget<Text>(find.text('Início')).style?.color,
        cores.onPrimaryContainer);
    expect(tester.widget<Text>(find.text('Início')).style?.fontWeight,
        FontWeight.w600);

    expect(_corDoItem(tester, 'Perfil'), Colors.transparent);
    expect(tester.widget<Text>(find.text('Perfil')).style?.color,
        cores.onSurface);
  });

  testWidgets('selecionado acompanha o destino empilhado', (tester) async {
    destinoAtual.value = DestinoApp.contas;
    await _montarGaveta(tester);
    final cores = AppTheme.lightTheme().colorScheme;

    await tester.scrollUntilVisible(
      find.text('Contas'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(_corDoItem(tester, 'Contas'), cores.primaryContainer);
    expect(tester.widget<Text>(find.text('Contas')).style?.color,
        cores.onPrimaryContainer);
  });

  testWidgets('o selo de pendentes só aparece quando há o que confirmar',
      (tester) async {
    // Alta o bastante para "A confirmar" caber sem rolar a gaveta.
    tester.view.physicalSize = const Size(2400, 3600);
    addTearDown(tester.view.reset);
    await _montarGaveta(tester);
    expect(find.text('Nada esperando'), findsNothing);
    expect(find.text('3'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    Get.reset();

    await _montarGaveta(tester, pendentes: 3);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('tela pequena com fonte grande: a lista rola até o fim',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Get.put<PendingController>(_PendentesFalsas(0));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(drawer: AppDrawer(), body: SizedBox.shrink()),
        ),
      ),
    );
    await tester.dragFrom(const Offset(2, 300), const Offset(320, 0));
    await tester.pumpAndSettle();

    expect(find.text('Início'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Meu plano'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Meu plano'), findsOneWidget);
  });

  test('os pares de texto e fundo da gaveta passam no AA', () {
    for (final tema in [AppTheme.lightTheme(), AppTheme.darkTheme()]) {
      final c = tema.colorScheme;
      expect(_contraste(c.onSurface, c.surface), greaterThanOrEqualTo(4.5));
      expect(_contraste(c.onSurfaceVariant, c.surface),
          greaterThanOrEqualTo(4.5));
      expect(_contraste(c.onPrimaryContainer, c.primaryContainer),
          greaterThanOrEqualTo(4.5));
      // O item selecionado continua legível se o fundo da gaveta vazar.
      expect(_contraste(c.onPrimaryContainer, c.surface),
          greaterThanOrEqualTo(4.5));
    }

    // O selo de pendentes: tinta escura sobre âmbar. Branco dava 2:1.
    expect(_contraste(AppColor.lightTextPrimary, AppColor.warning),
        greaterThanOrEqualTo(4.5));
  });
}

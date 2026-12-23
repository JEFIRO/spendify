// O que se digita tem de aparecer, no tema claro e no escuro.
//
// O tema do app pinta o fundo de todo campo. No claro ele é branco, e estas
// telas escrevem em branco: o nome da conta sumia em "Editando Conta". Aqui se
// mede o contraste entre a letra e o que está de fato atrás dela.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/accounts_month_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/accounts_repository.dart';
import 'package:spendify/view/accounts/account_form_screen.dart';
import 'package:spendify/view/accounts/accounts_screen.dart';
import 'package:spendify/view/accounts/image_picker_screen.dart';
import 'package:spendify/view/shared/icon_picker_dialog.dart';
import 'package:spendify/view/shared/new_category_sheet.dart';

class _Mes implements MonthlySource {
  @override
  DateTime get primeiroMes => DateTime(2020);
  @override
  DateTime get ultimoMes => DateTime(2035);
  @override
  Future<MesCarregado> carregar(DateTime mes) async =>
      const MesCarregado(transacoes: [], saldoInicial: 0);
}

class _SemContas implements AccountsRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

double _contraste(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final claro = la > lb ? la : lb;
  final escuro = la > lb ? lb : la;
  return (claro + 0.05) / (escuro + 0.05);
}

/// O fundo que o olho vê atrás da letra: o do campo, se ele pinta um; senão, o
/// da primeira superfície opaca acima dele.
Color _fundoDe(WidgetTester t, Finder campo) {
  final decoracao = t
      .widget<InputDecorator>(
          find.descendant(of: campo, matching: find.byType(InputDecorator)))
      .decoration;
  if (decoracao.filled ?? false) return decoracao.fillColor!;

  return t
      .widgetList<Material>(
          find.ancestor(of: campo, matching: find.byType(Material)))
      .map((m) => m.color)
      .whereType<Color>()
      .firstWhere((c) => c.a == 1);
}

void _esperarLegivel(WidgetTester t, String dica) {
  final campo = find.widgetWithText(TextField, dica);
  expect(campo, findsOneWidget, reason: 'campo "$dica"');

  final letra = t
      .widget<EditableText>(
          find.descendant(of: campo, matching: find.byType(EditableText)))
      .style
      .color!;
  final fundo = _fundoDe(t, campo);
  expect(_contraste(letra, fundo), greaterThanOrEqualTo(4.5),
      reason: 'campo "$dica": letra $letra sobre $fundo');
}

Future<void> _montar(WidgetTester t, ThemeData tema, Widget tela) async {
  // Alta o bastante para a lista do formulário construir todas as linhas.
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(GetMaterialApp(
    theme: tema,
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: tela,
  ));
  await t.pumpAndSettle();
}

Widget _botaoQue(void Function(BuildContext) abrir) => Scaffold(
      body: Builder(
        builder: (c) =>
            TextButton(onPressed: () => abrir(c), child: const Text('abrir')),
      ),
    );

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('pt_BR');
  });

  setUp(() {
    Get.put(SelectedMonthController(fonte: _Mes()));
    // Sem sessão, o controlador não busca nada.
    Get.put(AccountsMonthController(repo: _SemContas(), sessao: () => null));
  });

  tearDown(Get.reset);

  for (final (nome, tema) in [
    ('claro', AppTheme.lightTheme),
    ('escuro', AppTheme.darkTheme),
  ]) {
    group('no tema $nome, dá para ler o que se digita', () {
      testWidgets('no formulário da conta', (t) async {
        await _montar(t, tema(), const ContaFormScreen());
        _esperarLegivel(t, 'Nome');
        _esperarLegivel(t, 'Número da conta');
        _esperarLegivel(t, 'Dados adicionais');
      });

      testWidgets('na busca de contas', (t) async {
        await _montar(t, tema(), const ContasScreen());
        await t.tap(find.byTooltip('Buscar conta'));
        await t.pumpAndSettle();
        _esperarLegivel(t, 'Buscar conta');
      });

      testWidgets('na busca de imagem, em Contas e em Cartões', (t) async {
        for (final esquema in [null, tema().colorScheme]) {
          await _montar(
              t, tema(), ImagePickerScreen(key: UniqueKey(), esquema: esquema));
          await t.tap(find.byIcon(Icons.search));
          await t.pumpAndSettle();
          _esperarLegivel(t, 'Buscar instituição');
        }
      });

      testWidgets('na busca de ícones', (t) async {
        await _montar(
          t,
          tema(),
          _botaoQue((c) => escolherIcone(c,
              atual: 'car', destaque: const Color(0xFF8AB4F8))),
        );
        await t.tap(find.text('abrir'));
        await t.pumpAndSettle();
        _esperarLegivel(t, 'Pesquisar ícones');
      });

      testWidgets('no nome da nova categoria', (t) async {
        await _montar(
          t,
          tema(),
          _botaoQue((c) => criarCategoriaDeConta(c,
              destaque: const Color(0xFF8AB4F8), jaUsados: const [])),
        );
        await t.tap(find.text('abrir'));
        await t.pumpAndSettle();
        _esperarLegivel(t, 'Nome');
      });
    });
  }
}

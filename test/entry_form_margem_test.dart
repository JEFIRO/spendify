// As linhas do lançamento começam todas na mesma coluna.
//
// Categoria e Subcategoria são um componente compartilhado com a tela de
// Conta, que tem margem própria na lista. Aqui a margem é de cada linha, e sem
// ela o disco da categoria encostava na borda da tela.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/finance/accounts_controller.dart';
import 'package:spendify/controller/finance/cards_controller.dart';
import 'package:spendify/controller/monthly/selected_month_controller.dart';
import 'package:spendify/data/monthly_source.dart';
import 'package:spendify/data/repositories/cards_repository.dart';
import 'package:spendify/model/finance/category.dart';
import 'package:spendify/model/finance_models.dart';
import 'package:spendify/model/wallet/entry_form.dart';
import 'package:spendify/model/wallet/split.dart';
import 'package:spendify/view/wallet/new_entry_screen.dart';

class _Mes implements MonthlySource {
  @override
  DateTime get primeiroMes => DateTime(2020);
  @override
  DateTime get ultimoMes => DateTime(2035);
  @override
  Future<MesCarregado> carregar(DateTime mes) async =>
      const MesCarregado(transacoes: [], saldoInicial: 0);
}

class _SemCartoes implements CardsRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _outros = Categoria(
  id: 'o',
  nome: 'Outros',
  corValor: 0xFF90A4AE,
  tipo: TipoDeCategoria.receita,
);

/// O formulário sem a ida ao servidor.
class _Formulario extends EntryFormController {
  _Formulario() : super(TransactionType.income);

  @override
  Future<void> carregarCategorias() async {
    categorias.assignAll(const [_outros]);
    categoria.value = _outros;
  }
}

class _Contas extends AccountsController {
  @override
  Future<void> carregar() async => contas.assignAll(const [
        AccountModel(id: 'c1', userId: 'u', name: 'Conta de teste'),
      ]);
}

/// A letra do teste é um quadrado, bem mais larga que a de verdade, e acusaria
/// estouro onde não há. Sem rede, a Roboto responde pela fonte do app.
Future<void> _carregarRoboto() async {
  final arquivo = File('${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
  final bytes = ByteData.sublistView(arquivo.readAsBytesSync());
  for (final peso in ['regular', '300', '500', '600', '700', '800']) {
    await (FontLoader('PlusJakartaSans_$peso')..addFont(Future.value(bytes)))
        .load();
  }
}

Future<EntryFormController> _abrir(WidgetTester tester,
    {double largura = 360, double fonte = 1}) async {
  await tester.binding.setSurfaceSize(Size(largura, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  Get.put(SelectedMonthController(fonte: _Mes()));
  // Sem sessão os cartões não carregam, e a linha é só a da conta.
  Get.put(CardsController(repo: _SemCartoes(), sessao: () => null));
  Get.put<AccountsController>(_Contas());
  final f = Get.put<EntryFormController>(_Formulario(),
      tag: TransactionType.income.name);

  await tester.pumpWidget(GetMaterialApp(
    theme: AppTheme.darkTheme(),
    locale: const Locale('pt', 'BR'),
    supportedLocales: const [Locale('pt', 'BR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, filho) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(fonte)),
      child: filho!,
    ),
    home: const NewEntryScreen(tipo: TransactionType.income),
  ));
  await tester.pumpAndSettle();
  return f;
}

/// Diz qual widget estourou, e não só por quantos pixels.
void _semEstouro(WidgetTester tester) {
  final e = tester.takeException();
  expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : null);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('pt_BR', null);
    await _carregarRoboto();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() async => Get.deleteAll(force: true));

  double esquerda(WidgetTester t, Finder f) => t.getTopLeft(f).dx;

  testWidgets('categoria e subcategoria ficam na coluna da conta',
      (tester) async {
    await _abrir(tester);

    final coluna = esquerda(tester, find.text('Conta'));
    expect(coluna, 64);
    expect(esquerda(tester, find.text('Categoria')), coluna);
    expect(esquerda(tester, find.text('Subcategoria')), coluna);
    // O nome também: o de cima e o de baixo não podem dançar.
    final nome = esquerda(tester, find.text('Conta de teste'));
    expect(esquerda(tester, find.text('Outros').first), nome);

    // O "+" cai na coluna do botão que a linha da conta tem à direita.
    final maisX = tester.getCenter(find.byTooltip('Nova categoria')).dx;
    final anexoX = tester.getCenter(find.byTooltip('Anexar comprovante')).dx;
    expect(maisX, anexoX);
    _semEstouro(tester);
  });

  testWidgets('a divisão começa na coluna dos ícones', (tester) async {
    final f = await _abrir(tester);
    f.centavos.value = 123456;
    f.multicategoria.value = true;
    f.partes.assignAll(const [
      ParteDaDivisao(categoria: _outros, centavos: 100000),
      ParteDaDivisao(categoria: _outros, centavos: 2000),
    ]);
    await tester.pumpAndSettle();

    final icone = esquerda(tester, find.byIcon(PhosphorIconsLight.tag));
    expect(icone, 24);
    expect(esquerda(tester, find.text('Divisão por categorias')), icone);
    _semEstouro(tester);
  });

  for (final fonte in [1.0, 1.5]) {
    testWidgets('cabe em 320 com fonte $fonte', (tester) async {
      await _abrir(tester, largura: 320, fonte: fonte);
      _semEstouro(tester);
    });
  }
}

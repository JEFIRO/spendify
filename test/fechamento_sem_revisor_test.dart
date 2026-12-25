// Quem não tem profissional não fica preso no mês que encerrou, quem tem e não
// autorizou é convidado a autorizar, e o profissional reabre o que aprovou.
//
// Telas e controladores de verdade; o Supabase é de mentira e os dados são
// fictícios.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
// Só dá para dizer onde a fonte está por aqui.
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:http/http.dart' as http;
import 'package:spendify/config/app_theme.dart';
import 'package:spendify/controller/plan_controller.dart';
import 'package:spendify/controller/professional/professional_controller.dart';
import 'package:spendify/data/repositories/plan_repository.dart';
import 'package:spendify/model/month_report_model.dart';
import 'package:spendify/model/plano.dart';
import 'package:spendify/view/finance/closure_screen.dart';
import 'package:spendify/view/finance/report_screen.dart';
import 'package:spendify/view/professional/professional_home.dart';

import 'apoio/letra_de_verdade.dart';
import 'apoio/supabase_de_mentira.dart';

class _Planos extends PlanRepository {
  const _Planos();
  @override
  Future<Plano> meu({String? userId}) async => const Plano(
      codigo: 'complete',
      nome: 'Completo',
      limiteCsvMes: null,
      exporta: true,
      temProfissional: false);
}

final _pedidos = <http.Request>[];
var _vinculado = false;
var _autorizou = false;
var _estado = 'open';
Map<String, dynamic> _relatorio = {};

String get _mes {
  final h = DateTime.now();
  return '${h.year}-${h.month.toString().padLeft(2, '0')}-01';
}

Map<String, dynamic> get _fechamento => {
      'id': 'f1',
      'user_id': usuarioDeTeste,
      'month': _mes,
      'status': _estado,
    };

Future<http.Response> _banco(http.Request r) async {
  _pedidos.add(r);
  switch (r.url.pathSegments.last) {
    case 'month_closures' when r.method == 'PATCH':
      _estado = (jsonDecode(r.body) as Map)['status'] as String;
      return jsonDe(
          r, r.url.queryParameters.containsKey('select') ? {'id': 'f1'} : null);
    case 'month_closures':
      return jsonDe(r, [_fechamento]);
    case 'client_professional_links':
      return jsonDe(r, [
        if (_vinculado) {'id': 'v1', 'client_id': 'c1'}
      ]);
    case 'consents' when r.method != 'GET':
      _autorizou = true;
      return jsonDe(r, null, 201);
    case 'consents':
      return jsonDe(r, [
        if (_autorizou) {'id': 'a1'}
      ]);
    case 'month_report':
      return jsonDe(r, _relatorio);
  }
  return jsonDe(r, const []);
}

/// A folha do motivo usa a fonte do app, que tentaria baixar da internet.
void _fonteSemRede() {
  final roboto = ByteData.sublistView(File(
          '${Platform.environment['FLUTTER_ROOT']}'
          '/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf')
      .readAsBytesSync());
  final assets = Platform.environment['UNIT_TEST_ASSETS']!;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (m) async {
    final chave = Uri.decodeFull(utf8
        .decode(m!.buffer.asUint8List(m.offsetInBytes, m.lengthInBytes)));
    if (chave.startsWith('PlusJakartaSans-')) return roboto;
    final arquivo = File('$assets/$chave');
    return arquivo.existsSync()
        ? ByteData.sublistView(arquivo.readAsBytesSync())
        : null;
  });
  gf.assetManifest = _SoAJakarta();
}

class _SoAJakarta implements AssetManifest {
  @override
  List<String> listAssets() => [
        for (final peso in ['Regular', 'Medium', 'SemiBold', 'Bold'])
          'PlusJakartaSans-$peso.ttf',
      ];

  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}

/// Faz [acao] com o relógio de verdade, para a resposta do banco chegar.
Future<void> _comRede(WidgetTester tester, Future<void> Function() acao) async {
  await tester.runAsync(() async {
    await acao();
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// 360 pontos de largura é o aparelho mais estreito do piloto.
Future<void> _abrir(WidgetTester tester, Widget tela) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(720, 2000);
  addTearDown(tester.view.reset);
  await _comRede(tester, () => tester.pumpWidget(RepaintBoundary(
          key: _quadro,
          child: GetMaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.darkTheme(),
              home: tela))));
}

final _quadro = GlobalKey();

/// Para conferir a olho, em build/evidencias/telas_teste.
Future<void> _foto(WidgetTester tester, String nome) =>
    tester.runAsync(() async {
      final caixa =
          _quadro.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await caixa.toImage(pixelRatio: 2);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('build/evidencias/telas_teste/$nome.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    });

Future<void> _tocar(WidgetTester tester, Finder onde) =>
    _comRede(tester, () async {
      await tester.tap(onde);
      await tester.pump();
    });

Map<String, dynamic> _comNumeros({required bool liberado}) => {
      'liberado': liberado,
      'resumo_proprio': !liberado,
      'mes': _mes,
      'estado': liberado ? 'approved' : 'submitted',
      'resumo': {'entrou': 900, 'saiu': 50, 'margem': 850, 'saldo': 850},
      'recomendacoes': <Object>[],
      'aprovacao': null,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await carregarLetraDeVerdade();
    _fonteSemRede();
    await iniciarSupabase(_banco);
  });
  setUp(() {
    _pedidos.clear();
    _vinculado = _autorizou = false;
    _estado = 'open';
    _relatorio = {'liberado': false, 'mes': _mes, 'estado': 'open'};
    Get.put(PlanController(repo: const _Planos()), permanent: true);
  });
  tearDown(() => Get.deleteAll(force: true));

  testWidgets('sem profissional, a tela não promete revisão e deixa reabrir',
      (tester) async {
    _estado = 'submitted';
    await _abrir(tester, const ClosureScreen());

    expect(find.textContaining('seu profissional'), findsNothing);
    expect(find.text('Em revisão'), findsNothing);
    await _foto(tester, 'fechamento_sem_profissional');
    await _tocar(tester, find.text('Reabrir o mês'));

    expect(_estado, 'open');
    expect(find.text('Encerrar o mês'), findsOneWidget);
    expect(find.text('Reabrir o mês'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('vinculado sem aceite: pede a autorização e passa a revisar',
      (tester) async {
    _vinculado = true;
    await _abrir(tester, const ClosureScreen());

    expect(find.text('Falta você autorizar o acompanhamento'), findsOneWidget);
    await _foto(tester, 'fechamento_falta_autorizar');
    await _tocar(tester, find.text('Autorizar'));

    final aceite = _pedidos.firstWhere((r) =>
        r.url.pathSegments.last == 'consents' && r.method != 'GET');
    expect(aceite.body, contains('uso_profissional'));
    expect(find.text('Falta você autorizar o acompanhamento'), findsNothing);
    expect(find.text('Encerrar e mandar revisar'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('com revisor, o mês enviado não oferece reabrir', (tester) async {
    _vinculado = _autorizou = true;
    _estado = 'submitted';
    await _abrir(tester, const ClosureScreen());

    expect(find.text('Em revisão'), findsWidgets);
    expect(find.text('Reabrir o mês'), findsNothing);
  });

  testWidgets('o resumo próprio mostra os números e diz que ninguém revisou',
      (tester) async {
    _relatorio = _comNumeros(liberado: false);
    await _abrir(tester, const ReportScreen());

    expect(find.textContaining('Nenhum profissional revisou'), findsOneWidget);
    expect(find.text('O mês em uma linha'), findsOneWidget);
    expect(find.text('Reabrir este mês'), findsNothing);
    await _foto(tester, 'resumo_sem_revisao');
  });

  test('liberado quer dizer revisado: o resumo próprio não é', () {
    final r = MonthReport.fromJson(_comNumeros(liberado: false));
    expect(r.liberado, isFalse);
    expect(r.temNumeros, isTrue);
    expect(MonthReport.fromJson(_comNumeros(liberado: true)).resumoProprio,
        isFalse);
  });

  testWidgets('o profissional reabre o aprovado, e só com o motivo',
      (tester) async {
    _estado = 'approved';
    _relatorio = _comNumeros(liberado: true);
    Get.put(ProfessionalController());
    await _abrir(tester,
        const ReportScreen(clientId: 'c1', nomeDoCliente: 'Família de Teste'));

    await tester.tap(find.text('Reabrir este mês'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reabrir o mês'));
    await tester.pumpAndSettle();
    expect(find.text('Diga o que corrigir.'), findsOneWidget);
    await _foto(tester, 'reabrir_mes_aprovado');
    expect(_estado, 'approved');

    await tester.enterText(find.byType(TextField), 'Faltou o extrato');
    await _tocar(tester, find.text('Reabrir o mês'));

    final gravou = _pedidos.singleWhere((r) =>
        r.method == 'PATCH' && r.url.pathSegments.last == 'month_closures');
    expect(jsonDecode(gravou.body),
        {'status': 'changes_requested', 'review_note': 'Faltou o extrato'});
    expect(gravou.url.queryParameters['status'], 'eq.approved');
    expect(gravou.url.queryParameters['user_id'], 'eq.c1');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('o painel diz quem falta autorizar', (tester) async {
    _vinculado = true;
    await _abrir(tester, const ProfessionalHome());
    expect(find.textContaining('ainda não autorizou'), findsOneWidget);
    expect(find.textContaining('Nenhum cliente vinculado'), findsNothing);
  });
}

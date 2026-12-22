// BUG-25: o profissional só enxergava e aprovava o mês corrente.
//
// Um mês se encerra depois que acaba. Quem enviava novembro em dezembro
// sumia da fila, e o relatório nunca saía.
//
// Telas e controladores de verdade; o Supabase é de mentira e os dados são
// fictícios.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/professional/professional_controller.dart';
import 'package:spendify/model/professional_models.dart';
import 'package:spendify/view/professional/client_detail_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = '00000000-0000-0000-0000-000000000001';

bool _aprovado = false;
final _pedidos = <http.Request>[];

Map<String, dynamic> get _cliente => {
      'client_id': 'c1',
      'client_name': 'Família de Teste',
      'client_email': 'teste@exemplo.com',
      'balance': 5839.2,
      'closure_status': _aprovado ? 'open' : 'submitted',
      'submitted_at': '2026-12-02T12:00:00Z',
      'month_income': 5000,
      'month_expense': 2690.8,
      'month_margin': 2309.2,
      'pending_count': 0,
      'closure_month': _aprovado ? null : '2026-11-01',
    };

Future<http.Response> _banco(http.Request r) async {
  _pedidos.add(r);
  Object? corpo = const [];
  switch (r.url.pathSegments.last) {
    case 'client_overview':
      corpo = [_cliente];
    case 'month_closures' when r.method == 'PATCH':
      _aprovado = true;
  }
  return http.Response(jsonEncode(corpo), 200,
      request: r, headers: {'content-type': 'application/json; charset=utf-8'});
}

class _Sessao extends LocalStorage {
  const _Sessao();

  static String get _json {
    String parte(Map<String, dynamic> m) =>
        base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
    final expira =
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/
            1000;
    return jsonEncode({
      'access_token': '${parte({'alg': 'HS256', 'typ': 'JWT'})}.'
          '${parte({'sub': _uid, 'exp': expira})}.teste',
      'token_type': 'bearer',
      'refresh_token': 'teste',
      'expires_in': 86400,
      'expires_at': expira,
      'user': {
        'id': _uid,
        'aud': 'authenticated',
        'email': 'teste@exemplo.com',
        'created_at': '2026-12-01T00:00:00Z',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
      },
    });
  }

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => true;
  @override
  Future<String?> accessToken() async => _json;
  @override
  Future<void> persistSession(String persistSessionString) async {}
  @override
  Future<void> removePersistedSession() async {}
}

/// Faz [acao] com o relógio de verdade, para a resposta do banco chegar.
Future<void> _comRede(
    WidgetTester tester, Future<void> Function() acao) async {
  await tester.runAsync(() async {
    await acao();
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR', null);
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost',
      anonKey: 'teste',
      httpClient: MockClient(_banco),
      debug: false,
      authOptions: const FlutterAuthClientOptions(
        localStorage: _Sessao(),
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });

  tearDown(Get.reset);

  test('sem closure_month, vale o mês corrente', () {
    final c = ClientOverview.fromJson(
        {..._cliente, 'closure_month': null});
    final hoje = DateTime.now();
    expect(c.mes, DateTime(hoje.year, hoje.month));
    expect(c.mesJaPassou, isFalse);
  });

  testWidgets('aprova o mês enviado, e não o mês de hoje', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(1600, 3200);
    addTearDown(tester.view.reset);

    Get.put(ProfessionalController());
    await _comRede(
        tester,
        () => tester.pumpWidget(const GetMaterialApp(
            home: ClientDetailScreen(clientId: 'c1'))));

    expect(find.text('Esperando sua revisão: novembro de 2026'), findsOneWidget);
    expect(
        _pedidos.any((r) =>
            r.url.pathSegments.last == 'transactions' &&
            r.url.query.contains('2026-11-30')),
        isTrue,
        reason: 'as categorias são as de novembro');

    await tester.tap(find.text('Aprovar'));
    await tester.pumpAndSettle();
    expect(find.text('Aprovar novembro de 2026 de Família de Teste?'),
        findsOneWidget);
    await _comRede(tester, () async {
      await tester.tap(find.text('Aprovar').last);
      await tester.pump();
    });

    final gravou = _pedidos.singleWhere((r) =>
        r.method == 'PATCH' && r.url.pathSegments.last == 'month_closures');
    expect(gravou.url.queryParameters['month'], 'eq.2026-11-01');
    expect(jsonDecode(gravou.body)['status'], 'approved');

    // Respondido, o aviso sai da ficha sem precisar puxar a tela.
    await _comRede(tester, () async {});
    expect(find.textContaining('Esperando sua revisão'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });
}

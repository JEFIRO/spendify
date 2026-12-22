// BUG-24: excluir a conta deixava a sessão aberta no aparelho.
//
// A tela ia para o login, mas o celular continuava "logado" numa conta que
// não existe mais: ao reabrir, o app entrava na home dela. O nome e o e-mail
// também ficavam guardados.
//
// O Supabase daqui é de mentira e os dados são fictícios.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/routes/app_pages.dart';
import 'package:spendify/view/profile/privacy_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = '00000000-0000-0000-0000-000000000001';

/// Liga para o banco recusar a exclusão.
bool _bancoRecusa = false;

Future<http.Response> _banco(http.Request r) async {
  http.Response json(Object? corpo, [int status = 200]) => http.Response(
        jsonEncode(corpo),
        status,
        request: r,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
  switch (r.url.pathSegments.last) {
    case 'delete_my_account':
      return _bancoRecusa
          ? json({'message': 'fora do ar'}, 500)
          : json({'apagado': true});
    // O servidor já não conhece quem está saindo.
    case 'logout':
      return json({'code': 403, 'msg': 'User does not exist'}, 403);
    case 'notification_preferences':
      return json({'user_id': _uid});
  }
  return json(const []);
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

/// Abre a tela, digita EXCLUIR e confirma.
Future<void> _excluir(WidgetTester tester) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  await _comRede(
      tester,
      () => tester.pumpWidget(GetMaterialApp(
            home: const PrivacyScreen(),
            getPages: [
              GetPage(
                  name: Routes.LOGIN,
                  page: () => const Scaffold(body: Text('LOGIN'))),
            ],
          )));
  await tester.tap(find.text('Excluir conta e dados'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'EXCLUIR');
  await tester.pump();
  await _comRede(tester, () async {
    await tester.tap(find.text('Excluir'));
    await tester.pump();
  });
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Uma vez só: `supabaseC` guarda o primeiro cliente que vê. Por isso também
  // a ordem dos testes importa: o que encerra a sessão é o último.
  setUpAll(() async {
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

  setUp(() => SharedPreferences.setMockInitialValues(
      {'name': 'Teste', 'email': 'teste@exemplo.com'}));
  tearDown(Get.reset);

  testWidgets('se o banco recusa, a pessoa continua na conta', (tester) async {
    _bancoRecusa = true;
    await _excluir(tester);
    _bancoRecusa = false;

    expect(find.text('LOGIN'), findsNothing);
    expect(Supabase.instance.client.auth.currentSession, isNotNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('excluir a conta encerra a sessão e vai para o login',
      (tester) async {
    expect(Supabase.instance.client.auth.currentSession, isNotNull);
    await _excluir(tester);

    expect(find.text('LOGIN'), findsOneWidget);
    expect(Supabase.instance.client.auth.currentSession, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('name'), isNull);
    expect(prefs.getString('email'), isNull);
    await tester.pump(const Duration(seconds: 5));
  });
}

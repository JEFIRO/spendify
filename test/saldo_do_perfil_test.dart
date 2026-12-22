// BUG-19: o Perfil mostrava receitas menos despesas no lugar do saldo.
//
// A conta ignorava o saldo inicial e as transferências, e ainda somava o que
// está pendente. O saldo do app é um só, o da view `user_balances`.
//
// A contagem de lançamentos tinha defeito parecido: parava em 10, que é
// quantos a home carrega por vez.
//
// O Supabase daqui é de mentira: responde o que o banco responderia, com
// dados fictícios, para o caminho inteiro do controlador ser exercitado.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/controller/home_controller/home_controller.dart';
import 'package:spendify/controller/theme_controller.dart';
import 'package:spendify/view/profile/profile_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = '00000000-0000-0000-0000-000000000001';

/// O que a view devolve agora. Nulo é o banco fora do ar.
num? _saldoNoBanco = 443;

/// Mais do que os 10 que a home carrega.
const _totalNoBanco = 37;

final _hoje = DateTime.now().toIso8601String();

Map<String, dynamic> _t(String tipo, num valor, {bool pendente = false}) => {
      'id': '$tipo$valor',
      'user_id': _uid,
      'type': tipo,
      'amount': valor,
      'category': 'Outros',
      'description': 'Teste',
      'date': _hoje,
      'confirmation_status': pendente ? 'pending' : 'confirmed',
    };

/// Receitas 2.743 menos despesas 2.800 dá −57. O saldo é 443: há uma
/// transferência de 300 e um aluguel de 800 que ainda não foi pago.
final _lancamentos = [
  _t('income', 2743),
  _t('expense', 2000),
  _t('expense', 800, pendente: true),
  _t('transfer', 300),
];

Future<http.Response> _banco(http.Request r) async {
  http.Response json(Object? corpo, [int status = 200]) => http.Response(
        jsonEncode(corpo),
        status,
        request: r,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
  final tabela = r.url.pathSegments.last;
  // Contar é um HEAD: o total vem no cabeçalho, sem linha nenhuma.
  if (r.method == 'HEAD') {
    return http.Response('', 200,
        request: r, headers: {'content-range': '*/$_totalNoBanco'});
  }
  if (tabela == 'user_balances') {
    return _saldoNoBanco == null
        ? json({'message': 'fora do ar'}, 500)
        : json([
            {'balance': _saldoNoBanco}
          ]);
  }
  return json(tabela == 'transactions' ? _lancamentos : const []);
}

/// Uma sessão guardada, para haver usuário logado sem falar com servidor.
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

/// O controlador de verdade, sem a carga da abertura do app.
class _Home extends HomeController {
  @override
  // ignore: must_call_super
  void onInit() async {}
}

/// O tema de verdade baixa a fonte da internet.
class _Tema extends ThemeController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

/// Abre o Perfil e devolve os textos da tela.
Future<List<String>> _abrirPerfil(WidgetTester tester) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(720, 1536);
  addTearDown(tester.view.reset);
  await tester.runAsync(() async {
    await tester.pumpWidget(const GetMaterialApp(home: ProfileScreen()));
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => (t.data ?? '').replaceAll('\u00A0', ' '))
      .toList();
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

  setUp(() => _saldoNoBanco = 443);
  tearDown(Get.reset);

  test('o saldo do controlador é o do banco, não receitas menos despesas',
      () async {
    final home = Get.put<HomeController>(_Home());
    await home.fetchTotalBalanceData();
    expect(home.totalIncome.value, 2743, reason: 'os lançamentos chegaram');
    expect(home.totalBalance.value, 443);
  });

  test('banco fora do ar não vira saldo zero', () async {
    final home = Get.put<HomeController>(_Home());
    await home.fetchTotalBalanceData();
    _saldoNoBanco = null;
    await home.fetchTotalBalanceData();
    expect(home.totalBalance.value, 443);
  });

  testWidgets('o Perfil mostra o saldo do banco e o relê ao abrir',
      (tester) async {
    Get.put<ThemeController>(_Tema());
    final home = Get.put<HomeController>(_Home());
    await tester.runAsync(home.fetchTotalBalanceData);

    // Um lançamento feito em outra tela mudou o saldo depois da carga.
    _saldoNoBanco = -1343.57;
    final textos = await _abrirPerfil(tester);
    expect(textos, contains('-R\$ 1.343,57'));
    expect(textos.where((t) => t.contains('57') && !t.contains('1.343')),
        isEmpty);
  });

  testWidgets('"Lançamentos" conta todos, não só os que a home carregou',
      (tester) async {
    Get.put<ThemeController>(_Tema());
    final home = Get.put<HomeController>(_Home());
    home.transactions.value = List.generate(10, (_) => <String, dynamic>{});

    final textos = await _abrirPerfil(tester);
    expect(textos[textos.indexOf('Lançamentos') + 1], '$_totalNoBanco');
  });

  group('tema claro fora do piloto', () {
    tearDown(() => ThemeController.temaClaroLiberado = false);

    test('quem tinha escolhido o claro abre no escuro', () {
      expect(ThemeController.abreNoEscuro(false), isTrue);
      expect(ThemeController.abreNoEscuro(null), isTrue);
      ThemeController.temaClaroLiberado = true;
      expect(ThemeController.abreNoEscuro(false), isFalse);
      expect(ThemeController.abreNoEscuro(null), isTrue);
    });

    for (final liberado in [false, true]) {
      testWidgets('"Aparência" no Perfil: $liberado', (tester) async {
        ThemeController.temaClaroLiberado = liberado;
        Get.put<ThemeController>(_Tema());
        Get.put<HomeController>(_Home());
        final textos = await _abrirPerfil(tester);
        expect(textos.contains('Aparência'), liberado);
        expect(textos, contains('Sair'));
      });
    }
  });
}

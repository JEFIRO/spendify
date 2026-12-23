// O Supabase dos testes: uma sessão aberta e um banco que responde o que o
// teste mandar, sem rede nenhuma.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/services/cache_de_leitura.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const usuarioDeTeste = '00000000-0000-0000-0000-000000000001';

http.Response jsonDe(http.Request r, Object? corpo, [int status = 200]) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(corpo)),
      status,
      request: r,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

/// Uma vez por arquivo de teste, em `setUpAll`. [porCima] é o que o app põe entre
/// o Supabase e a rede; com [senhaVencida], a sessão é a de quem abre o app no
/// dia seguinte.
Future<void> iniciarSupabase(
  Future<http.Response> Function(http.Request) banco, {
  http.Client Function(http.Client)? porCima,
  bool senhaVencida = false,
}) async {
  await initializeDateFormatting('pt_BR', null);
  SharedPreferences.setMockInitialValues({});
  final cliente = MockClient(banco);
  await Supabase.initialize(
    url: 'http://localhost',
    anonKey: 'teste',
    httpClient: porCima?.call(cliente) ?? cliente,
    debug: false,
    authOptions: FlutterAuthClientOptions(
      localStorage: _Sessao(senhaVencida ? -1 : 1),
      // Sem renovar, uma sessão vencida é encerrada logo na abertura.
      autoRefreshToken: senhaVencida,
      detectSessionInUri: false,
    ),
  );
}

/// O app fala sempre com o cache da vez: criar outro é fechar e abrir o app.
class CacheDaVez extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest r) =>
      CacheDeLeitura.atual!.send(r);
}

/// Uma sessão do Supabase que vence daqui a [dias].
Map<String, dynamic> sessaoQueVence(int dias) {
  String parte(Map<String, dynamic> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final expira =
      DateTime.now().add(Duration(days: dias)).millisecondsSinceEpoch ~/ 1000;
  return {
    'access_token': '${parte({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${parte({'sub': usuarioDeTeste, 'exp': expira})}.teste',
    'token_type': 'bearer',
    'refresh_token': 'teste',
    'expires_in': 86400 * dias,
    'expires_at': expira,
    'user': {
      'id': usuarioDeTeste,
      'aud': 'authenticated',
      'email': 'teste@exemplo.com',
      'created_at': '2026-12-01T00:00:00Z',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
    },
  };
}

class _Sessao extends LocalStorage {
  const _Sessao(this.dias);

  final int dias;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => true;
  @override
  Future<String?> accessToken() async => jsonEncode(sessaoQueVence(dias));
  @override
  Future<void> persistSession(String persistSessionString) async {}
  @override
  Future<void> removePersistedSession() async {}
}

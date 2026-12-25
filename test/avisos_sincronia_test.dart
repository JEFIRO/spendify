// Os avisos do aparelho seguem o que a pessoa ligou e o que está no banco.
//
// Desligar um aviso só gravava a preferência: o que já estava agendado tocava
// assim mesmo, o lembrete de registro nem olhava o botão, e reunião,
// complementação e relatório nunca avisavam.
//
// O banco e o Android são de mentira; o resto é o código do app.

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/services/notification_service.dart';
import 'package:spendify/services/prd_alerts_service.dart';

import 'apoio/supabase_de_mentira.dart';

const _lembrete = 999999;

final _prefs = <String, dynamic>{};
final _tabelas = <String, List<Map<String, dynamic>>>{};

/// O que o Android tem agendado, e o que mostrou na hora.
final _agendados = <int, Map<dynamic, dynamic>>{};
final _mostrados = <String>[];

Future<http.Response> _banco(http.Request r) async {
  final tabela = r.url.pathSegments.last;
  if (tabela == 'notification_preferences') {
    return jsonDe(r, [
      {'user_id': usuarioDeTeste, ..._prefs}
    ]);
  }
  return jsonDe(r, _tabelas[tabela] ?? const []);
}

Future<Object?> _android(MethodCall c) async {
  switch (c.method) {
    case 'initialize' || 'requestNotificationsPermission':
      return true;
    case 'zonedSchedule':
      _agendados[(c.arguments as Map)['id'] as int] = c.arguments as Map;
    case 'cancel':
      _agendados.remove((c.arguments as Map)['id']);
    case 'show':
      _mostrados.add('${(c.arguments as Map)['title']}');
    case 'pendingNotificationRequests':
      return [
        for (final a in _agendados.values)
          {
            'id': a['id'],
            'title': a['title'],
            'body': a['body'],
            'payload': a['payload'],
          }
      ];
  }
  return null;
}

List<String> get _titulos =>
    [for (final a in _agendados.values) '${a['title']}'];

Iterable<String> get _daReuniao => _titulos.where((t) => t.contains('eunião'));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await iniciarSupabase(_banco);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        _android);
    // No aparelho, quem registra é o Android.
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    await NotificationService.initialize();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs.clear();
    _tabelas.clear();
    _mostrados.clear();
    await PrdAlertsService.sincronizar();
    _agendados.clear();
  });

  Map<String, dynamic> reuniao() => {
        'id': 'r1',
        'professional_id': 'p',
        'client_id': usuarioDeTeste,
        'scheduled_at': DateTime.now()
            .add(const Duration(days: 5))
            .toUtc()
            .toIso8601String(),
        'status': 'scheduled',
      };

  test('reunião marcada agenda aviso; desligar cancela o já agendado',
      () async {
    _tabelas['meetings'] = [reuniao()];
    await PrdAlertsService.sincronizar();
    final antes = _titulos.length;
    expect(_daReuniao, isNotEmpty, reason: '$_titulos');

    _prefs['reuniao'] = false;
    await PrdAlertsService.sincronizar();
    expect(_daReuniao, isEmpty);
    expect(_titulos.length, lessThan(antes));
  });

  test('não cancela o que não é dele', () async {
    _agendados[42] = {'id': 42, 'title': 'Meta', 'body': '', 'payload': ''};
    await PrdAlertsService.sincronizar();
    expect(_agendados, contains(42));
  });

  test('o lembrete de registro respeita o botão', () async {
    await NotificationService.rescheduleLogReminder();
    expect(_agendados, contains(_lembrete));

    _prefs['lembrete_registro'] = false;
    await PrdAlertsService.sincronizar();
    expect(_agendados, isNot(contains(_lembrete)));

    // Salvar um lançamento remarca o lembrete, e continua desligado.
    await NotificationService.rescheduleLogReminder();
    expect(_agendados, isNot(contains(_lembrete)));

    _prefs['lembrete_registro'] = true;
    await PrdAlertsService.sincronizar();
    expect(_agendados, contains(_lembrete));
  });

  test('a resposta do profissional aparece uma vez só', () async {
    _tabelas['month_closures'] = [
      {
        'id': 'f1',
        'user_id': usuarioDeTeste,
        'month': '2026-11-01',
        'status': 'changes_requested',
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
        'review_note': 'Falta o extrato',
      }
    ];
    await PrdAlertsService.sincronizar();
    await PrdAlertsService.sincronizar();
    expect(_mostrados, ['Seu profissional pediu uma complementação']);

    _tabelas['month_closures']!.single.addAll({
      'status': 'approved',
      'approved_at': DateTime.now().toUtc().toIso8601String(),
    });
    await PrdAlertsService.sincronizar();
    expect(_mostrados.last, 'Relatório liberado');
    expect(_mostrados, hasLength(2));
  });
}

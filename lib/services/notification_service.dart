import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spendify/auditoria/audit_logger.dart';
import 'package:spendify/services/folga.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static const _budgetChannelId    = 'budget_alerts';
  static const _savingsChannelId   = 'savings_reminders';
  static const _logChannelId       = 'log_reminders';
  static const _weeklyChannelId    = 'weekly_digest';
  static const _monthlyChannelId   = 'monthly_recap';
  static const _dailyChannelId     = 'daily_safe';
  static const _milestoneChannelId = 'milestones';
  static const _spikeChannelId     = 'spend_spike';
  static const _splitsChannelId    = 'group_splits';

  static const _logReminderId   = 999999;
  static const _weeklyDigestId  = 1000001;
  static const _monthlyRecapId  = 1000002;
  static const _dailySafeId     = 1000003;

  static const _icon = '@drawable/ic_launcher_foreground';

  // Monotonic counter — avoids ID collisions between rapid immediate notifications
  static int _nextImmediateId = 1;
  static int _immediateId() {
    final id = _nextImmediateId;
    _nextImmediateId = (_nextImmediateId % 9000) + 1;
    return id;
  }

  /// Cada agendamento para o app de 130 a 200 ms num celular de entrada, e a
  /// abertura faz mais de vinte. Vai um por vez, quando a pessoa para de tocar na
  /// tela ou sai do app.
  static Future<void> _fila = Future.value();

  static Future<void> _naFolga(String quem, Future<void> Function() agendar) =>
      _fila = _fila.then((_) async {
        try {
          await Folga.esperar();
          await agendar();
        } catch (e) {
          debugPrint('$quem: $e');
        }
      });

  // ── Init ──────────────────────────────────────────────────────────────────

  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      tz.initializeTimeZones();

      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings(_icon),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: true,
            requestBadgePermission: true,
            requestSoundPermission: true,
          ),
        ),
      );

      final pode = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      if (pode != null) unawaited(AuditLogger.permissao('notificacao', pode));

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService.initialize error: $e');
    }
  }

  // ── Budget alert (immediate) ───────────────────────────────────────────────

  // ── Alertas do PRD (seção 6) ──────────────────────────────────────────────
  //
  // Dois métodos genéricos, usados por PrdAlertsService. O id vem de fora e é
  // derivado do evento ("fatura do cartão X em dezembro"), nunca de um
  // contador: reagendar o mesmo evento SUBSTITUI o aviso anterior em vez de
  // empilhar um segundo. É o que impede o cliente de receber o mesmo
  // vencimento três vezes porque abriu o app três vezes.
  static const _prdChannelId = 'prd_alerts';

  static const _detalhesPrd = NotificationDetails(
    android: AndroidNotificationDetails(
      _prdChannelId, 'Avisos do acompanhamento',
      channelDescription:
          'Vencimentos, fechamento de fatura, encerramento do mês, reunião e relatório',
      importance: Importance.high,
      priority: Priority.high,
      icon: _icon,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// Mostra agora. Diz se mostrou.
  static Future<bool> mostrarAgora({
    required int id,
    required String titulo,
    required String corpo,
  }) async {
    if (!_initialized) return false;
    try {
      await _plugin.show(id, titulo, corpo, _detalhesPrd);
      AuditLogger.registrar('alerta', ok: true, dados: {'alerta': 'outro'});
      return true;
    } catch (e) {
      debugPrint('mostrarAgora($id): $e');
      return false;
    }
  }

  /// O que já foi agendado desde que o app abriu. Não vai para o disco: quem
  /// fecha o app à força perde os avisos do Android, e a próxima abertura tem de
  /// refazê-los.
  static final _agendados = <int, (String, String, DateTime)>{};

  /// Marca, no Android, os avisos que [sincronizarAvisos] pode cancelar. Os
  /// lembretes de meta e os resumos não são dela.
  static const _marcaDoPrd = 'prd';

  /// Deixa agendado exatamente o que está em [avisos]: o que falta entra e o que
  /// sobrou sai. Sobra o que a pessoa desligou, a fatura que foi paga, a reunião
  /// que mudou de dia.
  static Future<void> sincronizarAvisos(
    List<({int id, String titulo, String corpo, DateTime quando})> avisos,
  ) async {
    if (!_initialized) return;
    final ficam = {for (final a in avisos) a.id};
    await _naFolga('sincronizarAvisos', () async {
      for (final p in await _plugin.pendingNotificationRequests()) {
        if (p.payload != _marcaDoPrd || ficam.contains(p.id)) continue;
        await _plugin.cancel(p.id);
        _agendados.remove(p.id);
      }
    });
    for (final a in avisos) {
      final aviso = (a.titulo, a.corpo, a.quando);
      await _naFolga('agendar(${a.id})', () async {
        if (_agendados[a.id] == aviso) return;
        // Na fila, a hora pode ter passado.
        if (a.quando.isBefore(DateTime.now())) return;
        await _plugin.zonedSchedule(
          a.id,
          a.titulo,
          a.corpo,
          tz.TZDateTime.from(a.quando, tz.local),
          _detalhesPrd,
          payload: _marcaDoPrd,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        _agendados[a.id] = aviso;
      });
    }
  }

  static Future<void> showBudgetAlert({
    required String title,
    required String body,
  }) async {
    if (!_initialized) return;
    try {
      await _plugin.show(
        _immediateId(),
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _budgetChannelId, 'Alertas de orçamento',
            channelDescription: 'Avisa quando você se aproxima ou passa de um limite',
            importance: Importance.high,
            priority: Priority.high,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
      AuditLogger.registrar('alerta', ok: true, dados: {'alerta': 'orcamento'});
    } catch (e) {
      debugPrint('showBudgetAlert error: $e');
    }
  }

  // ── Savings deadline reminders (scheduled) ────────────────────────────────

  static Future<void> scheduleSavingsReminder({
    required String goalId,
    required String goalName,
    required DateTime targetDate,
  }) async {
    if (!_initialized) return;
    try {
      final now = DateTime.now();
      final sevenDaysBefore = DateTime(
        targetDate.year, targetDate.month, targetDate.day - 7, 9, 0,
      );
      final oneDayBefore = DateTime(
        targetDate.year, targetDate.month, targetDate.day - 1, 9, 0,
      );

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _savingsChannelId, 'Lembretes de metas',
          channelDescription: 'Avisa quando o prazo de uma meta está chegando',
          importance: Importance.high,
          priority: Priority.high,
          icon: _icon,
        ),
        iOS: DarwinNotificationDetails(),
      );

      if (sevenDaysBefore.isAfter(now)) {
        await _plugin.zonedSchedule(
          goalId.hashCode.abs() % 2000000000,
          'Lembrete de meta',
          'O prazo de $goalName é daqui a 7 dias!',
          tz.TZDateTime.from(sevenDaysBefore, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }

      if (oneDayBefore.isAfter(now)) {
        await _plugin.zonedSchedule(
          (goalId.hashCode.abs() % 2000000000) + 1,
          'Último lembrete',
          'O prazo de $goalName é amanhã!',
          tz.TZDateTime.from(oneDayBefore, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    } catch (e) {
      debugPrint('scheduleSavingsReminder error: $e');
    }
  }

  static Future<void> cancelSavingsReminder(String goalId) async {
    try {
      await _plugin.cancel(goalId.hashCode.abs() % 2000000000);
      await _plugin.cancel((goalId.hashCode.abs() % 2000000000) + 1);
    } catch (e) {
      debugPrint('cancelSavingsReminder error: $e');
    }
  }

  // ── Log reminder ──────────────────────────────────────────────────────────

  /// No aparelho, porque quem lança sem internet também precisa ser respeitado.
  static const _lembreteDesligado = 'lembrete_registro_desligado';

  /// Liga ou desliga o lembrete de registro, como a pessoa pediu em Avisos.
  static Future<void> ligarLembrete(bool ligado) async {
    final aparelho = await SharedPreferences.getInstance();
    final estavaDesligado = aparelho.getBool(_lembreteDesligado) ?? false;
    await aparelho.setBool(_lembreteDesligado, !ligado);
    // Ligado e já estava: remarcar aqui empurraria o lembrete a cada abertura, e
    // ele conta a partir do último lançamento.
    if (ligado && !estavaDesligado) return;
    await rescheduleLogReminder();
  }

  static Future<void> rescheduleLogReminder({int afterDays = 3}) async {
    if (!_initialized) return;
    await _naFolga('rescheduleLogReminder error', () async {
      await _plugin.cancel(_logReminderId);
      final aparelho = await SharedPreferences.getInstance();
      if (aparelho.getBool(_lembreteDesligado) ?? false) return;

      final fireAt = DateTime.now().add(Duration(days: afterDays));
      final scheduled = DateTime(fireAt.year, fireAt.month, fireAt.day, 10, 0);

      await _plugin.zonedSchedule(
        _logReminderId,
        'Dá uma passada aqui 📝',
        'Faz $afterDays dias que você não registra nada. Toque para lançar.',
        tz.TZDateTime.from(scheduled, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _logChannelId, 'Lembretes de lançamento',
            channelDescription: 'Lembra você de registrar os lançamentos',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    });
  }

  // ── Weekly digest (scheduled every Monday 9 AM) ───────────────────────────

  static Future<void> scheduleWeeklyDigest({
    required double thisWeekSpent,
    required double lastWeekSpent,
    required String topCategory,
    required String sym,
  }) async {
    if (!_initialized) return;
    await _naFolga('scheduleWeeklyDigest error', () async {
      final now = DateTime.now();
      final daysUntilMonday = (8 - now.weekday) % 7;
      final nextMondayDate = now.add(Duration(days: daysUntilMonday == 0 ? 7 : daysUntilMonday));
      final nextMonday = DateTime(nextMondayDate.year, nextMondayDate.month, nextMondayDate.day, 9, 0);

      final diff = thisWeekSpent - lastWeekSpent;
      final sign = diff >= 0 ? '+' : '-';
      final body = topCategory.isNotEmpty
          ? 'Maior gasto: $topCategory. $sign$sym${diff.abs().toStringAsFixed(0)} em relação à semana passada.'
          : '$sign$sym${diff.abs().toStringAsFixed(0)} em relação à semana passada.';

      await _plugin.cancel(_weeklyDigestId);
      await _plugin.zonedSchedule(
        _weeklyDigestId,
        'Resumo da semana: $sym${thisWeekSpent.toStringAsFixed(0)} gastos',
        body,
        tz.TZDateTime.from(nextMonday, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _weeklyChannelId, 'Resumo semanal',
            channelDescription: 'Resumo dos gastos toda segunda de manhã',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    });
  }

  // ── Monthly recap (scheduled for 1st of next month 9 AM) ─────────────────

  static Future<void> scheduleMonthlyRecap({
    required double totalSpent,
    required double totalIncome,
    required String topCategory,
    required String sym,
    required int currentMonth,
    required int currentYear,
  }) async {
    if (!_initialized) return;
    await _naFolga('scheduleMonthlyRecap error', () async {
      final firstOfNextMonth = DateTime(currentYear, currentMonth + 1, 1, 9, 0);
      final saved = totalIncome - totalSpent;
      final savedText = saved >= 0
          ? 'Você guardou $sym${saved.toStringAsFixed(0)}.'
          : 'Você passou $sym${saved.abs().toStringAsFixed(0)} do orçamento.';
      final body = '$sym${totalSpent.toStringAsFixed(0)} gastos. $savedText'
          '${topCategory.isNotEmpty ? ' Top: $topCategory.' : ''}';

      await _plugin.cancel(_monthlyRecapId);
      await _plugin.zonedSchedule(
        _monthlyRecapId,
        'Resumo de ${_monthName(currentMonth)}',
        body,
        tz.TZDateTime.from(firstOfNextMonth, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _monthlyChannelId, 'Resumo mensal',
            channelDescription: 'Resumo do mês todo dia 1º',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    });
  }

  // ── Daily safe-to-spend (scheduled for tomorrow 9 AM) ────────────────────

  static Future<void> scheduleDailySafeToSpend({
    required double safeAmount,
    required String sym,
  }) async {
    if (!_initialized) return;
    await _naFolga('scheduleDailySafeToSpend error', () async {
      await _plugin.cancel(_dailySafeId);
      if (safeAmount <= 0) return;

      final now = DateTime.now();
      final tomorrow = DateTime(now.year, now.month, now.day + 1, 9, 0);

      await _plugin.zonedSchedule(
        _dailySafeId,
        'Dá para gastar hoje: $sym${safeAmount.toStringAsFixed(0)}',
        'Siga firme no orçamento do mês.',
        tz.TZDateTime.from(tomorrow, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _dailyChannelId, 'Orçamento diário',
            channelDescription: 'Quanto dá para gastar hoje, com base no seu orçamento',
            importance: Importance.low,
            priority: Priority.low,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    });
  }

  // ── Celebratory milestone (immediate) ─────────────────────────────────────

  static Future<void> showMilestone(String title, String body) async {
    if (!_initialized) return;
    try {
      await _plugin.show(
        _immediateId(),
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _milestoneChannelId, 'Conquistas',
            channelDescription: 'Avisa quando você bate uma meta',
            importance: Importance.high,
            priority: Priority.high,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
      AuditLogger.registrar('alerta', ok: true, dados: {'alerta': 'marco'});
    } catch (e) {
      debugPrint('showMilestone error: $e');
    }
  }

  // ── Spend spike (immediate) ───────────────────────────────────────────────

  static Future<void> showSpendSpike({
    required String category,
    required double thisWeek,
    required double avgWeek,
    required String sym,
  }) async {
    if (!_initialized) return;
    try {
      final pct = ((thisWeek - avgWeek) / avgWeek * 100).toInt();
      await _plugin.show(
        _immediateId(),
        'Pico de gasto: $category',
        '$sym${thisWeek.toStringAsFixed(0)} nesta semana, $pct% acima da sua média.',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _spikeChannelId, 'Picos de gasto',
            channelDescription: 'Avisa quando uma categoria sobe muito na semana',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
      AuditLogger.registrar('alerta', ok: true, dados: {'alerta': 'pico_de_gasto'});
    } catch (e) {
      debugPrint('showSpendSpike error: $e');
    }
  }

  // ── Group splits / shared expenses (immediate) ───────────────────────────────

  static Future<void> showSplitAlert({
    required String title,
    required String body,
  }) async {
    if (!_initialized) return;
    try {
      await _plugin.show(
        _immediateId(),
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _splitsChannelId, 'Divisões em grupo',
            channelDescription: 'Avisa sobre entradas, saídas e despesas do grupo',
            importance: Importance.high,
            priority: Priority.high,
            icon: _icon,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
      AuditLogger.registrar('alerta', ok: true, dados: {'alerta': 'divisao'});
    } catch (e) {
      debugPrint('showSplitAlert error: $e');
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static String _monthName(int month) {
    const names = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho',
                   'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
    return names[(month - 1).clamp(0, 11)];
  }
}

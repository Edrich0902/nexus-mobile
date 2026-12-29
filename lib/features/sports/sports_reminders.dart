import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:nexus_mobile/core/api/api_client.dart';
import 'package:nexus_mobile/core/api/json.dart';
import 'package:nexus_mobile/core/native/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

const _kEnabledKey = 'sports_reminders_enabled';
const _kLeadMinutesKey = 'sports_reminders_lead_minutes';
const _baseId = 700000;
const _maxScheduled = 50; // Stay safely under iOS's 64 pending local notification cap.

class SportsReminderPrefs {
  const SportsReminderPrefs({this.enabled = false, this.leadMinutes = 15});

  final bool enabled;
  final int leadMinutes;

  SportsReminderPrefs copyWith({bool? enabled, int? leadMinutes}) =>
      SportsReminderPrefs(enabled: enabled ?? this.enabled, leadMinutes: leadMinutes ?? this.leadMinutes);
}

final sportsReminderPrefsProvider =
    AsyncNotifierProvider<SportsReminderPrefsNotifier, SportsReminderPrefs>(SportsReminderPrefsNotifier.new);

class SportsReminderPrefsNotifier extends AsyncNotifier<SportsReminderPrefs> {
  @override
  Future<SportsReminderPrefs> build() async {
    final prefs = await SharedPreferences.getInstance();
    return SportsReminderPrefs(
      enabled: prefs.getBool(_kEnabledKey) ?? false,
      leadMinutes: prefs.getInt(_kLeadMinutesKey) ?? 15,
    );
  }

  Future<bool> setEnabled(bool enabled) async {
    final current = state.value ?? const SportsReminderPrefs();
    if (enabled && isMobilePlatform) {
      final plugin = ref.read(notificationsProvider).plugin;
      await ref.read(notificationsProvider).ready();
      final ios = plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      final granted = await ios?.requestPermissions(alert: true, badge: true, sound: true);
      if (granted == false) return false;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, enabled);
    state = AsyncData(current.copyWith(enabled: enabled));
    unawaited(ref.read(sportsRemindersProvider).sync());
    return true;
  }

  Future<void> setLeadMinutes(int minutes) async {
    final current = state.value ?? const SportsReminderPrefs();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLeadMinutesKey, minutes);
    state = AsyncData(current.copyWith(leadMinutes: minutes));
    if (current.enabled) unawaited(ref.read(sportsRemindersProvider).sync());
  }
}

final sportsRemindersProvider = Provider<SportsRemindersService>(SportsRemindersService.new);

/// Schedules on-device kickoff notifications for the user's followed fixtures.
/// No APNs/Apple Developer account required — iOS fires them even when closed.
class SportsRemindersService {
  SportsRemindersService(this._ref);

  final Ref _ref;
  bool _tzReady = false;
  int _syncGen = 0;
  Future<void> _syncChain = Future<void>.value();

  Future<void> _ensureTimezone() async {
    if (_tzReady) return;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } on Object {
      tz.setLocalLocation(tz.UTC);
    }
    _tzReady = true;
  }

  Future<void> _cancelAll(LocalNotifications notifications) async {
    for (var i = 0; i < _maxScheduled; i++) {
      await notifications.cancel(_baseId + i);
    }
  }

  Future<void> sync({List<Json>? upcomingOverride}) {
    final gen = ++_syncGen;
    _syncChain = _syncChain.then((_) => _runSync(gen, upcomingOverride: upcomingOverride));
    return _syncChain;
  }

  Future<void> _runSync(int gen, {List<Json>? upcomingOverride}) async {
    if (gen != _syncGen || !isMobilePlatform) return;
    final notifications = _ref.read(notificationsProvider);
    if (!await notifications.ready() || gen != _syncGen) return;

    final prefs = await SharedPreferences.getInstance();
    if (gen != _syncGen) return;
    final enabled = prefs.getBool(_kEnabledKey) ?? false;
    final leadMinutes = prefs.getInt(_kLeadMinutesKey) ?? 15;

    await _cancelAll(notifications);
    if (!enabled || gen != _syncGen) return;

    List<Json> upcoming;
    if (upcomingOverride != null) {
      upcoming = upcomingOverride;
    } else {
      try {
        final raw = asJson(await _ref.read(apiClientProvider).get('/sports/following/feed'));
        upcoming = (raw.obj('data') ?? raw).list('upcoming');
      } on Object {
        return;
      }
    }
    if (gen != _syncGen) return;

    await _ensureTimezone();
    if (gen != _syncGen) return;
    final now = DateTime.now().toUtc();
    var idx = 0;
    for (final e in upcoming) {
      if (gen != _syncGen || idx >= _maxScheduled) break;
      final startsAt = e.date('starts_at')?.toUtc();
      if (startsAt == null) continue;
      final fireAt = startsAt.subtract(Duration(minutes: leadMinutes));
      if (!fireAt.isAfter(now)) continue;

      final home = e.str('home_team');
      final away = e.str('away_team');
      final title = (home != null && away != null) ? '$home vs $away' : e.text('name', 'Match starting');
      final league = e.str('league_name') ?? '';
      final body = league.isNotEmpty
          ? 'Kicks off in $leadMinutes min · $league'
          : 'Kicks off in $leadMinutes min';
      final id = e.integer('id');

      try {
        await notifications.plugin.zonedSchedule(
          id: _baseId + idx,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(fireAt, tz.local),
          payload: id != null ? '/sports/events/$id' : '/sports/following',
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'nexus_default',
              'Updates',
              importance: Importance.high,
              priority: Priority.high,
              icon: LocalNotifications.icon,
            ),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
        idx++;
      } on Object {
        // Ignore individual scheduling errors and continue with remaining matches.
      }
    }
  }
}

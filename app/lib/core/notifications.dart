import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app_update.dart';
import 'models.dart';

/// Categories shown in the settings page.
enum NotifKey { master, deadline, results, transfers, updates }

extension NotifKeyKey on NotifKey {
  String get storageKey => switch (this) {
        NotifKey.master => 'notif_master',
        NotifKey.deadline => 'notif_deadline',
        NotifKey.results => 'notif_results',
        NotifKey.transfers => 'notif_transfers',
        NotifKey.updates => 'notif_updates',
      };
}

class NotificationPrefs {
  const NotificationPrefs({
    this.master = true,
    this.deadline = true,
    this.results = true,
    this.transfers = true,
    this.updates = true,
  });

  final bool master;
  final bool deadline;
  final bool results;
  final bool transfers;
  final bool updates;

  bool enabled(NotifKey key) => switch (key) {
        NotifKey.master => master,
        NotifKey.deadline => deadline,
        NotifKey.results => results,
        NotifKey.transfers => transfers,
        NotifKey.updates => updates,
      };
}

/// Local notifications: deadline reminders, results, transfer confirmations
/// and new-release alerts. Everything is opt-in per category in Settings.
///
/// Android-only; on other platforms every method is a no-op so tests and the
/// web build keep working.
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;

  static const _lastResultGw = 'notif_last_result_gw';
  static const _lastVersion = 'notif_last_version';

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (_ready || !_isAndroid) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<NotificationPrefs> prefs() async {
    final p = await SharedPreferences.getInstance();
    return NotificationPrefs(
      master: p.getBool(NotifKey.master.storageKey) ?? true,
      deadline: p.getBool(NotifKey.deadline.storageKey) ?? true,
      results: p.getBool(NotifKey.results.storageKey) ?? true,
      transfers: p.getBool(NotifKey.transfers.storageKey) ?? true,
      updates: p.getBool(NotifKey.updates.storageKey) ?? true,
    );
  }

  Future<void> setPref(NotifKey key, bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(key.storageKey, value);
  }

  Future<bool> areEnabled() async {
    if (!_isAndroid) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? false;
  }

  Future<bool> requestPermission() async {
    if (!_isAndroid) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  AndroidNotificationDetails _androidDetails(
    String channelId,
    String channelName, {
    Importance importance = Importance.defaultImportance,
    Priority priority = Priority.defaultPriority,
  }) =>
      AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelName,
        importance: importance,
        priority: priority,
      );

  Future<void> _show(
    int id,
    String title,
    String body,
    AndroidNotificationDetails details,
  ) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(android: details),
      );
    } catch (_) {}
  }

  /// Schedules 24h / 1h reminders for the open gameweek. Replaces old ones.
  Future<void> scheduleDeadline(FGameweek? gw) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: 1);
      await _plugin.cancel(id: 2);
    } catch (_) {}
    if (gw == null) return;

    final p = await prefs();
    if (!p.master || !p.deadline) return;

    final now = DateTime.now().toUtc();
    final deadline = gw.deadlineAt.toUtc();
    if (!deadline.isAfter(now)) return;

    final points = <(Duration, int, String)>[
      (const Duration(hours: 24), 1, 'غداً'),
      (const Duration(hours: 1), 2, 'بعد ساعة'),
    ];
    for (final (before, id, label) in points) {
      final at = deadline.subtract(before);
      if (!at.isAfter(now)) continue;
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: 'تذكير بموعد الانتقالات',
          body: 'الجولة ${gw.number}: الموعد النهائي $label',
          scheduledDate: tz.TZDateTime.from(at, tz.UTC),
          notificationDetails: NotificationDetails(
            android: _androidDetails(
              'deadline',
              'مواعيد الجولات',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      } catch (_) {}
    }
  }

  Future<void> notifyResult(FGameweek gw, int points) async {
    if (!_ready) return;
    final p = await prefs();
    if (!p.master || !p.results) return;

    final prefsStore = await SharedPreferences.getInstance();
    if ((prefsStore.getInt(_lastResultGw) ?? 0) >= gw.number) return;
    await prefsStore.setInt(_lastResultGw, gw.number);

    await _show(
      3,
      'نتائج الجولة ${gw.number}',
      points > 0 ? 'تم نشر النتائج — نقاطك: $points' : 'تم نشر نتائج الجولة',
      _androidDetails('results', 'نتائج الجولات'),
    );
  }

  Future<void> notifyTransfer(int count, int hits) async {
    if (!_ready) return;
    final p = await prefs();
    if (!p.master || !p.transfers) return;

    await _show(
      4,
      'تم تأكيد الانتقالات',
      hits > 0
          ? '$count انتقال — خصم $hits نقاط'
          : '$count انتقال بدون خصم نقاط',
      _androidDetails('transfers', 'الانتقالات'),
    );
  }

  Future<void> notifyRelease(AppRelease release) async {
    if (!_ready) return;
    final p = await prefs();
    if (!p.master || !p.updates) return;

    final store = await SharedPreferences.getInstance();
    if (store.getString(_lastVersion) == release.version) return;
    await store.setString(_lastVersion, release.version);

    await _show(
      5,
      'إصدار جديد ${release.tag}',
      'اضغط لفتح صفحة التحميل على GitHub',
      _androidDetails('updates', 'تحديثات التطبيق'),
    );
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
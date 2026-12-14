import 'dart:async';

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

  /// Routes requested by tapping a notification (payload), consumed by the shell.
  final taps = StreamController<String>.broadcast();

  static const _lastResultGw = 'notif_last_result_gw';
  static const _askedPermissionKey = 'notif_permission_asked';
  static const _lastVersion = 'notif_last_version';

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (_ready || !_isAndroid) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) taps.add(payload);
        },
      );
      _ready = true;
    } catch (e) {
      _ready = false;
      debugPrint('[notif] init failed: $e');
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
    final granted = await android?.requestNotificationsPermission() ?? false;
    debugPrint('[notif] permission requested -> $granted');
    return granted;
  }

  /// Asks for the notification permission once per install, so reminders can
  /// actually appear without the manager hunting through the settings screen.
  Future<void> ensurePermission() async {
    if (!_isAndroid) return;
    if (await areEnabled()) return;
    final prefsStore = await SharedPreferences.getInstance();
    if (prefsStore.getBool(_askedPermissionKey) == true) return;
    await prefsStore.setBool(_askedPermissionKey, true);
    await requestPermission();
  }

  /// Fires a notification right now — used by the settings screen so the
  /// manager can confirm the pipeline works without waiting for a gameweek.
  Future<bool> showTest() async {
    final p = await prefs();
    if (!p.master) {
      debugPrint('[notif] test skipped: master switch off');
      return false;
    }
    if (!_ready) {
      await init();
    }
    if (!await areEnabled()) {
      await requestPermission();
      if (!await areEnabled()) return false;
    }
    await _plugin.show(
      id: 99,
      title: 'التنبيهات شغالة ✅',
      body: 'هذه تجربة — هكذا بالضبط بتوصلك نتائج الجولة وتذكيرات الإقفال.',
      notificationDetails: NotificationDetails(
        android: _androidDetails('test', 'تجربة التنبيهات',
            importance: Importance.high, priority: Priority.high),
      ),
    );
    return true;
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
        icon: '@drawable/ic_notification',
      );

  Future<bool> _show(
    int id,
    String title,
    String body,
    AndroidNotificationDetails details, {
    String? payload,
  }) async {
    if (!_ready) return false;
    // without the OS permission every show is dropped silently
    if (!await areEnabled()) return false;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        payload: payload,
        notificationDetails: NotificationDetails(android: details),
      );
      debugPrint('[notif] shown #$id: $title');
      return true;
    } catch (e) {
      debugPrint('[notif] show #$id failed: $e');
      return false;
    }
  }

  /// Schedules 24h / 1h reminders for the open gameweek. Replaces old ones.
  Future<void> scheduleDeadline(FGameweek? gw) async {
    if (!_ready) {
      await init();
      if (!_ready) return;
    }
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
        debugPrint('[notif] scheduled #$id at $at');
      } catch (e) {
        debugPrint('[notif] schedule #$id failed: $e');
      }
    }
  }

  Future<void> notifyResult(FGameweek gw, int points) async {
    if (!_ready) return;
    final p = await prefs();
    if (!p.master || !p.results) return;

    final prefsStore = await SharedPreferences.getInstance();
    if ((prefsStore.getInt(_lastResultGw) ?? 0) >= gw.number) return;

    final shown = await _show(
      3,
      'نتائج الجولة ${gw.number}',
      points > 0 ? 'تم نشر النتائج — نقاطك: $points' : 'تم نشر نتائج الجولة',
      _androidDetails('results', 'نتائج الجولات'),
      payload: '/standings',
    );
    // only remember it when it was actually delivered — otherwise a dropped
    // notification would hide this gameweek forever
    if (shown) await prefsStore.setInt(_lastResultGw, gw.number);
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

    final shown = await _show(
      5,
      'إصدار جديد ${release.tag}',
      'اضغط لتحديث التطبيق من داخل التطبيق',
      _androidDetails('updates', 'تحديثات التطبيق'),
      payload: '/update',
    );
    if (shown) await store.setString(_lastVersion, release.version);
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
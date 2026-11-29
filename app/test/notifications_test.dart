import 'package:fantasy_kl/core/notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('notification categories default to enabled', () {
    const prefs = NotificationPrefs();
    for (final key in NotifKey.values) {
      expect(prefs.enabled(key), isTrue, reason: key.name);
    }
  });

  test('every category maps to a stable storage key', () {
    expect(NotifKey.master.storageKey, 'notif_master');
    expect(NotifKey.deadline.storageKey, 'notif_deadline');
    expect(NotifKey.results.storageKey, 'notif_results');
    expect(NotifKey.transfers.storageKey, 'notif_transfers');
    expect(NotifKey.updates.storageKey, 'notif_updates');
  });

  test('prefs honour individual switches', () {
    const prefs = NotificationPrefs(
      master: true,
      deadline: false,
      results: true,
      transfers: false,
      updates: true,
    );
    expect(prefs.enabled(NotifKey.deadline), isFalse);
    expect(prefs.enabled(NotifKey.results), isTrue);
    expect(prefs.enabled(NotifKey.transfers), isFalse);
  });
}
// Local-only Feed preferences and read state.
//
// The league feed has no per-user server state, so "read" markers, the
// unread-only filter and the notification preferences are kept on the device
// (SharedPreferences). They survive relaunches and never touch the API.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kReadKey = 'uni_feed_read';
const _kPushKey = 'uni_feed_push';
const _kQuietKey = 'uni_feed_quiet';

/// Ids of posts the user has already seen.
final uniReadPostsProvider =
    AsyncNotifierProvider<UniReadPostsNotifier, Set<String>>(
  UniReadPostsNotifier.new,
);

class UniReadPostsNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_kReadKey) ?? const []).toSet();
  }

  Future<void> _write(Set<String> next) async {
    state = AsyncData(next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kReadKey, next.toList());
  }

  Future<void> markRead(String id) async =>
      _write({...state.value ?? const <String>{}, id});

  Future<void> markUnread(String id) async =>
      _write({...state.value ?? const <String>{}}..remove(id));

  Future<void> markAllRead(Iterable<String> ids) async =>
      _write({...state.value ?? const <String>{}, ...ids});
}

/// Feed notification preferences (device-local; push delivery is server-side).
class UniFeedPrefs {
  const UniFeedPrefs({required this.push, required this.quietHours});

  final bool push;
  final bool quietHours;

  UniFeedPrefs copy({bool? push, bool? quietHours}) => UniFeedPrefs(
        push: push ?? this.push,
        quietHours: quietHours ?? this.quietHours,
      );
}

final uniFeedPrefsProvider =
    AsyncNotifierProvider<UniFeedPrefsNotifier, UniFeedPrefs>(
  UniFeedPrefsNotifier.new,
);

class UniFeedPrefsNotifier extends AsyncNotifier<UniFeedPrefs> {
  @override
  Future<UniFeedPrefs> build() async {
    final prefs = await SharedPreferences.getInstance();
    return UniFeedPrefs(
      push: prefs.getBool(_kPushKey) ?? true,
      quietHours: prefs.getBool(_kQuietKey) ?? false,
    );
  }

  Future<void> setPush(bool value) async {
    final cur = state.value ?? const UniFeedPrefs(push: true, quietHours: false);
    state = AsyncData(cur.copy(push: value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPushKey, value);
  }

  Future<void> setQuietHours(bool value) async {
    final cur = state.value ?? const UniFeedPrefs(push: true, quietHours: false);
    state = AsyncData(cur.copy(quietHours: value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kQuietKey, value);
  }
}

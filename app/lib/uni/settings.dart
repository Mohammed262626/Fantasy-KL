// Local preferences for the university app.
//
// Two switches live here because both are read before/at launch:
//   • autoUpdate      — check GitHub releases every time the app opens
//   • rememberSession — keep the Supabase session between launches

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kUniAutoUpdateKey = 'uni_auto_update';
const kUniRememberSessionKey = 'uni_remember_session';

class UniSettings {
  const UniSettings({
    required this.autoUpdate,
    required this.rememberSession,
  });

  final bool autoUpdate;
  final bool rememberSession;

  UniSettings copy({bool? autoUpdate, bool? rememberSession}) => UniSettings(
        autoUpdate: autoUpdate ?? this.autoUpdate,
        rememberSession: rememberSession ?? this.rememberSession,
      );
}

/// Read synchronously during boot (before the first frame).
Future<bool> readRememberSession() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kUniRememberSessionKey) ?? true;
  } catch (_) {
    return true;
  }
}

final uniSettingsProvider =
    AsyncNotifierProvider<UniSettingsNotifier, UniSettings>(
  UniSettingsNotifier.new,
);

class UniSettingsNotifier extends AsyncNotifier<UniSettings> {
  @override
  Future<UniSettings> build() async {
    final prefs = await SharedPreferences.getInstance();
    return UniSettings(
      autoUpdate: prefs.getBool(kUniAutoUpdateKey) ?? true,
      rememberSession: prefs.getBool(kUniRememberSessionKey) ?? true,
    );
  }

  Future<void> setAutoUpdate(bool value) async {
    final current = state.value ?? const UniSettings(
      autoUpdate: true,
      rememberSession: true,
    );
    state = AsyncData(current.copy(autoUpdate: value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kUniAutoUpdateKey, value);
  }

  Future<void> setRememberSession(bool value) async {
    final current = state.value ?? const UniSettings(
      autoUpdate: true,
      rememberSession: true,
    );
    state = AsyncData(current.copy(rememberSession: value));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kUniRememberSessionKey, value);
  }
}
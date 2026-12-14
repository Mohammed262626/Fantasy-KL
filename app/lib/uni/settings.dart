// Local preferences for the university app.
//
// Two switches live here because both are read before/at launch:
//   • autoUpdate      — check GitHub releases every time the app opens
//   • rememberSession — keep the Supabase session between launches

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';

const kUniAutoUpdateKey = 'uni_auto_update';
const kUniRememberSessionKey = 'uni_remember_session';
const kUniThemeModeKey = 'uni_theme_mode';
const kUniLanguageKey = 'uni_language';

/// Arabic (RTL) is the default UI language; choosing English keeps the
/// app left-to-right. The user can switch either way from More → Language.
const String kUniDefaultLanguage = 'ar';

/// Public web app (built by CI and served by GitHub Pages). Password-reset
/// e-mails redirect here, and the app then shows its change-password screen
/// (see [uniRecoveryPending]). The root is used on purpose: the web build
/// routes with URL hashes, so a deep path like /change-password would need
/// server-side fallback handling.
const String kUniWebAppUrl = 'https://mohammed262626.github.io/Fantasy-KL/app/';
const String kUniRecoveryRedirect = kUniWebAppUrl;

/// Set when the web app is opened from a password-reset e-mail link. The router
/// keeps the user on /change-password until a new password is saved.
bool uniRecoveryPending = false;

bool isSupportedLanguage(String? code) =>
    code == 'en' || code == 'ar';

class UniSettings {
  const UniSettings({
    required this.autoUpdate,
    required this.rememberSession,
    this.themeMode = ThemeMode.system,
    this.languageCode = kUniDefaultLanguage,
  });

  final bool autoUpdate;
  final bool rememberSession;
  final ThemeMode themeMode;
  final String languageCode;

  Locale get locale => Locale(languageCode);

  UniSettings copy({
    bool? autoUpdate,
    bool? rememberSession,
    ThemeMode? themeMode,
    String? languageCode,
  }) =>
      UniSettings(
        autoUpdate: autoUpdate ?? this.autoUpdate,
        rememberSession: rememberSession ?? this.rememberSession,
        themeMode: themeMode ?? this.themeMode,
        languageCode: languageCode ?? this.languageCode,
      );
}

/// The active UI locale, for `MaterialApp.locale`.
final uniLocaleProvider = Provider<Locale>((ref) {
  final code =
      ref.watch(uniSettingsProvider).value?.languageCode ?? kUniDefaultLanguage;
  return Locale(isSupportedLanguage(code) ? code : kUniDefaultLanguage);
});

/// Supported locales re-exported so callers don't import the l10n file.
const List<Locale> kUniAppLocales = kUniSupportedLocales;

ThemeMode themeModeFromName(String? name) => switch (name) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

String themeModeToName(ThemeMode mode) => switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };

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
      themeMode: themeModeFromName(prefs.getString(kUniThemeModeKey)),
      languageCode: isSupportedLanguage(prefs.getString(kUniLanguageKey))
          ? prefs.getString(kUniLanguageKey)!
          : kUniDefaultLanguage,
    );
  }

  Future<void> setLanguageCode(String code) async {
    if (!isSupportedLanguage(code)) return;
    final current = state.value ??
        const UniSettings(autoUpdate: true, rememberSession: true);
    state = AsyncData(current.copy(languageCode: code));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kUniLanguageKey, code);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final current = state.value ??
        const UniSettings(autoUpdate: true, rememberSession: true);
    state = AsyncData(current.copy(themeMode: mode));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(kUniThemeModeKey, themeModeToName(mode));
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
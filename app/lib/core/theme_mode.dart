import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Theme preference: system / light / dark, persisted between launches.
const _kThemeModeKey = 'theme_mode';

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    // Loaded synchronously from the pre-warmed SharedPreferences instance.
    final raw = ThemePrefs.instance?.getString(_kThemeModeKey);
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ThemePrefs.instance?.setString(_kThemeModeKey, mode.name);
  }

  /// Cycles system → light → dark → system (used by the profile toggle).
  Future<void> cycle() => set(switch (state) {
        ThemeMode.system => ThemeMode.light,
        ThemeMode.light => ThemeMode.dark,
        ThemeMode.dark => ThemeMode.system,
      });
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

/// Holds the SharedPreferences instance created in `main()` so the provider can
/// read the saved mode without an async gap on first build.
class ThemePrefs {
  static SharedPreferences? instance;

  static Future<void> load() async {
    instance = await SharedPreferences.getInstance();
  }
}

String themeModeLabel(ThemeMode mode) => switch (mode) {
      ThemeMode.system => 'حسب النظام',
      ThemeMode.light => 'نهاري',
      ThemeMode.dark => 'ليلي',
    };

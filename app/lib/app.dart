import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/paper_theme.dart';
import 'core/theme.dart';
import 'core/theme_mode.dart';
import 'router.dart';

class FantasyApp extends ConsumerWidget {
  const FantasyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final platform = MediaQuery.platformBrightnessOf(context);
    final brightness = switch (mode) {
      ThemeMode.system => platform,
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
    };
    // P is resolved for the active brightness before the tree below builds.
    P.apply(brightness);
    final theme = buildKamsaTheme(brightness);

    return MaterialApp.router(
      title: 'KaMSA Fantasy League',
      debugShowCheckedModeBanner: false,
      // A single theme keeps the shared palette (P) consistent; the mode above
      // already decided which one that is.
      theme: theme,
      themeMode: ThemeMode.light,
      builder: (context, child) {
        // Re-apply for the frame in case the platform brightness changed.
        P.apply(Theme.of(context).brightness);
        return child ?? const SizedBox.shrink();
      },
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: ref.watch(routerProvider),
    );
  }
}

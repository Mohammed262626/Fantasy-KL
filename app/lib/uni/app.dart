import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import 'push_sync.dart';
import 'router.dart';
import 'settings.dart';
import 'theme.dart';

class UniApp extends ConsumerStatefulWidget {
  const UniApp({super.key});

  @override
  ConsumerState<UniApp> createState() => _UniAppState();
}

class _UniAppState extends ConsumerState<UniApp> with WidgetsBindingObserver {
  Brightness _platform =
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  @override
  Widget build(BuildContext context) {
    final mode =
        ref.watch(uniSettingsProvider).value?.themeMode ?? ThemeMode.system;
    // Light mode is disabled — the app always renders dark. The chosen mode is
    // still read, and the Appearance selector is kept (hidden) in more_screen,
    // so light mode can be restored later without re-adding any code.
    final _ = switch (mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => _platform,
    };
    const brightness = Brightness.dark;
    final theme = buildUniTheme(brightness);
    final locale = ref.watch(uniLocaleProvider);

    return MaterialApp.router(
      title: 'University Fantasy League',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode:
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      supportedLocales: kUniAppLocales,
      localizationsDelegates: kUniLocalizationsDelegates,
      routerConfig: ref.watch(uniRouterProvider),
      // Content column: phones full width, tablets 54rem, large 48rem —
      // centred so text and lists never stretch edge to edge.
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return UniPushSync(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final maxW = w >= 1100 ? 768.0 : (w >= 700 ? 864.0 : 736.0);
              if (w <= maxW) return child;
              return ColoredBox(
                color: Uni.bg,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxW),
                    child: child,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

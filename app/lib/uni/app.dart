import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme.dart';

class UniApp extends ConsumerWidget {
  const UniApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = buildUniTheme();
    return MaterialApp.router(
      title: 'University Fantasy League',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(uniRouterProvider),
      // Tablets keep the phone composition, centred, instead of stretching
      // text and lists across the whole width.
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <= 600) return child;
            return ColoredBox(
              color: Uni.bg,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 700),
                  child: child,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
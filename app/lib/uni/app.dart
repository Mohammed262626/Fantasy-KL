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
    );
  }
}
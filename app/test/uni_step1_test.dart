import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/auth/auth_screen.dart';
import 'package:fantasy_kl/uni/theme.dart';
import 'package:fantasy_kl/uni/widgets.dart';

Widget _host(Widget child) => ProviderScope(
      child: MaterialApp(
        theme: buildUniTheme(),
        darkTheme: buildUniTheme(),
        themeMode: ThemeMode.dark,
        home: child,
      ),
    );

void main() {
  group('Step 1 shell pieces', () {
    testWidgets('auth opens on sign in and can switch to register',
        (tester) async {
      await tester.pumpWidget(_host(const AuthScreen()));
      await tester.pump();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign in'), findsWidgets);
      expect(find.text('Team name'), findsNothing);

      await tester.tap(find.text('Register'));
      await tester.pumpAndSettle();

      expect(find.text('Build your club'), findsOneWidget);
      expect(find.text('Team name'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('logo, page frame and stub render on a 320px phone',
        (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_host(
        Scaffold(
          body: UniPage(
            title: 'Leagues',
            subtitle: 'Private & public competitions',
            child: const UniStub(
              icon: Icons.emoji_events_outlined,
              title: 'Leagues',
              message: 'Private / Public tabs and standings tables.',
              step: 5,
            ),
          ),
        ),
      ));
      await tester.pump();

      expect(find.text('Leagues'), findsWidgets);
      expect(find.text('Build step 5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('logo paints without exceptions', (tester) async {
      await tester.pumpWidget(_host(const Center(child: UniLogo())));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
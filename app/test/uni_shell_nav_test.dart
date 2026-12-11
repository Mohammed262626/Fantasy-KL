import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/shell.dart';
import 'package:fantasy_kl/uni/theme.dart';

Widget _host(Widget child) => MaterialApp(
      theme: buildUniTheme(),
      darkTheme: buildUniTheme(),
      themeMode: ThemeMode.dark,
      home: child,
    );

const _bodyKey = Key('body');

Widget _scaffold() => Scaffold(
      body: const SizedBox.expand(key: _bodyKey),
      bottomNavigationBar: UniBottomNav(currentIndex: 0, onTap: (_) {}),
    );

void main() {
  group('UniBottomNav layout', () {
    // Regression: Scaffold gives the bottom bar the *whole screen height* as a
    // loose constraint. A max-height Column inside the item made the bar fill
    // the screen, stretch the active pill top-to-bottom and collapse the body.
    testWidgets('stays a short bar pinned to the bottom on a tablet',
        (tester) async {
      tester.view.physicalSize = const Size(800 * 2, 1280 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_host(_scaffold()));
      await tester.pump();

      final nav = tester.getRect(find.byType(UniBottomNav));
      expect(nav.height, lessThan(140),
          reason: 'nav bar must not stretch to the screen height');
      expect(nav.bottom, closeTo(1280, 1),
          reason: 'nav bar must sit at the bottom edge');

      final body = tester.getRect(find.byKey(_bodyKey));
      expect(body.height, greaterThan(1000),
          reason: 'body must keep the rest of the screen, not collapse to 0');
      expect(tester.takeException(), isNull);
    });

    testWidgets('caps and centres the capsule on a tablet',
        (tester) async {
      tester.view.physicalSize = const Size(800 * 2, 1280 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_host(_scaffold()));
      await tester.pump();

      final nav = tester.getRect(find.byType(UniBottomNav));
      // Capped at 560 and centred, so the inner capsule does not span 800.
      final capsule = tester.getRect(find.byKey(kUniNavCapsuleKey));
      expect(capsule.width, lessThanOrEqualTo(560 + 0.5));
      expect(capsule.left, greaterThan(0));
      expect(nav.width, closeTo(800, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders all five tabs on a narrow phone', (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_host(_scaffold()));
      await tester.pump();

      for (final item in kUniNavItems) {
        expect(find.text(item.$2), findsOneWidget);
      }
      expect(tester.getSize(find.byType(UniBottomNav)).height, lessThan(140));
      expect(tester.takeException(), isNull);
    });
  });
}

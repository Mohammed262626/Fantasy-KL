import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/admin/admin_players_tab.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/notifications/notifications_screen.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniClub _club() => UniClub(
      id: 'c1',
      name: 'Alpha FC',
      shortName: 'B30',
      color: const Color(0xFFBF5520),
    );

UniPlayer _player() => UniPlayer(
      id: 'p1',
      clubId: 'c1',
      name: 'Alpha Striker',
      position: 'FWD',
      price: 8.5,
      club: _club(),
    );

Future<void> _pumpPlayers(WidgetTester tester) async {
  tester.view.physicalSize = const Size(500, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniClubsProvider.overrideWith((ref) async => [_club()]),
        uniPlayersProvider.overrideWith((ref) async => [_player()]),
      ],
      child: MaterialApp(
        theme: buildUniTheme(Brightness.dark),
        home: const Scaffold(body: AdminPlayersTab()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the players tab offers a bulk price change', (tester) async {
    await _pumpPlayers(tester);
    expect(find.widgetWithText(TextButton, 'Price change'), findsOneWidget);
  });

  testWidgets('the price sheet picks 5–20% and confirms before applying',
      (tester) async {
    await _pumpPlayers(tester);

    await tester.tap(find.widgetWithText(TextButton, 'Price change'));
    await tester.pumpAndSettle();

    // The sheet opens at a safe default, inside the allowed range.
    expect(find.text('Raise every active player by a percentage.'),
        findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);

    // Dragging the slider past the top clamps to the 20% ceiling.
    await tester.drag(find.byType(Slider), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('20%'), findsWidgets);

    // "Continue" leads to the confirmation, which names the percentage.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Raise all prices by 20%?'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);

    // Back out before the destructive call runs.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('the price-change kind is registered for the inbox and settings', () {
    expect(uniNotificationLabel('price_change'), 'Price changes');
    expect(
      kUniNotificationKinds.any((k) => k.$1 == 'price_change'),
      isTrue,
    );
  });
}

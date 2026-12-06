import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/admin/admin_screen.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniClub _club() => UniClub(
      id: 'c1',
      name: 'Alpha FC',
      shortName: 'B30',
      color: const Color(0xFFBF5520),
    );

UniPlayer _player() {
  final c = _club();
  return UniPlayer(
    id: 'p1',
    clubId: c.id,
    name: 'Alpha Striker',
    position: 'FWD',
    price: 8.5,
    club: c,
  );
}

UniGameweek _gw() => UniGameweek(
      id: 'g1',
      number: 1,
      deadline: DateTime.now().add(const Duration(days: 2)),
      isFinished: false,
      isCurrent: true,
    );

List<dynamic> _overrides({required bool admin}) => [
      uniIsAdminProvider.overrideWith((ref) async => admin),
      uniClubsProvider.overrideWith((ref) async => [_club()]),
      uniPlayersProvider.overrideWith((ref) async => [_player()]),
      uniGameweeksProvider.overrideWith((ref) async => [_gw()]),
      uniCurrentGameweekProvider.overrideWith((ref) async => _gw()),
      uniFixturesProvider.overrideWith((ref, id) async => const <UniFixture>[]),
      uniPlayerStatsProvider
          .overrideWith((ref, id) async => const <String, UniPlayerStats>{}),
      uniPostsProvider.overrideWith((ref) async => [
            UniPost(
              id: 'post1',
              title: 'Kickoff',
              body: 'Season starts this week.',
              isPinned: true,
              createdAt: DateTime(2026, 12, 1),
            ),
          ]),
    ];

Future<void> _pump(WidgetTester tester, {required bool admin}) async {
  tester.view.physicalSize = const Size(600, 1700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [..._overrides(admin: admin)],
      child: MaterialApp(
        theme: buildUniTheme(),
        darkTheme: buildUniTheme(),
        themeMode: ThemeMode.dark,
        home: const AdminScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('non-admins see the gate', (tester) async {
    await _pump(tester, admin: false);
    expect(find.text('Admins only'), findsOneWidget);
    expect(find.text('Admin Panel'), findsNothing);
  });

  testWidgets('admin sees the five sections and the player list',
      (tester) async {
    await _pump(tester, admin: true);

    expect(find.text('Admin Panel'), findsOneWidget);
    for (final label in ['Players', 'GWs', 'Fixtures', 'Stats', 'Feed']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Alpha Striker'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stats section exposes the calculate action', (tester) async {
    await _pump(tester, admin: true);

    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();

    expect(find.text('Calculate GW1 points'), findsOneWidget);
    expect(find.text('no stats'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('feed section lists posts and can compose', (tester) async {
    await _pump(tester, admin: true);

    await tester.tap(find.text('Feed'));
    await tester.pumpAndSettle();

    expect(find.text('Kickoff'), findsOneWidget);
    expect(find.text('New post'), findsOneWidget);
    expect(find.text('PINNED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every admin section fits a 320px phone', (tester) async {
    await _pump(tester, admin: true);
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    final sectionStrip = find.ancestor(
      of: find.text('Players'),
      matching: find.byType(ListView),
    ).first;
    for (final label in ['Players', 'GWs', 'Fixtures', 'Stats', 'Feed']) {
      await tester.dragUntilVisible(
        find.text(label),
        sectionStrip,
        const Offset(-120, 0),
      );
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });
}
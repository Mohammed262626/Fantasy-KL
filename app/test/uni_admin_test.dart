import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/admin/admin_reports_tab.dart';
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
      uniMatchStagesProvider
          .overrideWith((ref, id) async => const <String, String>{}),
      uniPlayerStatsProvider
          .overrideWith((ref, id) async => const <String, UniPlayerStats>{}),
      uniReportsProvider
          .overrideWith((ref) async => const <Map<String, dynamic>>[]),
      uniManagersProvider
          .overrideWith((ref) async => const <Map<String, dynamic>>[]),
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

/// The admin sections, in order.
const _sections = [
  'Gameweeks',
  'Teams & players',
  'Matches',
  'News',
  'Reports',
];

Future<void> _pump(
  WidgetTester tester, {
  required bool admin,
  double width = 600,
  bool dark = true,
  bool rtl = false,
}) async {
  tester.view.physicalSize = Size(width, 1700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [..._overrides(admin: admin)],
      child: MaterialApp(
        theme: buildUniTheme(Brightness.light),
        darkTheme: buildUniTheme(Brightness.dark),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: const AdminScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps a section chip, scrolling it into view inside the horizontal strip.
Future<void> _openSection(WidgetTester tester, String label) async {
  final strip = find.byKey(const ValueKey('admin-sections'));
  // In RTL the strip runs the other way, so the direction to reveal a later
  // chip flips.
  final rtl = Directionality.of(tester.element(strip)) == TextDirection.rtl;
  final forward = rtl ? const Offset(120, 0) : const Offset(-120, 0);
  // Rewind to the start so a chip before the current scroll is reachable.
  await tester.drag(strip, -forward);
  await tester.pumpAndSettle();
  final chip = find.descendant(of: strip, matching: find.text(label));
  await tester.dragUntilVisible(chip, strip, forward);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('non-admins see the gate', (tester) async {
    await _pump(tester, admin: false);
    expect(find.text('Admins only'), findsOneWidget);
    expect(find.text('Admin Panel'), findsNothing);
  });

  testWidgets('admin sees the sections and the player list',
      (tester) async {
    await _pump(tester, admin: true);

    expect(find.text('Admin Panel'), findsOneWidget);
    for (final label in _sections) {
      await _openSection(tester, label);
      expect(tester.takeException(), isNull, reason: label);
    }

    await _openSection(tester, 'Teams & players');
    expect(find.text('Alpha Striker'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('matches section exposes the stat entry and calculate action',
      (tester) async {
    await _pump(tester, admin: true);

    await _openSection(tester, 'Matches');
    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();

    expect(find.text('Calculate GW1 points'), findsOneWidget);
    expect(find.text('no stats'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('news section lists posts and can compose', (tester) async {
    await _pump(tester, admin: true);

    await _openSection(tester, 'News');

    expect(find.text('Kickoff'), findsOneWidget);
    expect(find.text('New post'), findsOneWidget);
    expect(find.text('PINNED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reports section shows an empty state and no exceptions',
      (tester) async {
    await _pump(tester, admin: true);

    await _openSection(tester, 'Reports');

    expect(find.text('No reports yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the reports section also hosts the managers reset view',
      (tester) async {
    await _pump(tester, admin: true);

    await _openSection(tester, 'Reports');
    // A second sub-tab inside Reports switches to manager password resets.
    await tester.tap(find.descendant(
      of: find.byType(AdminReportsTab),
      matching: find.text('Managers'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('No managers yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every admin section fits a 320px phone', (tester) async {
    await _pump(tester, admin: true);
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    for (final label in _sections) {
      await _openSection(tester, label);
      expect(tester.takeException(), isNull, reason: label);
    }
  });

  testWidgets('form sheets fit both a phone and a wide screen',
      (tester) async {
    for (final width in [320.0, 1024.0]) {
      await _pump(tester, admin: true, width: width);
      await _openSection(tester, 'Teams & players');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Add player'), findsOneWidget,
          reason: 'width $width');
      expect(find.text('Selectable'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'width $width');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('confirm sheets replace destructive dialogs', (tester) async {
    await _pump(tester, admin: true);

    // Open the delete confirmation for the seeded post from the News tab.
    await _openSection(tester, 'News');
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();

    expect(find.text('Delete post?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every section renders in light theme, RTL and 390px',
      (tester) async {
    await _pump(tester, admin: true, width: 390, dark: false, rtl: true);

    expect(find.text('Admin Panel'), findsOneWidget);
    for (final label in _sections) {
      await _openSection(tester, label);
      expect(tester.takeException(), isNull, reason: label);
    }
  });
}

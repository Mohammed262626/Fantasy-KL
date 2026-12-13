import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/feed/feed_screen.dart';
import 'package:fantasy_kl/uni/fixtures/fixtures_screen.dart';
import 'package:fantasy_kl/uni/leagues/league_detail_screen.dart';
import 'package:fantasy_kl/uni/leagues/leagues_screen.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/more/more_screen.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniClub _club(String id, String short, String name) =>
    UniClub(id: id, name: name, shortName: short, color: const Color(0xFFBF5520));

UniSquad _squad() => UniSquad(
      id: 's1',
      userId: 'u1',
      name: 'Test FC',
      bank: 100,
      freeTransfers: 1,
    );

UniGameweek _gw(int number, String id, {bool finished = false}) => UniGameweek(
      id: id,
      number: number,
      deadline: DateTime.now().add(Duration(days: number)),
      isFinished: finished,
      isCurrent: number == 1,
    );

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  List extra = const [],
}) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniSquadProvider.overrideWith((ref) async => _squad()),
        uniTeamNameProvider.overrideWith((ref) => 'Test FC'),
        uniEmailProvider.overrideWith((ref) => 'manager@uni.edu'),
        ...extra,
      ],
      child: MaterialApp(
        theme: buildUniTheme(),
        darkTheme: buildUniTheme(),
        themeMode: ThemeMode.dark,
        home: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  testWidgets('Leagues shows General and Batch standings only', (tester) async {
    final general = [
      UniStanding(
          rank: 1,
          rankChange: 1,
          squadId: 's1',
          teamName: 'Test FC',
          gwPoints: 12,
          totalPoints: 24),
      UniStanding(
          rank: 2,
          rankChange: -1,
          squadId: 's2',
          teamName: 'Rivals',
          gwPoints: 8,
          totalPoints: 20),
    ];
    final batch = [
      UniStanding(
          rank: 1,
          rankChange: 0,
          squadId: 's1',
          teamName: 'Test FC',
          gwPoints: 12,
          totalPoints: 24),
    ];

    await _pump(tester, const LeaguesScreen(), extra: [
      uniProfileProvider.overrideWith((ref) async => UniProfile(
            id: 'u1',
            username: 'manager',
            displayName: 'Test FC',
            batch: '30',
            role: 'manager',
          )),
      uniGeneralStandingsProvider.overrideWith((ref) async => general),
      uniBatchStandingsProvider
          .overrideWith((ref, b) async => b == '30' ? batch : <UniStanding>[]),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('General'), findsOneWidget);
    expect(find.text('My Batch · 30'), findsOneWidget);
    expect(find.text('Test FC'), findsOneWidget);
    expect(find.text('Rivals'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(find.text('24'), findsOneWidget);

    await tester.tap(find.text('My Batch · 30'));
    await tester.pumpAndSettle();
    expect(find.text('Test FC'), findsOneWidget);
    expect(find.text('Rivals'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('league detail renders the standings table', (tester) async {
    final leagues = [
      UniLeague(
          id: 'l1', name: 'Medics', code: 'MED1', isPrivate: true, ownerId: 'u1'),
    ];
    final standings = [
      UniStanding(
          rank: 1, squadId: 's1', teamName: 'Test FC', gwPoints: 12, totalPoints: 24),
      UniStanding(
          rank: 2, squadId: 's2', teamName: 'Rivals', gwPoints: 8, totalPoints: 20),
    ];

    await _pump(tester, const LeagueDetailScreen(leagueId: 'l1'), extra: [
      uniLeaguesProvider.overrideWith((ref) async => leagues),
      uniMembershipsProvider.overrideWith((ref) async => [
            UniLeagueMember(
              id: 'm1',
              leagueId: 'l1',
              squadId: 's1',
              joinedAt: DateTime.now(),
            ),
          ]),
      uniLeagueStandingsProvider.overrideWith((ref, id) async => standings),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Medics'), findsOneWidget);
    expect(find.text('Test FC'), findsOneWidget);
    expect(find.text('Rivals'), findsOneWidget);
    expect(find.text('24'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Fixtures groups matches by date and arrows switch GW',
      (tester) async {
    final home = _club('c1', 'B30', 'Alpha FC');
    final away = _club('c2', 'B33', 'Beta FC');
    final gamma = _club('c3', 'B34', 'Gamma FC');

    final gws = [_gw(1, 'g1'), _gw(2, 'g2')];
    final g1 = [
      UniFixture(
        id: 'f1',
        gameweekId: 'g1',
        homeClubId: 'c1',
        awayClubId: 'c2',
        kickoffAt: DateTime(2026, 12, 8, 22, 34),
        venue: 'Stadium',
        status: 'played',
        homeGoals: 3,
        awayGoals: 1,
        homeClub: home,
        awayClub: away,
      ),
    ];
    final g2 = [
      UniFixture(
        id: 'f2',
        gameweekId: 'g2',
        homeClubId: 'c3',
        awayClubId: 'c1',
        kickoffAt: DateTime(2026, 12, 15, 20, 0),
        venue: 'Stadium',
        status: 'scheduled',
        homeClub: gamma,
        awayClub: home,
      ),
    ];

    await _pump(tester, const FixturesScreen(), extra: [
      uniGameweeksProvider.overrideWith((ref) async => gws),
      uniCurrentGameweekProvider.overrideWith((ref) async => gws.first),
      uniFixturesProvider
          .overrideWith((ref, id) async => id == 'g1' ? g1 : g2),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Gameweek 1'), findsOneWidget);
    expect(find.text('Alpha FC'), findsOneWidget);
    expect(find.text('Beta FC'), findsOneWidget);
    expect(find.text('3 — 1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Gameweek 2'), findsOneWidget);
    expect(find.text('Gamma FC'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Feed renders pinned admin posts', (tester) async {
    final posts = [
      UniPost(
        id: 'p1',
        title: 'Welcome',
        body: 'League news and kickoff times.',
        isPinned: true,
        createdAt: DateTime(2026, 12, 1, 10, 30),
      ),
    ];

    await _pump(tester, const FeedScreen(), extra: [
      uniPostsProvider.overrideWith((ref) async => posts),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('League news and kickoff times.'), findsOneWidget);
    expect(find.text('PINNED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More shows the admin link and rules sheet', (tester) async {
    await _pump(tester, const MoreScreen(), extra: [
      uniIsAdminProvider.overrideWith((ref) async => true),
      uniProfileProvider.overrideWith((ref) async => UniProfile(
            id: 'u1',
            username: 'manager',
            displayName: 'Test FC',
            batch: '30',
            role: 'admin',
          )),
    ]);
    await tester.pumpAndSettle();

    // The More content now lives behind the second tab (Status is default).
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    expect(find.text('ADMIN'), findsOneWidget);
    expect(find.text('Admin Panel'), findsOneWidget);
    expect(find.text('Batch 30'), findsOneWidget);
    expect(find.text('manager@uni.edu'), findsOneWidget);
    expect(find.text('Settings'), findsNothing);

    await tester.tap(find.text('Rules & scoring'));
    await tester.pumpAndSettle();

    expect(find.text('Goals'), findsOneWidget);
    expect(find.text('Captain'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
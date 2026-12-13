import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/more/status_tab.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniGameweek _gw(int number, String id, {bool finished = false}) => UniGameweek(
      id: id,
      number: number,
      deadline: DateTime(2026, 12, 13),
      isFinished: finished,
      isCurrent: !finished,
    );

Future<void> _pumpStatus(
  WidgetTester tester, {
  UniGameweek? statusGw,
  UniGameweek? currentGw,
  List overrides = const [],
}) async {
  tester.view.physicalSize = const Size(400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniStatusGameweekProvider.overrideWith((ref) async => statusGw),
        uniCurrentGameweekProvider.overrideWith((ref) async => currentGw),
        ...overrides,
      ],
      child: MaterialApp(
        theme: buildUniTheme(),
        darkTheme: buildUniTheme(),
        themeMode: ThemeMode.dark,
        home: const Scaffold(body: StatusTab()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Status renders every card from server-side data',
      (tester) async {
    final gw = _gw(1, 'gw1', finished: true);
    final player = UniStatusPlayer(
      playerId: 'p1',
      name: 'عبد الوهاب خالد',
      position: 'MID',
      clubShort: 'B30',
      price: 7.5,
      count: 8,
    );

    await _pumpStatus(
      tester,
      statusGw: gw,
      currentGw: _gw(2, 'gw2'),
      overrides: [
        uniManagerStatusProvider.overrideWith((ref, id) async =>
            UniManagerStatus(
              gwPoints: 22,
              gwRank: 80,
              overallPoints: 22,
              overallRank: 80,
              totalManagers: 96,
              teamId: 'c76e69dc-aaaa-bbbb-cccc-ddddeeeeffff',
              gwTransfers: 0,
              totalTransfers: 0,
              freeTransfers: 4,
              squadValue: 87.8,
              bank: 16.2,
            )),
        uniGameweekDaysProvider.overrideWith((ref, id) async => [
              UniGwDay(
                  day: DateTime(2026, 12, 13),
                  matches: 4,
                  played: 4,
                  status: 'finished'),
            ]),
        uniGwSummaryProvider.overrideWith((ref, id) async =>
            const UniGwSummary(managers: 96, avgPoints: 31.9, topPoints: 47)),
        uniGwHubProvider.overrideWith((ref, id) async => {
              'selected': UniGwHubEntry(kind: 'selected', player: player),
              'captained': UniGwHubEntry(kind: 'captained', player: player),
            }),
        uniGwTransfersMadeProvider.overrideWith((ref, id) async => 81),
        uniGwTransferTrendsProvider.overrideWith(
            (ref, key) async => [player]),
        uniTopPlayersByGwProvider.overrideWith((ref, limit) async => [player]),
        uniSquadValuesProvider.overrideWith((ref, limit) async => [
              UniSquadValue(
                  rank: 1, squadId: 's1', teamName: 'Test FC', value: 87.8),
            ]),
        uniBestLeaguesProvider.overrideWith((ref, limit) async => [
              UniLeagueRank(
                  rank: 1,
                  leagueId: 'l1',
                  leagueName: 'University League',
                  avgPoints: 31.0,
                  members: 96),
            ]),
        uniInjuryNewsProvider.overrideWith((ref, limit) async => [
              UniNewsItem(
                  playerId: 'p2',
                  name: 'مصطفى حلبي',
                  position: 'DEF',
                  clubShort: 'B31',
                  status: 'doubtful',
                  news: 'Hamstring — 75% chance of playing'),
            ]),
        uniNewPlayersProvider.overrideWith((ref, limit) async => [player]),
      ],
    );

    expect(find.text('Points / Rankings'), findsOneWidget);
    expect(find.text('Transfers / Finance'), findsOneWidget);
    expect(find.text('Gameweek 1 Status'), findsOneWidget);
    expect(find.text('Gameweek 1 Summary'), findsOneWidget);
    expect(find.text('Gameweek 1 Team of the Week'), findsOneWidget);
    expect(find.text('22'), findsWidgets); // gw + overall points
    expect(find.text('£87.8m'), findsWidgets);
    expect(find.text('عبد الوهاب خالد'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Status shows an empty state when there is no gameweek',
      (tester) async {
    await _pumpStatus(tester, statusGw: null, currentGw: null);
    expect(find.text('Nothing here yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

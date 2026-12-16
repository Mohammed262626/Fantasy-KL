import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/l10n/app_strings.dart';
import 'package:fantasy_kl/uni/leagues/rival_team_screen.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/providers.dart';

UniPlayer _player(String id, String name, {String pos = 'MID'}) => UniPlayer(
      id: id,
      clubId: 'c1',
      name: name,
      position: pos,
      price: 5.0,
      status: 'suspended',
      statusNote: 'Red card',
      returnGameweek: 5,
    );

UniSquadPlayer _pick(
  UniPlayer p, {
  bool starter = true,
  bool captain = false,
  bool subIn = false,
  bool subOut = false,
}) =>
    UniSquadPlayer(
      id: 'sp-${p.id}',
      player: p,
      isStarter: starter,
      isCaptain: captain,
      isVice: false,
      purchasePrice: 5.0,
      subIn: subIn,
      subOut: subOut,
    );

UniSquad _squad() => UniSquad(
      id: 'd1',
      userId: 'u1',
      name: 'Rival FC',
      bank: 0,
      freeTransfers: 1,
      players: [
        _pick(_player('p1', 'Alpha Keeper', pos: 'GK')),
        _pick(_player('p2', 'Beta Back', pos: 'DEF')),
        _pick(_player('p3', 'Gamma Mid', pos: 'MID'), captain: true),
      ],
    );

UniSquadWeek _week() => UniSquadWeek(
      gameweekId: 'gw1',
      number: 4,
      isFinished: true,
      totalPoints: 61,
      isFinal: true,
    );

/// The server's effective XI once the gameweek is final: `uni_squad_gameweek`
/// has applied the auto-subs, so one bench player came on and one starter left.
UniGwResult _gwResult() => UniGwResult(
      squad: UniSquad(
        id: 'd1',
        userId: 'u1',
        name: 'Rival FC',
        bank: 0,
        freeTransfers: 1,
        players: [
          _pick(_player('p1', 'Alpha Keeper', pos: 'GK')),
          _pick(_player('p2', 'Beta Back', pos: 'DEF'),
              starter: false, subOut: true),
          _pick(_player('p3', 'Gamma Mid', pos: 'MID'), captain: true),
          _pick(_player('p4', 'Delta Sub', pos: 'DEF'), subIn: true),
        ],
      ),
      basePoints: 19,
      pointsHit: 0,
      autoSubs: 1,
      subsApplied: true,
    );

Future<void> _pump(
  WidgetTester tester, {
  int? rank,
  UniGwResult? gwResult,
}) async {
  tester.view.physicalSize = const Size(420, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        uniSquadWeeksProvider('d1').overrideWith((ref) async => [_week()]),
        uniRivalSquadProvider((
          squadId: 'd1',
          gameweekId: 'gw1',
        )).overrideWith((ref) async => _squad()),
        uniSquadGameweekProvider((
          squadId: 'd1',
          gameweekId: 'gw1',
        )).overrideWith((ref) async => gwResult),
        uniPlayerStatsProvider('gw1').overrideWith(
          (ref) async => {
            'p3': UniPlayerStats(
              gameweekId: 'gw1',
              playerId: 'p3',
              minutes: 90,
              goals: 2,
              assists: 1,
              cleanSheet: false,
              yellowCards: 1,
              redCards: 0,
              points: 13,
            ),
          },
        ),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        supportedLocales: kUniSupportedLocales,
        localizationsDelegates: kUniLocalizationsDelegates,
        home: RivalTeamScreen(squadId: 'd1', teamName: 'Rival FC', rank: rank),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders the rival pitch, reason line and GW total',
      (tester) async {
    await _pump(tester);

    expect(find.text('Rival FC'), findsOneWidget);
    expect(find.textContaining('Alpha Keeper'), findsOneWidget);
    // The captain is flagged and carries the availability reason line.
    expect(find.textContaining('Red card'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the rank when it is known', (tester) async {
    await _pump(tester, rank: 3);
    expect(find.text('#3'), findsOneWidget);
    expect(find.text('Rank'), findsOneWidget);
  });

  testWidgets('tapping a player opens a read-only breakdown', (tester) async {
    await _pump(tester);

    await tester.tap(find.textContaining('Gamma Mid'));
    await tester.pumpAndSettle();

    // The sheet shows the GW stats and the doubled captain total (13 x 2).
    expect(find.text('Minutes'), findsOneWidget);
    expect(find.text('Goals'), findsOneWidget);
    expect(find.textContaining('Captain doubled'), findsOneWidget);
    expect(find.text('26'), findsWidgets); // pitch tile + sheet total
    // Nothing editable is offered — only a Close action.
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('uses the server XI once the gameweek is final (auto-subs)',
      (tester) async {
    await _pump(tester, gwResult: _gwResult());

    // The applied auto-subs are visible: a bench player came on (green up) and
    // a starter went off (red down). The frozen picks alone show neither.
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows no sub markers before the gameweek is final',
      (tester) async {
    await _pump(tester);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsNothing);
  });
}

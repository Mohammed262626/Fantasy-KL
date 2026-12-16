import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/home/my_team_tab.dart';
import 'package:fantasy_kl/uni/home/points_tab.dart';
import 'package:fantasy_kl/uni/home/transfers_tab.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniClub _club(int i) => UniClub(
      id: 'c$i',
      name: 'Club $i',
      shortName: 'B3$i',
      color: const Color(0xFFBF5520),
    );

UniSquadPlayer _sp(
  String id,
  String name,
  String pos,
  double price,
  UniClub club, {
  bool starter = true,
  bool captain = false,
  bool vice = false,
  int? sub,
  double change = 0,
}) =>
    UniSquadPlayer(
      id: 'sp-$id',
      player: UniPlayer(
        id: id,
        clubId: club.id,
        name: name,
        position: pos,
        price: price,
        priceChange: change,
        club: club,
      ),
      isStarter: starter,
      isCaptain: captain,
      isVice: vice,
      subOrder: sub,
      purchasePrice: price,
    );

UniSquad _squad() {
  final c1 = _club(1);
  final c2 = _club(2);
  final c3 = _club(3);
  final c4 = _club(4);
  final c5 = _club(5);

  final players = [
    _sp('g1', 'Alpha Keeper', 'GK', 5.0, c1, captain: false),
    _sp('d1', 'Bravo Back', 'DEF', 5.5, c1, change: 0.1),
    _sp('d2', 'Charlie Back', 'DEF', 4.5, c2),
    _sp('d3', 'Delta Back', 'DEF', 4.5, c3, change: -0.1),
    _sp('d4', 'Echo Back', 'DEF', 5.0, c4),
    _sp('m1', 'Foxtrot Mid', 'MID', 9.5, c4, captain: true),
    _sp('m2', 'Golf Mid', 'MID', 8.0, c5, vice: true),
    _sp('m3', 'Hotel Mid', 'MID', 7.0, c2),
    _sp('m4', 'India Mid', 'MID', 6.5, c3),
    _sp('f1', 'Juliet Front', 'FWD', 10.0, c5),
    _sp('f2', 'Kilo Front', 'FWD', 8.5, c4),
    _sp('g2', 'Lima Keeper', 'GK', 4.0, c2, starter: false, sub: 1),
    _sp('d5', 'Mike Back', 'DEF', 4.0, c5, starter: false, sub: 2),
    _sp('m5', 'November Mid', 'MID', 5.5, c1, starter: false, sub: 3),
    _sp('f3', 'Oscar Front', 'FWD', 6.0, c3, starter: false, sub: 4),
  ];

  return UniSquad(
    id: 's1',
    userId: 'u1',
    name: 'Test FC',
    bank: 7.5,
    freeTransfers: 1,
    players: players,
  );
}

/// Mutable squad holder so a test can simulate the server changing the squad
/// (e.g. a confirmed transfer) and then invalidate `uniSquadProvider`.
class _SquadHolder {
  _SquadHolder(this.value);
  UniSquad value;
}

/// [_squad] after one transfer: bench FWD `f3` was sold and replaced by a new
/// FWD `f4` taking the same bench slot (sub_order 4). This mirrors what the
/// server returns once `uni_apply_transfers` has swapped the row in place.
UniSquad _swappedSquad() {
  final base = _squad();
  final c3 = _club(3);
  final players = [
    for (final p in base.players)
      if (p.player.id == 'f3')
        _sp('f4', 'Rafael Front', 'FWD', 6.0, c3, starter: false, sub: 4)
      else
        p,
  ];
  return UniSquad(
    id: base.id,
    userId: base.userId,
    name: base.name,
    bank: base.bank,
    freeTransfers: base.freeTransfers,
    players: players,
  );
}

UniGameweek _gw() => UniGameweek(
      id: 'g1',
      number: 4,
      deadline: DateTime.now().add(const Duration(days: 1)),
      isFinished: false,
      isCurrent: true,
    );

UniGameweek _finishedGw() => UniGameweek(
      id: 'g0',
      number: 3,
      deadline: DateTime.now().subtract(const Duration(days: 2)),
      isFinished: true,
      isCurrent: false,
    );

/// The gameweek being played right now: its deadline has passed but it has not
/// been scored yet.
UniGameweek _liveGw() => UniGameweek(
      id: 'g4',
      number: 4,
      deadline: DateTime.now().subtract(const Duration(hours: 1)),
      isFinished: false,
      isCurrent: true,
    );

/// The season opener — finished and scored.
UniGameweek _firstGw() => UniGameweek(
      id: 'gw1',
      number: 1,
      deadline: DateTime.now().subtract(const Duration(days: 9)),
      isFinished: true,
      isCurrent: false,
    );

UniPlayerStats _stat(String gameweekId, String playerId, {int minutes = 90}) =>
    UniPlayerStats(
      gameweekId: gameweekId,
      playerId: playerId,
      minutes: minutes,
      goals: 0,
      assists: 0,
      cleanSheet: false,
      yellowCards: 0,
      redCards: 0,
      points: minutes > 0 ? 2 : 0,
    );

Map<String, UniOpponent> _opponents() => {
      'c1': (shortName: 'B33', home: true),
      'c2': (shortName: 'B34', home: false),
      'c3': (shortName: 'B35', home: true),
      'c4': (shortName: 'B30', home: false),
      'c5': (shortName: 'B31', home: true),
    };

Map<String, int> _difficulty() => {'c1': 1, 'c2': 2, 'c3': 3, 'c4': 1, 'c5': 2};

Widget _scope(
  Widget child, {
  UniSquad? squad,
  UniGameweek? gw,
  UniGameweek? finished,
  List<UniGameweek>? gws,
  Map<String, UniPlayerStats> Function(String gameweekId)? statsFor,
}) {
  final s = squad ?? _squad();
  final current = gw ?? _gw();
  final last = finished ?? _finishedGw();
  return ProviderScope(
    overrides: [
      uniSquadProvider.overrideWith((ref) async => s),
      uniGameweeksProvider.overrideWith((ref) async => gws ?? [last, current]),
      uniCurrentGameweekProvider.overrideWith((ref) async => current),
      uniLastFinishedGameweekProvider.overrideWith((ref) async => last),
      uniGwSummaryProvider.overrideWith(
          (ref, id) async => const UniGwSummary(
                managers: 2,
                avgPoints: 18.5,
                topPoints: 24,
              )),
      uniNextOpponentsProvider.overrideWith((ref) async => _opponents()),
      uniClubDifficultyProvider.overrideWith((ref) async => _difficulty()),
      uniPlayersProvider.overrideWith(
          (ref) async => s.players.map((p) => p.player).toList()),
      uniPlayerTotalsProvider.overrideWith((ref) async => const {}),
      uniOwnershipProvider.overrideWith((ref) async => const {}),
      uniPlayerStatsProvider.overrideWith((ref, id) async {
        if (statsFor != null) return statsFor(id);
        return {
          for (final p in s.players)
            if (p.isStarter) p.player.id: _stat(last.id, p.player.id),
        };
      }),
      uniTransfersProvider.overrideWith((ref, id) async => const <UniTransfer>[]),
    ],
    child: MaterialApp(
      theme: buildUniTheme(),
      darkTheme: buildUniTheme(),
      themeMode: ThemeMode.dark,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('My Team shows next opponent and hides points/prices',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const MyTeamTab()));
    await tester.pumpAndSettle();

    expect(find.text('B33 (H)'), findsWidgets);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('V'), findsOneWidget);
    expect(find.textContaining('£'), findsNothing);
    expect(find.text('PTS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a player opens the action sheet', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const MyTeamTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('(GK) Alpha Keeper'));
    await tester.pumpAndSettle();

    expect(find.text('Alpha Keeper'), findsOneWidget);
    expect(find.text('Make captain'), findsOneWidget);
    expect(find.text('Make vice-captain'), findsOneWidget);
    expect(find.text('Player info'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('captain change is staged until Save team', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const MyTeamTab()));
    await tester.pumpAndSettle();

    expect(find.text('Save team'), findsNothing);

    await tester.tap(find.text('(GK) Alpha Keeper'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make captain'));
    await tester.pumpAndSettle();

    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(find.text('Save team'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a bench player onto a starter stages a swap',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const MyTeamTab()));
    await tester.pumpAndSettle();

    final from = tester.getCenter(find.text('(GK) Lima Keeper'));
    final to = tester.getCenter(find.text('(GK) Alpha Keeper'));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(to);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(find.text('Save team'), findsOneWidget);
    // Lima moved up to the GK row, Alpha moved down to the bench.
    expect(
      tester.getTopLeft(find.text('(GK) Lima Keeper')).dy,
      lessThan(tester.getTopLeft(find.text('(GK) Alpha Keeper')).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Team fits a 320px phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const MyTeamTab()));
    await tester.pumpAndSettle();

    expect(find.text('(GK) Alpha Keeper'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Team fits a short 320x568 screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const MyTeamTab()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Points fits a short 320x568 screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const PointsTab()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Points fits a 320px phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const PointsTab()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Transfers fits a 320px phone without overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const TransfersTab()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('replacement screen fits a 320px phone', (tester) async {
    tester.view.physicalSize = const Size(320, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const TransfersTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('(GK) Alpha Keeper'));
    await tester.pumpAndSettle();

    expect(find.text('Replace Alpha Keeper'), findsOneWidget);
    expect(find.text('In squad'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Points doubles the captain and totals the XI', (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const PointsTab()));
    await tester.pumpAndSettle();

    // Last finished GW is 3; 11 starters x 2 points = 22, captain +2 = 24.
    expect(find.text('Gameweek 3'), findsOneWidget);
    expect(find.text('GW3 POINTS'), findsOneWidget);
    expect(find.text('24'), findsWidgets);
    expect(find.text('18.5'), findsOneWidget);
    expect(find.text('x2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Points opens on the last scored GW while the live one is empty',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final starters = _squad().starters;
    await tester.pumpWidget(
      _scope(
        const PointsTab(),
        gw: _liveGw(),
        // The live GW4 has no minutes yet; only the finished GW3 does.
        statsFor: (id) => id == 'g0'
            ? {for (final p in starters) p.player.id: _stat('g0', p.player.id)}
            : const {},
      ),
    );
    await tester.pumpAndSettle();

    // It must not open on the empty live gameweek showing all zeros.
    expect(find.text('Gameweek 3'), findsOneWidget);
    expect(find.text('Gameweek 4'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Points opens on the live GW once its matches have started',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final starters = _squad().starters;
    await tester.pumpWidget(
      _scope(
        const PointsTab(),
        gw: _liveGw(),
        statsFor: (id) => id == 'g4'
            ? {for (final p in starters) p.player.id: _stat('g4', p.player.id)}
            : const {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gameweek 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Points selector can jump back to the first gameweek',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final starters = _squad().starters;
    await tester.pumpWidget(
      _scope(
        const PointsTab(),
        gws: [_firstGw(), _finishedGw(), _liveGw()],
        statsFor: (id) => id == 'gw1'
            ? {for (final p in starters) p.player.id: _stat('gw1', p.player.id)}
            : const {},
      ),
    );
    await tester.pumpAndSettle();

    // Opens on the last scored GW (3); the selector lists every gameweek.
    expect(find.text('Gameweek 3'), findsOneWidget);

    await tester.tap(find.text('Gameweek 3'));
    await tester.pumpAndSettle();
    expect(find.text('Gameweek 1'), findsOneWidget);
    expect(find.text('Gameweek 4'), findsOneWidget);

    await tester.tap(find.text('Gameweek 1'));
    await tester.pumpAndSettle();

    expect(find.text('Gameweek 1'), findsOneWidget);
    expect(find.text('GW1 POINTS'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a Points player shows the stat breakdown',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const PointsTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('(GK) Alpha Keeper'));
    await tester.pumpAndSettle();

    expect(find.text('Minutes'), findsOneWidget);
    expect(find.text('Clean sheet'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a transfer player opens the replacement screen',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const TransfersTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('(GK) Alpha Keeper'));
    await tester.pumpAndSettle();

    expect(find.text('Replace Alpha Keeper'), findsOneWidget);
    expect(find.text('Search by name'), findsOneWidget);
    expect(find.text('Reset filters'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Transfers shows price movement, bank and deadline panel',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_scope(const TransfersTab()));
    await tester.pumpAndSettle();

    expect(find.text('£7.5'), findsWidgets); // bank cell + value
    expect(find.text('+0.1'), findsWidgets);
    expect(find.text('-0.1'), findsWidgets);
    expect(find.text('FREE'), findsOneWidget);
    expect(find.text('COST'), findsOneWidget);
    expect(find.text('BANK'), findsOneWidget);
    expect(find.text('DEADLINE'), findsOneWidget);
    expect(find.text('Stage a transfer first'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a transfer refresh drops the sold player in My Team',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Proof of the bug: the first render stages the pre-transfer lineup; when
    // the squad changes underneath (a transfer), My Team used to keep that
    // stale lineup — still showing the sold player — because it looked "dirty".
    final holder = _SquadHolder(_squad());
    final base = _squad();
    final current = _gw();
    final last = _finishedGw();
    final container = ProviderContainer(overrides: [
      uniSquadProvider.overrideWith((ref) async => holder.value),
      uniGameweeksProvider.overrideWith((ref) async => [last, current]),
      uniCurrentGameweekProvider.overrideWith((ref) async => current),
      uniLastFinishedGameweekProvider.overrideWith((ref) async => last),
      uniGwSummaryProvider.overrideWith(
          (ref, id) async => const UniGwSummary(
                managers: 2,
                avgPoints: 18.5,
                topPoints: 24,
              )),
      uniNextOpponentsProvider.overrideWith((ref) async => _opponents()),
      uniClubDifficultyProvider.overrideWith((ref) async => _difficulty()),
      uniPlayersProvider.overrideWith(
          (ref) async => base.players.map((p) => p.player).toList()),
      uniPlayerTotalsProvider.overrideWith((ref) async => const {}),
      uniOwnershipProvider.overrideWith((ref) async => const {}),
      uniPlayerStatsProvider.overrideWith((ref, id) async => const {}),
      uniTransfersProvider.overrideWith((ref, id) async => const <UniTransfer>[]),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildUniTheme(),
          darkTheme: buildUniTheme(),
          themeMode: ThemeMode.dark,
          home: const Scaffold(body: MyTeamTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('(FWD) Oscar Front'), findsOneWidget);

    // A transfer is confirmed elsewhere: the squad swaps the bench FWD.
    holder.value = _swappedSquad();
    container.invalidate(uniSquadProvider);
    await tester.pumpAndSettle();

    expect(find.text('(FWD) Oscar Front'), findsNothing);
    expect(find.text('(FWD) Rafael Front'), findsOneWidget);
    expect(find.text('Save team'), findsNothing); // no phantom unsaved edits
    expect(tester.takeException(), isNull);
  });
}
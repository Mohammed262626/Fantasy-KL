import 'package:fantasy_kl/core/lineup.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> squadOf(int n) => {for (var i = 0; i < n; i++) 'p$i'};

List<Map<String, dynamic>> rowsFor(List<String> starters, List<String> bench) => [
      for (var i = 0; i < starters.length; i++)
        {'player_id': starters[i], 'is_starter': true, 'slot': i + 1},
      for (var i = 0; i < bench.length; i++)
        {'player_id': bench[i], 'is_starter': false, 'slot': i + 1},
    ];

void main() {
  final starters = List.generate(11, (i) => 'p$i');
  final bench = List.generate(4, (i) => 'p${11 + i}');
  final squad = squadOf(15);

  test('parses a complete lineup', () {
    final draft = LineupDraft.fromRows(
      rowsFor(starters, bench),
      squadIds: squad,
      captain: 'p0',
      vice: 'p1',
      chip: 'wildcard',
    );

    expect(draft, isNotNull);
    expect(draft!.starters, starters);
    expect(draft.bench, bench);
    expect(draft.captain, 'p0');
    expect(draft.vice, 'p1');
    expect(draft.chip, 'wildcard');
    expect(draft.allIds.length, 15);
  });

  test('rejects missing slots', () {
    final rows = rowsFor(starters, bench.sublist(0, 3));
    expect(LineupDraft.fromRows(rows, squadIds: squad), isNull);
  });

  test('rejects a slot older than the pitch range', () {
    final rows = rowsFor(starters, bench)
      ..removeWhere((r) => r['player_id'] == 'p10')
      ..add({'player_id': 'p10', 'is_starter': true, 'slot': 12});
    expect(LineupDraft.fromRows(rows, squadIds: squad), isNull);
  });

  test('rejects duplicate slots', () {
    final rows = rowsFor(starters, bench)
      ..removeWhere((r) => r['player_id'] == 'p1')
      ..add({'player_id': 'p1', 'is_starter': true, 'slot': 1});
    expect(LineupDraft.fromRows(rows, squadIds: squad), isNull);
  });

  test('rejects a player who left the squad', () {
    final rows = rowsFor(starters, bench);
    final withoutP5 = squad.difference({'p5'});
    expect(LineupDraft.fromRows(rows, squadIds: withoutP5), isNull);
  });

  test('rejects the same player twice', () {
    final rows = rowsFor(starters, bench)
      ..removeWhere((r) => r['player_id'] == 'p14')
      ..add({'player_id': 'p0', 'is_starter': false, 'slot': 4});
    expect(LineupDraft.fromRows(rows, squadIds: squad), isNull);
  });

  test('rejects a captain who is not a starter', () {
    expect(
      LineupDraft.fromRows(rowsFor(starters, bench),
          squadIds: squad, captain: 'p11'),
      isNull,
    );
    expect(
      LineupDraft.fromRows(rowsFor(starters, bench),
          squadIds: squad, captain: 'p0', vice: 'p11'),
      isNull,
    );
  });

  test('fingerprint changes when players change', () {
    final a = LineupDraft.fromRows(rowsFor(starters, bench), squadIds: squad)!;
    final swapped = [...starters];
    swapped[0] = 'p1';
    swapped[1] = 'p0';
    final b = LineupDraft.fromRows(rowsFor(swapped, bench), squadIds: squad)!;
    expect(a.fingerprint, isNot(b.fingerprint));
  });
}
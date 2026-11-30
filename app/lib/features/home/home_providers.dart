import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models.dart';
import '../pitch/pitch_providers.dart';

/// One leaderboard row (public `leaderboard` view).
class LBRow {
  final String entryId;
  final String userId;
  final String displayName;
  final String teamName;
  final String batch;
  final int totalPoints;
  final int overallRank;

  LBRow({
    required this.entryId,
    required this.userId,
    required this.displayName,
    required this.teamName,
    required this.batch,
    required this.totalPoints,
    required this.overallRank,
  });

  factory LBRow.fromJson(Map<String, dynamic> j) => LBRow(
        entryId: j['entry_id'] as String,
        userId: j['user_id'] as String,
        displayName: (j['display_name'] ?? '') as String,
        teamName: (j['team_name'] ?? '') as String,
        batch: (j['batch'] ?? '') as String,
        totalPoints: ((j['total_points'] ?? 0) as num).toInt(),
        overallRank: ((j['overall_rank'] ?? 0) as num).toInt(),
      );
}

/// My score in the latest published gameweek.
class GwResult {
  final FGameweek gameweek;
  final int basePoints;
  final int totalPoints;

  GwResult({required this.gameweek, required this.basePoints, required this.totalPoints});
}

/// A fixture row joined with both team names (client-side join).
class FFixture {
  final String id;
  final String homeName;
  final String homeShort;
  final String awayName;
  final String awayShort;
  final DateTime kickoffAt;
  final String venue;
  final String status;
  final int? homeGoals;
  final int? awayGoals;

  FFixture({
    required this.id,
    required this.homeName,
    required this.homeShort,
    required this.awayName,
    required this.awayShort,
    required this.kickoffAt,
    required this.venue,
    required this.status,
    this.homeGoals,
    this.awayGoals,
  });

  factory FFixture.fromJson(Map<String, dynamic> f, Map<String, Map<String, dynamic>> teams) {
    final home = teams[f['home_team_id']] ?? const {};
    final away = teams[f['away_team_id']] ?? const {};
    return FFixture(
      id: f['id'] as String,
      homeName: (home['name'] ?? '') as String,
      homeShort: (home['short_code'] ?? '') as String,
      awayName: (away['name'] ?? '') as String,
      awayShort: (away['short_code'] ?? '') as String,
      kickoffAt: DateTime.parse(f['kickoff_at'] as String),
      venue: (f['venue'] ?? '') as String,
      status: (f['status'] ?? 'scheduled') as String,
      homeGoals: (f['home_goals'] as num?)?.toInt(),
      awayGoals: (f['away_goals'] as num?)?.toInt(),
    );
  }
}

/// All gameweeks (small table — powers the season progress + deadline).
final gameweeksProvider = FutureProvider<List<FGameweek>>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db
      .from('gameweeks')
      .select('id, number, title, deadline_at, is_published, published_at')
      .order('number', ascending: true);
  return rows.map((j) => FGameweek.fromJson(j)).toList();
});

/// Global leaderboard, sorted by rank.
final leaderboardProvider = FutureProvider<List<LBRow>>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db
      .from('leaderboard')
      .select('entry_id, user_id, display_name, batch, team_name, total_points, overall_rank')
      .order('overall_rank', ascending: true);
  return rows.map((j) => LBRow.fromJson(j)).toList();
});

/// My own profile row (for the avatar initials / display name).
final myProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final db = ref.read(dbProvider);
  final uid = db.auth.currentUser?.id;
  if (uid == null) return null;
  final rows = await db.from('profiles').select('id, username, display_name, batch').eq('id', uid);
  return rows.isEmpty ? null : rows.first;
});

/// Fixtures of one gameweek, with team names joined client-side.
final gwFixturesProvider = FutureProvider.family<List<FFixture>, String>((ref, gwId) async {
  if (gwId.isEmpty) return const [];
  final db = ref.read(dbProvider);
  final fx = await db
      .from('fixtures')
      .select('id, kickoff_at, venue, status, home_team_id, away_team_id, home_goals, away_goals')
      .eq('gameweek_id', gwId)
      .order('kickoff_at', ascending: true);
  if (fx.isEmpty) return const [];
  final teams = await db.from('real_teams').select('id, name, short_code');
  final tmap = <String, Map<String, dynamic>>{
    for (final t in teams) (t['id'] as String): t,
  };
  return fx.map((f) => FFixture.fromJson(f, tmap)).toList();
});

/// My result in the latest *published* gameweek (null before any publish).
final latestGwResultProvider = FutureProvider<GwResult?>((ref) async {  final gws = await ref.watch(gameweeksProvider.future);
  FGameweek? latest;
  for (final g in gws) {
    if (g.isPublished) latest = g;
  }
  if (latest == null) return null;
  final entry = await ref.watch(entryProvider.future);
  if (entry == null) return null;
  final db = ref.read(dbProvider);
  final rows = await db
      .from('entry_gameweek_results')
      .select('entry_id, gameweek_id, base_points, total_points')
      .eq('entry_id', entry.id)
      .eq('gameweek_id', latest.id)
      .limit(1);
  if (rows.isEmpty) return null;
  final r = rows.first;
  return GwResult(
    gameweek: latest,
    basePoints: ((r['base_points'] ?? 0) as num).toInt(),
    totalPoints: ((r['total_points'] ?? 0) as num).toInt(),
  );
});

/// Average score of *every* entry in the latest published gameweek.
///
/// Powers the `+N عن المعدل` delta on the stats row. Deliberately null when
/// fewer than two entries have a result — a delta against yourself is
/// meaningless, and the cell then shows `—`.
final gwAverageProvider = FutureProvider<double?>((ref) async {
  final last = await ref.watch(latestGwResultProvider.future);
  if (last == null) return null;
  final db = ref.read(dbProvider);
  final rows = await db
      .from('entry_gameweek_results')
      .select('total_points')
      .eq('gameweek_id', last.gameweek.id);
  if (rows.length < 2) return null;
  var sum = 0;
  for (final r in rows) {
    sum += ((r['total_points'] ?? 0) as num).toInt();
  }
  return sum / rows.length;
});

/// My saved lineup row for the current gameweek (captain info).
final myLineupProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final gw = await ref.watch(currentGameweekProvider.future);
  final entry = await ref.watch(entryProvider.future);
  if (gw == null || entry == null) return null;
  final db = ref.read(dbProvider);
  final rows = await db
      .from('lineups')
      .select('id, captain_player_id, vice_player_id, chip')
      .eq('entry_id', entry.id)
      .eq('gameweek_id', gw.id)
      .limit(1);
  return rows.isEmpty ? null : rows.first;
});
/// How my overall rank moved with the latest published gameweek.
///
/// Real FPL behaviour: the standing *before* the newest gameweek is rebuilt by
/// subtracting each manager's most recent gameweek score from their season
/// total, then compared with the standing after it. That yields the ▲/▼ arrow
/// shown next to the rank. Null until a gameweek has been published and the
/// entry has a result, so the UI can simply hide it.
class RankMove {
  const RankMove({required this.delta, required this.fromRank, required this.toRank});

  /// Positive = climbed `delta` places, negative = dropped.
  final int delta;
  final int fromRank;
  final int toRank;

  bool get climbed => delta > 0;
}

final rankMoveProvider = FutureProvider<RankMove?>((ref) async {
  final result = await ref.watch(latestGwResultProvider.future);
  if (result == null) return null;

  final lb = await ref.watch(leaderboardProvider.future);
  if (lb.length < 2) return null;

  final uid = ref.read(dbProvider).auth.currentUser?.id;
  LBRow? me;
  for (final r in lb) {
    if (r.userId == uid) me = r;
  }
  if (me == null || me.overallRank <= 0) return null;

  final db = ref.read(dbProvider);
  final rows = await db
      .from('entry_gameweek_results')
      .select('entry_id, total_points')
      .eq('gameweek_id', result.gameweek.id);

  final lastPoints = <String, int>{};
  for (final r in rows) {
    lastPoints[r['entry_id'] as String] = ((r['total_points'] ?? 0) as num).toInt();
  }

  // season total before the newest gameweek
  int before(LBRow r) => r.totalPoints - (lastPoints[r.entryId] ?? 0);

  final myBefore = before(me);
  var ahead = 0;
  for (final r in lb) {
    if (r.entryId == me.entryId) continue;
    if (before(r) > myBefore) ahead++;
  }
  final fromRank = ahead + 1;

  return RankMove(
    delta: fromRank - me.overallRank,
    fromRank: fromRank,
    toRank: me.overallRank,
  );
});

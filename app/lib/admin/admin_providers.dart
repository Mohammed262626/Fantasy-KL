import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final adminClientProvider =
    Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// Emits the initial session immediately, then every auth change.
final adminSessionProvider = StreamProvider<Session?>((ref) {
  final auth = Supabase.instance.client.auth;
  return Stream<Session?>.multi((controller) {
    controller.add(auth.currentSession);
    final sub = auth.onAuthStateChange.listen((event) {
      controller.add(event.session);
    });
    controller.onCancel = sub.cancel;
  });
});

final adminProfileProvider =
    FutureProvider<Map<String, dynamic>?>((ref) async {
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return null;
  final rows = await Supabase.instance.client
      .from('profiles')
      .select('id, username, display_name, role, batch')
      .eq('id', uid)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

final adminGameweeksProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final rows = await Supabase.instance.client
      .from('gameweeks')
      .select(
          'id, number, title, starts_at, deadline_at, is_published, published_at, lock_free_transfers')
      .order('number', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

final adminTeamsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final rows = await Supabase.instance.client
      .from('real_teams')
      .select('id, name, short_code')
      .order('name', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

final adminPlayersProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final rows = await Supabase.instance.client
      .from('players')
      .select('id, name, position, price, status, team_id')
      .order('name', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

final adminFixturesProvider = FutureProvider.family<List<Map<String, dynamic>>,
    String>((ref, gameweekId) async {
  final rows = await Supabase.instance.client
      .from('fixtures')
      .select(
          'id, gameweek_id, home_team_id, away_team_id, kickoff_at, venue, status, home_goals, away_goals')
      .eq('gameweek_id', gameweekId)
      .order('kickoff_at', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

final adminEntryCountProvider = FutureProvider<int>((ref) async {
  final rows = await Supabase.instance.client
      .from('leaderboard')
      .select('entry_id');
  return rows.length;
});

/// Players of both teams in a fixture, merged with the stats entered for it.
final adminFixtureStatsProvider = FutureProvider.family<List<Map<String, dynamic>>,
    String>((ref, fixtureId) async {
  final client = Supabase.instance.client;
  final fixtureRows = await client
      .from('fixtures')
      .select('id, home_team_id, away_team_id, gameweek_id')
      .eq('id', fixtureId)
      .limit(1);
  if (fixtureRows.isEmpty) return const [];
  final fixture = fixtureRows.first;

  final players = await client
      .from('players')
      .select('id, name, position, team_id')
      .inFilter('team_id', [fixture['home_team_id'], fixture['away_team_id']])
      .order('name', ascending: true);
  final stats = await client
      .from('player_gameweek_stats')
      .select(
          'player_id, played, was_starter, goals, own_goals, assists, saves, conceded, yellow_cards, red_cards, motm')
      .eq('fixture_id', fixtureId);

  final byPlayer = <String, Map<String, dynamic>>{
    for (final s in stats) s['player_id'] as String: Map<String, dynamic>.from(s),
  };

  return players.map((p) {
    final merged = <String, dynamic>{
      'player_id': p['id'],
      'name': p['name'],
      'position': p['position'],
      'team_id': p['team_id'],
    }..addAll(byPlayer[p['id']] ?? const {});
    return merged;
  }).toList();
});

/// Currently selected gameweek (shared by dashboard/fixtures/stats).
class SelectedGw extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedGwProvider =
    NotifierProvider<SelectedGw, String?>(SelectedGw.new);

Map<String, dynamic>? resolveGw(
    List<Map<String, dynamic>> gameweeks, String? selectedId) {
  if (gameweeks.isEmpty) return null;
  if (selectedId != null) {
    for (final gw in gameweeks) {
      if (gw['id'] == selectedId) return gw;
    }
  }
  // Default: the newest unpublished gameweek, else the last one.
  for (final gw in gameweeks.reversed) {
    if (gw['is_published'] != true) return gw;
  }
  return gameweeks.last;
}
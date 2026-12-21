import 'package:flutter_riverpod/flutter_riverpod.dart';
// StateProvider lives in the legacy library as of Riverpod 3.
import 'package:flutter_riverpod/legacy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin panel data layer — talks to the university game (`uni_*`) tables and
/// RPCs. The old paper-game compatibility views (`gameweeks`, `players`, …) are
/// intentionally not used here: they mirror a different dataset.
final adminClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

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

final adminProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return null;
  final rows = await Supabase.instance.client
      .from('profiles')
      .select('id, username, display_name, role, batch')
      .eq('id', uid)
      .limit(1);
  return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
});

// ---------------------------------------------------------------- Gameweeks

final adminGameweeksProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final rows = await Supabase.instance.client
      .from('uni_gameweeks')
      .select('id, number, deadline, is_finished, is_current, transfers_locked')
      .order('number', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

// ------------------------------------------------------------ Clubs/players

final adminClubsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final rows = await Supabase.instance.client
      .from('uni_clubs')
      .select('id, name, short_name, color')
      .order('name', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

final adminPlayersProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final rows = await Supabase.instance.client
      .from('uni_players')
      .select(
        'id, club_id, name, position, price, photo_url, is_active, status, news, status_note, return_gameweek',
      )
      .order('name', ascending: true);
  return rows.map(Map<String, dynamic>.from).toList();
});

// -------------------------------------------------------- Fixtures / stages

final adminFixturesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
      ref,
      gameweekId,
    ) async {
      final rows = await Supabase.instance.client
          .from('uni_fixtures')
          .select(
            'id, gameweek_id, home_club_id, away_club_id, kickoff_at, venue, status, home_goals, away_goals, referee',
          )
          .eq('gameweek_id', gameweekId)
          .order('kickoff_at', ascending: true);
      return rows.map(Map<String, dynamic>.from).toList();
    });

/// Fixture id → workflow stage (`scheduled`, `lineups`, `live`, `review`,
/// `published`) resolved by the server from the match timeline.
final adminMatchStagesProvider =
    FutureProvider.family<Map<String, String>, String>((ref, gameweekId) async {
      final rows = await Supabase.instance.client
          .from('uni_match_overview')
          .select('fixture_id, stage')
          .eq('gameweek_id', gameweekId);
      return {
        for (final r in rows)
          (r['fixture_id'] as String): (r['stage'] ?? '').toString(),
      };
    });

// --------------------------------------------------------- Match editor

/// A single fixture with both clubs embedded (admin match editor header).
final adminFixtureProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((
      ref,
      fixtureId,
    ) async {
      final row = await Supabase.instance.client
          .from('uni_fixtures')
          .select(
            '*, home_club:uni_clubs!uni_fixtures_home_club_id_fkey(*), '
            'away_club:uni_clubs!uni_fixtures_away_club_id_fkey(*)',
          )
          .eq('id', fixtureId)
          .maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row);
    });

/// The workflow state of one fixture (`uni_match_state`).
final adminMatchStateProvider =
    FutureProvider.family<Map<String, dynamic>?, String>((
      ref,
      fixtureId,
    ) async {
      final row = await Supabase.instance.client
          .from('uni_match_state')
          .select('fixture_id, phase, clock, is_published')
          .eq('fixture_id', fixtureId)
          .maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row);
    });

/// The two XIs and benches of one fixture, joined to their players.
final adminMatchLineupsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
      ref,
      fixtureId,
    ) async {
      final rows = await Supabase.instance.client
          .from('uni_match_lineups')
          .select(
            '*, player:uni_players!uni_match_lineups_player_id_fkey(id, name, position, club_id)',
          )
          .eq('fixture_id', fixtureId)
          .order('is_starter', ascending: false)
          .order('slot');
      return rows.map(Map<String, dynamic>.from).toList();
    });

/// The event timeline of one fixture, oldest first.
final adminMatchEventsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
      ref,
      fixtureId,
    ) async {
      final rows = await Supabase.instance.client
          .from('uni_match_events')
          .select(
            '*, player:uni_players!uni_match_events_player_id_fkey(id, name, position), '
            'assist:uni_players!uni_match_events_assist_player_id_fkey(id, name), '
            'sub_in:uni_players!uni_match_events_sub_in_player_id_fkey(id, name)',
          )
          .eq('fixture_id', fixtureId)
          .order('minute')
          .order('created_at');
      return rows.map(Map<String, dynamic>.from).toList();
    });

// ------------------------------------------------------------- Dashboard KPIs

final adminManagerCountProvider = FutureProvider<int>((ref) async {
  final rows = await Supabase.instance.client
      .from('profiles')
      .select('id')
      .eq('role', 'manager');
  return rows.length;
});

/// Total squads in the game (standings cover every manager).
final adminSquadCountProvider = FutureProvider<int>((ref) async {
  final rows = await Supabase.instance.client.rpc('uni_general_standings');
  return (rows as List).length;
});

// ------------------------------------------------------------ Player stats

/// Player stats for a gameweek, keyed by player id. Stats are per gameweek,
/// not per fixture.
final adminPlayerStatsProvider =
    FutureProvider.family<Map<String, Map<String, dynamic>>, String>((
      ref,
      gameweekId,
    ) async {
      final rows = await Supabase.instance.client
          .from('uni_player_stats')
          .select(
            'id, gameweek_id, player_id, minutes, goals, assists, clean_sheet, yellow_cards, red_cards, points',
          )
          .eq('gameweek_id', gameweekId);
      return {
        for (final r in rows)
          (r['player_id'] as String): Map<String, dynamic>.from(r),
      };
    });

// ------------------------------------------------------------------ News

final adminPostsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final rows = await Supabase.instance.client
      .from('uni_posts')
      .select('id, title, body, image_url, is_pinned, created_at')
      .order('is_pinned', ascending: false)
      .order('created_at', ascending: false);
  return rows.map(Map<String, dynamic>.from).toList();
});

// --------------------------------------------------------------- Reports

/// Search query for Admin > Reports (reporter email or team name).
final adminReportsSearchProvider = StateProvider<String>((ref) => '');

/// Reports with the reporter's team name (server RPC), newest first.
/// `adminReportsSearchProvider` filters by reporter email or team name.
final adminReportsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final query = ref.watch(adminReportsSearchProvider).trim();
  final rows = await Supabase.instance.client.rpc(
    'uni_admin_reports',
    params: {'p_limit': 500, 'p_search': query.isEmpty ? null : query},
  );
  return (rows as List? ?? const [])
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList();
});

// -------------------------------------------------------------- Managers

/// Search query for Admin > Managers (email or team name).
final adminManagersSearchProvider = StateProvider<String>((ref) => '');

/// Managers with email, team name and a `pending_reset` flag (server RPC).
/// `adminManagersSearchProvider` filters by email or team name.
final adminManagersProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final query = ref.watch(adminManagersSearchProvider).trim();
  final rows = await Supabase.instance.client.rpc(
    'uni_admin_managers',
    params: {'p_limit': 1000, 'p_search': query.isEmpty ? null : query},
  );
  return (rows as List? ?? const [])
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList();
});

/// Issues a one-time temporary password for a manager (server RPC).
typedef AdminPasswordResetSender = Future<String> Function(String userId);

final adminPasswordResetSenderProvider = Provider<AdminPasswordResetSender>((
  ref,
) {
  return (userId) async {
    final value = await Supabase.instance.client.rpc(
      'uni_admin_reset_password',
      params: {'p_user_id': userId},
    );
    return (value as String?) ?? '';
  };
});

/// Currently selected gameweek (shared by all sections).
class SelectedGw extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedGwProvider = NotifierProvider<SelectedGw, String?>(
  SelectedGw.new,
);

Map<String, dynamic>? resolveGw(
  List<Map<String, dynamic>> gameweeks,
  String? selectedId,
) {
  if (gameweeks.isEmpty) return null;
  if (selectedId != null) {
    for (final gw in gameweeks) {
      if (gw['id'] == selectedId) return gw;
    }
  }
  // Default: the open (current) gameweek, else the newest unfinished one.
  for (final gw in gameweeks) {
    if (gw['is_current'] == true) return gw;
  }
  for (final gw in gameweeks.reversed) {
    if (gw['is_finished'] != true) return gw;
  }
  return gameweeks.last;
}

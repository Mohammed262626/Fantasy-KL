// Riverpod providers for the University Fantasy League app.

import 'package:flutter_riverpod/flutter_riverpod.dart';
// StateProvider lives in the legacy library as of Riverpod 3.
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';

final uniDbProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final uniEmailProvider = Provider<String>((ref) {
  return ref.watch(uniDbProvider).auth.currentUser?.email ?? '—';
});

/// The manager's club name (auth metadata until profiles land).
final uniTeamNameProvider = Provider<String>((ref) {
  final user = ref.watch(uniDbProvider).auth.currentUser;
  final meta = user?.userMetadata ?? const {};
  final name = ((meta['team_name'] ?? meta['display_name'] ?? '') as String)
      .trim();
  return name.isEmpty ? 'My Club' : name;
});

// ---------------------------------------------------------------- game data

final uniClubsProvider = FutureProvider<List<UniClub>>((ref) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_clubs')
      .select()
      .order('short_name');
  return rows
      .map((j) => UniClub.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

final uniPlayersProvider = FutureProvider<List<UniPlayer>>((ref) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_players')
      .select('*, uni_clubs(*)')
      .eq('is_active', true)
      .order('price', ascending: false);
  return rows
      .map((j) => UniPlayer.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

final uniGameweeksProvider = FutureProvider<List<UniGameweek>>((ref) async {
  final client = ref.watch(uniDbProvider);
  // Open the gameweek whose deadline has just passed before reading the
  // calendar, so the transfer window reflects reality without waiting for the
  // systemd timer or an admin to finish the previous gameweek.
  try {
    await client.rpc('uni_advance_gameweeks');
  } catch (_) {
    // Non-fatal: an edit or the timer advances the calendar too.
  }
  final rows = await client.from('uni_gameweeks').select().order('number');
  return rows
      .map((j) => UniGameweek.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

final uniCurrentGameweekProvider = FutureProvider<UniGameweek?>((ref) async {
  final gws = await ref.watch(uniGameweeksProvider.future);
  if (gws.isEmpty) return null;
  for (final g in gws) {
    if (g.isCurrent) return g;
  }
  return gws.last;
});

/// Maximum players allowed from each club, computed by the server:
/// 4 normally, or 6 for the two finalists in the final round.
/// Empty map (and the 4-player fallback) when offline or unavailable.
final uniClubLimitsProvider = FutureProvider<Map<String, int>>((ref) async {
  try {
    final rows = await ref.watch(uniDbProvider).rpc('uni_club_limits');
    final limits = <String, int>{};
    for (final row in (rows as List? ?? const [])) {
      final m = (row as Map).cast<String, dynamic>();
      final clubId = m['club_id'] as String?;
      final max = m['max_players'];
      if (clubId != null && max is num) limits[clubId] = max.toInt();
    }
    return limits;
  } catch (_) {
    return const {};
  }
});

/// Last gameweek whose results are in (Points tab).
final uniLastFinishedGameweekProvider = FutureProvider<UniGameweek?>((
  ref,
) async {
  final gws = await ref.watch(uniGameweeksProvider.future);
  UniGameweek? last;
  for (final g in gws) {
    if (g.isFinished) last = g;
  }
  return last;
});

/// The in-progress gameweek: its deadline has passed but it is not yet
/// scored. Points read from it are live/provisional.
final uniLiveGameweekProvider = FutureProvider<UniGameweek?>((ref) async {
  final gws = await ref.watch(uniGameweeksProvider.future);
  UniGameweek? live;
  for (final g in gws) {
    if (g.isLive) live = g;
  }
  return live;
});

/// Opponent short code + home/away for every club in the current gameweek.
typedef UniOpponent = ({String shortName, bool home});

final uniNextOpponentsProvider = FutureProvider<Map<String, UniOpponent>>((
  ref,
) async {
  final gw = await ref.watch(uniCurrentGameweekProvider.future);
  if (gw == null) return const {};
  final fixtures = await ref.watch(uniFixturesProvider(gw.id).future);
  return {
    for (final f in fixtures)
      f.homeClubId: (shortName: f.awayClub?.shortName ?? '—', home: true),
    for (final f in fixtures)
      f.awayClubId: (shortName: f.homeClub?.shortName ?? '—', home: false),
  };
});

/// 1 = easy (green), 2 = medium (amber), 3 = hard (red).
/// Derived from each club's average player price — no extra table needed.
final uniClubDifficultyProvider = FutureProvider<Map<String, int>>((ref) async {
  final players = await ref.watch(uniPlayersProvider.future);
  final sums = <String, (double sum, int count)>{};
  for (final p in players) {
    final prev = sums[p.clubId] ?? (0.0, 0);
    sums[p.clubId] = (prev.$1 + p.price, prev.$2 + 1);
  }
  final avgs = {for (final e in sums.entries) e.key: e.value.$1 / e.value.$2};
  final sorted = avgs.entries.toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  final n = sorted.length;
  if (n == 0) return const {};
  return {
    for (var i = 0; i < n; i++) sorted[i].key: ((i * 3) ~/ n + 1).clamp(1, 3),
  };
});

// ------------------------------------------------------------------ squads

/// The signed-in manager's squad, or null when none exists yet.
/// This is the read model the router uses to force squad selection.
final uniSquadProvider = FutureProvider<UniSquad?>((ref) async {
  final db = ref.watch(uniDbProvider);
  final uid = db.auth.currentUser?.id;
  if (uid == null) return null;

  final rows = await db
      .from('uni_squads')
      .select('*, uni_squad_players(*, uni_players(*, uni_clubs(*)))')
      .eq('user_id', uid)
      .limit(1);

  if (rows.isEmpty) return null;
  return UniSquad.fromJson((rows.first as Map).cast<String, dynamic>());
});

final uniHasSquadProvider = Provider<bool>((ref) {
  final async = ref.watch(uniSquadProvider);
  return async.hasValue && async.value != null;
});

// ---------------------------------------------------------------- fixtures

final uniFixturesProvider = FutureProvider.family<List<UniFixture>, String>((
  ref,
  gameweekId,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_fixtures')
      .select(
        '*, home_club:uni_clubs!uni_fixtures_home_club_id_fkey(*), '
        'away_club:uni_clubs!uni_fixtures_away_club_id_fkey(*)',
      )
      .eq('gameweek_id', gameweekId)
      .order('kickoff_at');
  return rows
      .map((j) => UniFixture.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// Derived match workflow stage (scheduled/lineups/live/review/published)
/// keyed by fixture id, for one gameweek. Server-computed by `uni_match_stage`.
final uniMatchStagesProvider =
    FutureProvider.family<Map<String, String>, String>((ref, gameweekId) async {
      final rows = await ref
          .watch(uniDbProvider)
          .from('uni_match_overview')
          .select('fixture_id, stage')
          .eq('gameweek_id', gameweekId);
      return {
        for (final r in rows)
          (r['fixture_id'] as String): (r['stage'] as String),
      };
    });

/// How many rows a list screen loads at a time. "Load more" grows the window,
/// so opening a screen fetches one page instead of the whole table.
const int uniListPageSize = 30;

/// The current window size for Admin > Reports.
final uniReportsPageProvider = StateProvider<int>((ref) => uniListPageSize);

/// Admin > Reports: user-submitted problem reports, newest first.
final uniReportsProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final limit = ref.watch(uniReportsPageProvider);
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_reports')
      .select()
      .order('created_at', ascending: false)
      .limit(limit);
  return rows.map((r) => (r as Map).cast<String, dynamic>()).toList();
});

/// Files a problem report on the server (More > Report a problem). Overridable
/// so widget tests do not need a live backend.
typedef UniReportSender =
    Future<void> Function({
      required String subject,
      required String message,
      String? appVersion,
      String? platform,
    });

final uniReportSenderProvider = Provider<UniReportSender>((ref) {
  final db = ref.watch(uniDbProvider);
  return ({
    required String subject,
    required String message,
    String? appVersion,
    String? platform,
  }) async {
    await db.rpc(
      'uni_submit_report',
      params: {
        'p_subject': subject,
        'p_message': message,
        'p_app_version': appVersion,
        'p_platform': platform,
      },
    );
  };
});

/// Opens an external URL — the WhatsApp chat. Overridable in tests.
typedef UniUrlOpener = Future<bool> Function(Uri uri);

final uniUrlOpenerProvider = Provider<UniUrlOpener>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

// -------------------------------------------------------- forgot password

/// True when an admin issued this manager a temporary password that has not
/// been replaced yet — the router then forces a password change.
final uniPasswordResetPendingProvider = FutureProvider<bool>((ref) async {
  final db = ref.watch(uniDbProvider);
  final uid = db.auth.currentUser?.id;
  if (uid == null) return false;
  final rows = await db
      .from('uni_password_resets')
      .select('id')
      .eq('user_id', uid)
      .isFilter('used_at', null)
      .limit(1);
  return rows.isNotEmpty;
});

/// Replaces the signed-in manager's password and clears the pending reset.
/// One seam for the change screen, overridable in tests.
typedef UniPasswordChanger = Future<void> Function(String newPassword);

final uniPasswordChangerProvider = Provider<UniPasswordChanger>((ref) {
  final db = ref.watch(uniDbProvider);
  return (newPassword) async {
    await db.auth.updateUser(UserAttributes(password: newPassword));
    await db.rpc('uni_password_reset_complete');
  };
});

/// The current window size for Admin > Managers.
final uniManagersPageProvider = StateProvider<int>((ref) => uniListPageSize);

/// Admin > Managers: managers, with a flag for a pending reset. Loaded a page
/// at a time; the pending-reset lookup only covers the managers in the window.
final uniManagersProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  final limit = ref.watch(uniManagersPageProvider);
  final db = ref.watch(uniDbProvider);
  final managers = await db
      .from('profiles')
      .select('id, username, display_name, batch, role')
      .eq('role', 'manager')
      .order('display_name')
      .limit(limit);
  final ids = managers.map((m) => m['id'] as String).toList();
  final pendingIds = <String>{};
  if (ids.isNotEmpty) {
    final pending = await db
        .from('uni_password_resets')
        .select('user_id')
        .isFilter('used_at', null)
        .inFilter('user_id', ids);
    pendingIds.addAll(pending.map((r) => r['user_id'] as String));
  }
  return managers
      .map(
        (m) =>
            Map<String, dynamic>.from(m as Map)
              ..['pending_reset'] = pendingIds.contains(m['id']),
      )
      .toList();
});

/// Issues a one-time temporary password for a manager (Admin > Managers).
/// Returns the plaintext password to show the admin exactly once.
typedef UniPasswordResetSender = Future<String> Function(String userId);

final uniPasswordResetSenderProvider = Provider<UniPasswordResetSender>((ref) {
  final db = ref.watch(uniDbProvider);
  return (userId) async {
    final value = await db.rpc(
      'uni_admin_reset_password',
      params: {'p_user_id': userId},
    );
    return (value as String?) ?? '';
  };
});

/// Admin audit trail for one fixture, newest first.
final uniMatchAuditProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
      ref,
      fixtureId,
    ) async {
      final rows = await ref
          .watch(uniDbProvider)
          .from('uni_admin_audit')
          .select()
          .eq('fixture_id', fixtureId)
          .order('created_at', ascending: false)
          .limit(100);
      return rows.map((r) => (r as Map).cast<String, dynamic>()).toList();
    });

// ------------------------------------------------------------------- stats

/// GW points keyed by player id.
final uniPlayerStatsProvider =
    FutureProvider.family<Map<String, UniPlayerStats>, String>((
      ref,
      gameweekId,
    ) async {
      final rows = await ref
          .watch(uniDbProvider)
          .from('uni_player_stats')
          .select()
          .eq('gameweek_id', gameweekId);
      return {
        for (final r in rows)
          (r['player_id'] as String): UniPlayerStats.fromJson(
            (r as Map).cast<String, dynamic>(),
          ),
      };
    });

/// Season aggregates (points/goals/assists/clean sheets) + form (last GW).
final uniPlayerTotalsProvider = FutureProvider<Map<String, UniPlayerTotals>>((
  ref,
) async {
  final gws = await ref.watch(uniGameweeksProvider.future);
  UniGameweek? last;
  for (final g in gws) {
    if (g.isFinished) last = g;
  }
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_player_stats')
      .select('player_id, gameweek_id, points, goals, assists, clean_sheet');
  final totals = <String, _TotalsBuilder>{};
  for (final raw in rows) {
    final r = (raw as Map).cast<String, dynamic>();
    final id = r['player_id'] as String;
    final b = totals.putIfAbsent(id, _TotalsBuilder.new);
    final pts = (r['points'] as num?)?.toInt() ?? 0;
    b.points += pts;
    b.goals += (r['goals'] as num?)?.toInt() ?? 0;
    b.assists += (r['assists'] as num?)?.toInt() ?? 0;
    if (r['clean_sheet'] == true) b.cleanSheets++;
    if (last != null && r['gameweek_id'] == last.id) b.form += pts;
  }
  return {
    for (final e in totals.entries)
      e.key: UniPlayerTotals(
        points: e.value.points,
        goals: e.value.goals,
        assists: e.value.assists,
        cleanSheets: e.value.cleanSheets,
        form: e.value.form,
      ),
  };
});

/// League-wide average / highest score for a finished gameweek.
final uniGwSummaryProvider = FutureProvider.family<UniGwSummary?, String>((
  ref,
  gameweekId,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .rpc('uni_gw_summary', params: {'p_gw': gameweekId});
  final list = (rows as List?) ?? const [];
  if (list.isEmpty) return const UniGwSummary(managers: 0);
  final r = (list.first as Map).cast<String, dynamic>();
  final managers = (r['managers'] as num?)?.toInt() ?? 0;
  return UniGwSummary(
    managers: managers,
    avgPoints: (r['avg_points'] as num?)?.toDouble(),
    topPoints: (r['top_points'] as num?)?.toInt(),
  );
});

/// How many squads own each player (percentage).
final uniOwnershipProvider = FutureProvider<Map<String, double>>((ref) async {
  final rows = await ref.watch(uniDbProvider).rpc('uni_player_ownership');
  final list = (rows as List?) ?? const [];
  return {
    for (final raw in list)
      if ((raw as Map)['player_id'] != null)
        raw['player_id'] as String:
            (raw['selected_pct'] as num?)?.toDouble() ?? 0,
  };
});

// ------------------------------------------------------------ squad history

/// A squad's frozen lineup for one (already started) gameweek, via the
/// `uni_squad_lineup` RPC. Rivals are readable once the deadline has passed.
final uniSquadPicksProvider =
    FutureProvider.family<List<UniPick>, ({String squadId, String gameweekId})>(
      (ref, key) async {
        final rows = await ref
            .watch(uniDbProvider)
            .rpc(
              'uni_squad_lineup',
              params: {'p_squad': key.squadId, 'p_gw': key.gameweekId},
            );
        return (rows as List)
            .map((j) => UniPick.fromJson((j as Map).cast<String, dynamic>()))
            .toList();
      },
    );

/// Every gameweek a squad has a frozen lineup for, with its points
/// (`uni_squad_weeks` RPC) — newest last.
final uniSquadWeeksProvider = FutureProvider.family<List<UniSquadWeek>, String>(
  (ref, squadId) async {
    final rows = await ref
        .watch(uniDbProvider)
        .rpc('uni_squad_weeks', params: {'p_squad': squadId});
    return (rows as List)
        .map((j) => UniSquadWeek.fromJson((j as Map).cast<String, dynamic>()))
        .toList();
  },
);

/// A rival's frozen lineup for one gameweek, rebuilt as a [UniSquad] so the
/// shared [UniPitch] can render it exactly like the manager's own team.
final uniRivalSquadProvider =
    FutureProvider.family<UniSquad?, ({String squadId, String gameweekId})>((
      ref,
      key,
    ) async {
      final picks = await ref.watch(uniSquadPicksProvider(key).future);
      if (picks.isEmpty) return null;
      final players = await ref.watch(uniPlayersProvider.future);
      final byId = {for (final p in players) p.id: p};

      final list = <UniSquadPlayer>[];
      for (final pk in picks) {
        final player = byId[pk.playerId];
        if (player == null) continue;
        list.add(
          UniSquadPlayer(
            id: pk.playerId,
            player: player,
            isStarter: pk.isStarter,
            isCaptain: pk.isCaptain,
            isVice: pk.isVice,
            subOrder: pk.subOrder,
            slot: pk.slot,
            purchasePrice: pk.purchasePrice,
          ),
        );
      }
      if (list.isEmpty) return null;
      return UniSquad(
        id: key.squadId,
        userId: '',
        name: '',
        bank: 0,
        freeTransfers: 0,
        players: list,
      );
    });

/// One started gameweek's effective lineup, with the server's auto-subs
/// applied (`uni_squad_gameweek` RPC). Null while the window is open (the
/// gameweek has no frozen picks yet).
final uniSquadGameweekProvider =
    FutureProvider.family<UniGwResult?, ({String squadId, String gameweekId})>((
      ref,
      key,
    ) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc(
            'uni_squad_gameweek',
            params: {'p_squad': key.squadId, 'p_gw': key.gameweekId},
          );
      final list = (rows as List?) ?? const [];
      if (list.isEmpty) return null;

      final players = <UniSquadPlayer>[];
      var base = 0;
      var hit = 0;
      var auto = 0;
      var applied = false;
      for (final raw in list) {
        final j = (raw as Map).cast<String, dynamic>();
        base = (j['base_points'] as num?)?.toInt() ?? 0;
        hit = (j['points_hit'] as num?)?.toInt() ?? 0;
        auto = (j['auto_subs'] as num?)?.toInt() ?? 0;
        applied = (j['subs_applied'] ?? false) as bool;
        players.add(
          UniSquadPlayer(
            id: j['player_id'] as String,
            player: UniPlayer.fromJson(
              (j['player'] as Map).cast<String, dynamic>(),
            ),
            isStarter: (j['is_starter'] ?? false) as bool,
            isCaptain: (j['is_captain'] ?? false) as bool,
            isVice: (j['is_vice'] ?? false) as bool,
            subOrder: j['sub_order'] == null
                ? null
                : (j['sub_order'] as num).toInt(),
            slot: j['slot'] == null ? null : (j['slot'] as num).toInt(),
            purchasePrice: 0,
            subIn: (j['sub_in'] ?? false) as bool,
            subOut: (j['sub_out'] ?? false) as bool,
          ),
        );
      }
      return UniGwResult(
        squad: UniSquad(
          id: key.squadId,
          userId: '',
          name: '',
          bank: 0,
          freeTransfers: 0,
          players: players,
        ),
        basePoints: base,
        pointsHit: hit,
        autoSubs: auto,
        subsApplied: applied,
      );
    });

// ---------------------------------------------------------------- transfers

final uniTransfersProvider = FutureProvider.family<List<UniTransfer>, String>((
  ref,
  squadId,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_transfers')
      .select()
      .eq('squad_id', squadId)
      .order('created_at', ascending: false);
  return rows
      .map((j) => UniTransfer.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

// ------------------------------------------------------------------ leagues

final uniLeaguesProvider = FutureProvider<List<UniLeague>>((ref) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_leagues')
      .select()
      .order('created_at', ascending: false);
  return rows
      .map((j) => UniLeague.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

final uniMembershipsProvider = FutureProvider<List<UniLeagueMember>>((
  ref,
) async {
  final squad = await ref.watch(uniSquadProvider.future);
  if (squad == null) return const [];
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_league_members')
      .select()
      .eq('squad_id', squad.id);
  return rows
      .map((j) => UniLeagueMember.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

final uniLeagueStandingsProvider =
    FutureProvider.family<List<UniStanding>, String>((ref, leagueId) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc('uni_league_standings', params: {'p_league': leagueId});
      return (rows as List)
          .map((j) => UniStanding.fromJson((j as Map).cast<String, dynamic>()))
          .toList();
    });

/// The signed-in manager's row in app.profiles (batch powers the batch league).
final uniProfileProvider = FutureProvider<UniProfile?>((ref) async {
  final db = ref.watch(uniDbProvider);
  final uid = db.auth.currentUser?.id;
  if (uid == null) return null;
  final rows = await db
      .from('profiles')
      .select('id, username, display_name, batch, role')
      .eq('id', uid)
      .limit(1);
  if (rows.isEmpty) return null;
  return UniProfile.fromJson((rows.first as Map).cast<String, dynamic>());
});

/// Every squad plays the General league automatically.
final uniGeneralStandingsProvider = FutureProvider<List<UniStanding>>((
  ref,
) async {
  final rows = await ref.watch(uniDbProvider).rpc('uni_general_standings');
  return (rows as List)
      .map((j) => UniStanding.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// Same, restricted to managers whose profile batch matches.
final uniBatchStandingsProvider =
    FutureProvider.family<List<UniStanding>, String>((ref, batch) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc('uni_batch_standings', params: {'p_batch': batch});
      return (rows as List)
          .map((j) => UniStanding.fromJson((j as Map).cast<String, dynamic>()))
          .toList();
    });

final uniPostsProvider = FutureProvider<List<UniPost>>((ref) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_posts')
      .select()
      .order('is_pinned', ascending: false)
      .order('created_at', ascending: false);
  return rows
      .map((j) => UniPost.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

final uniIsAdminProvider = FutureProvider<bool>((ref) async {
  final value = await ref.watch(uniDbProvider).rpc('uni_is_admin');
  return value == true;
});

// ------------------------------------------------------------ Notifications

/// The current window size for the notifications inbox.
final uniNotificationsPageProvider = StateProvider<int>(
  (ref) => uniListPageSize,
);

/// The manager's in-app inbox, newest first. RLS scopes it to the caller.
final uniNotificationsProvider = FutureProvider<List<UniNotification>>((
  ref,
) async {
  final limit = ref.watch(uniNotificationsPageProvider);
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_notifications')
      .select()
      .order('created_at', ascending: false)
      .limit(limit);
  return rows
      .map((j) => UniNotification.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// How many inbox rows are still unread — drives the Feed badge. Counted on
/// the server so the badge stays right when the inbox is only partly loaded.
final uniUnreadCountProvider = FutureProvider<int>((ref) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_notifications')
      .select('id')
      .isFilter('read_at', null)
      .limit(500);
  return rows.length;
});

/// Per-type delivery switches (server-side, so push honours them). A missing
/// row means "on", matching the database default.
final uniNotificationPrefsProvider = FutureProvider<Map<String, bool>>((
  ref,
) async {
  final row = await ref
      .watch(uniDbProvider)
      .from('uni_notification_prefs')
      .select()
      .maybeSingle();
  return {
    for (final k in kUniNotificationKinds)
      k.$1: ((row?[k.$1] as bool?) ?? true),
  };
});

// ------------------------------------------------------------ More > Status

/// The gameweek the Status tab describes: the latest finished one, falling
/// back to the open gameweek (its numbers are then provisional).
/// Gameweek the Status tab is pinned to. Null = follow the server default.
final uniStatusGwIdProvider = StateProvider<String?>((ref) => null);

/// The gameweek the server wants the Status tab to open on
/// (`uni_status_gameweek`): the newest one whose deadline has passed (being
/// played or finished), else the open window, else the newest row. The app
/// never decides this itself.
final uniStatusDefaultGwIdProvider = FutureProvider<String?>((ref) async {
  try {
    final id = await ref.watch(uniDbProvider).rpc('uni_status_gameweek');
    return id as String?;
  } catch (_) {
    return null;
  }
});

final uniStatusGameweekProvider = FutureProvider<UniGameweek?>((ref) async {
  final gws = await ref.watch(uniGameweeksProvider.future);
  if (gws.isEmpty) return null;
  final picked =
      ref.watch(uniStatusGwIdProvider) ??
      await ref.watch(uniStatusDefaultGwIdProvider.future);
  for (final g in gws) {
    if (g.id == picked) return g;
  }
  return gws.last;
});

/// The manager's own line for one gameweek (`uni_manager_status`).
final uniManagerStatusProvider =
    FutureProvider.family<UniManagerStatus?, String>((ref, gwId) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc('uni_manager_status', params: {'p_gw': gwId});
      final list = (rows as List?) ?? const [];
      if (list.isEmpty) return null;
      return UniManagerStatus.fromJson(
        (list.first as Map).cast<String, dynamic>(),
      );
    });

/// The most-bought / most-sold players of a gameweek (`uni_gw_transfer_trends`).
final uniGwTransferTrendsProvider =
    FutureProvider.family<
      List<UniStatusPlayer>,
      ({String gwId, bool outgoing, int limit})
    >((ref, key) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc(
            'uni_gw_transfer_trends',
            params: {
              'p_gw': key.gwId,
              'p_direction': key.outgoing ? 'out' : 'in',
              'p_limit': key.limit,
            },
          );
      return (rows as List)
          .map(
            (j) => UniStatusPlayer.fromJson((j as Map).cast<String, dynamic>()),
          )
          .toList();
    });

/// Total transfers made across the league in one gameweek.
final uniGwTransfersMadeProvider = FutureProvider.family<int, String>((
  ref,
  gwId,
) async {
  final value = await ref
      .watch(uniDbProvider)
      .rpc('uni_gw_transfers_made', params: {'p_gw': gwId});
  return (value as num?)?.toInt() ?? 0;
});

/// Most selected / captained / vice-captained player of a gameweek,
/// keyed by `kind` (`uni_gw_hub`).
final uniGwHubProvider =
    FutureProvider.family<Map<String, UniGwHubEntry>, String>((
      ref,
      gwId,
    ) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc('uni_gw_hub', params: {'p_gw': gwId});
      return {
        for (final raw in (rows as List))
          ((raw as Map)['kind'] as String): UniGwHubEntry.fromJson(
            raw.cast<String, dynamic>(),
          ),
      };
    });

/// The most valuable teams (`uni_squad_values`).
final uniSquadValuesProvider = FutureProvider.family<List<UniSquadValue>, int>((
  ref,
  limit,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .rpc('uni_squad_values', params: {'p_limit': limit});
  return (rows as List)
      .map((j) => UniSquadValue.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// Leagues ranked by average points (`uni_best_leagues`).
final uniBestLeaguesProvider = FutureProvider.family<List<UniLeagueRank>, int>((
  ref,
  limit,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .rpc('uni_best_leagues', params: {'p_limit': limit});
  return (rows as List)
      .map((j) => UniLeagueRank.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// The Team of the Week for a gameweek (`uni_team_of_week`).
final uniTeamOfWeekProvider =
    FutureProvider.family<List<UniTotwPlayer>, String>((ref, gwId) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc('uni_team_of_week', params: {'p_gw': gwId});
      return (rows as List)
          .map(
            (j) => UniTotwPlayer.fromJson((j as Map).cast<String, dynamic>()),
          )
          .toList();
    });

/// The best player of each recent gameweek (`uni_top_player_by_gameweek`).
final uniTopPlayersByGwProvider =
    FutureProvider.family<List<UniStatusPlayer>, int>((ref, limit) async {
      final rows = await ref
          .watch(uniDbProvider)
          .rpc('uni_top_player_by_gameweek', params: {'p_limit': limit});
      return (rows as List)
          .map(
            (j) => UniStatusPlayer.fromJson((j as Map).cast<String, dynamic>()),
          )
          .toList();
    });

/// Match days of a gameweek with their progress (`uni_gameweek_days`).
final uniGameweekDaysProvider = FutureProvider.family<List<UniGwDay>, String>((
  ref,
  gwId,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .rpc('uni_gameweek_days', params: {'p_gw': gwId});
  return (rows as List)
      .map((j) => UniGwDay.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// Injury news: players who are not fully available (`uni_injury_news`).
final uniInjuryNewsProvider = FutureProvider.family<List<UniNewsItem>, int>((
  ref,
  limit,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .rpc('uni_injury_news', params: {'p_limit': limit});
  return (rows as List)
      .map((j) => UniNewsItem.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// Newly added players (`uni_new_players`).
final uniNewPlayersProvider = FutureProvider.family<List<UniStatusPlayer>, int>(
  (ref, limit) async {
    final rows = await ref
        .watch(uniDbProvider)
        .rpc('uni_new_players', params: {'p_limit': limit});
    return (rows as List)
        .map(
          (j) => UniStatusPlayer.fromJson((j as Map).cast<String, dynamic>()),
        )
        .toList();
  },
);

/// Match state (clock/phase/publish lock) for one fixture.
final uniMatchStateProvider = FutureProvider.family<UniMatchState?, String>((
  ref,
  fixtureId,
) async {
  final row = await ref
      .watch(uniDbProvider)
      .from('uni_match_state')
      .select()
      .eq('fixture_id', fixtureId)
      .maybeSingle();
  return row == null
      ? null
      : UniMatchState.fromJson((row as Map).cast<String, dynamic>());
});

/// The XIs and benches of one fixture, joined to their players.
final uniMatchLineupsProvider =
    FutureProvider.family<List<UniMatchLineup>, String>((ref, fixtureId) async {
      final rows = await ref
          .watch(uniDbProvider)
          .from('uni_match_lineups')
          .select(
            '*, player:uni_players!uni_match_lineups_player_id_fkey(*, uni_clubs(*))',
          )
          .eq('fixture_id', fixtureId)
          .order('is_starter', ascending: false)
          .order('slot')
          .order('bench_order');
      return rows
          .map(
            (j) => UniMatchLineup.fromJson((j as Map).cast<String, dynamic>()),
          )
          .toList();
    });

/// The timeline of one fixture, oldest first.
final uniMatchEventsProvider = FutureProvider.family<List<UniMatchEvent>, String>((
  ref,
  fixtureId,
) async {
  final rows = await ref
      .watch(uniDbProvider)
      .from('uni_match_events')
      .select(
        '*, player:uni_players!uni_match_events_player_id_fkey(*, uni_clubs(*)), '
        'assist:uni_players!uni_match_events_assist_player_id_fkey(*, uni_clubs(*)), '
        'sub_in:uni_players!uni_match_events_sub_in_player_id_fkey(*, uni_clubs(*))',
      )
      .eq('fixture_id', fixtureId)
      .order('minute')
      .order('created_at');
  return rows
      .map((j) => UniMatchEvent.fromJson((j as Map).cast<String, dynamic>()))
      .toList();
});

/// A single fixture with both clubs (Match Details / admin editor by id).
final uniFixtureProvider = FutureProvider.family<UniFixture?, String>((
  ref,
  fixtureId,
) async {
  final row = await ref
      .watch(uniDbProvider)
      .from('uni_fixtures')
      .select(
        '*, home_club:uni_clubs!uni_fixtures_home_club_id_fkey(*), '
        'away_club:uni_clubs!uni_fixtures_away_club_id_fkey(*)',
      )
      .eq('id', fixtureId)
      .maybeSingle();
  return row == null
      ? null
      : UniFixture.fromJson((row as Map).cast<String, dynamic>());
});

/// Winner prediction summary for one fixture: the signed-in manager's pick
/// plus the crowd counts, or null if the RPC is unavailable.
final uniMatchPredictionProvider =
    FutureProvider.family<UniMatchPrediction?, String>((ref, fixtureId) async {
      final raw = await ref
          .watch(uniDbProvider)
          .rpc('uni_match_prediction', params: {'p_fixture': fixtureId});
      if (raw is Map) {
        return UniMatchPrediction.fromJson(raw.cast<String, dynamic>());
      }
      return null;
    });

/// Invalidate every cache that belongs to the signed-in manager.
///
/// Call with `ref.invalidate` from a provider or a widget. It runs on auth
/// changes so that signing out of one account and into another can never
/// surface the previous account's squad, profile, admin flag or staged deals.
/// Keep this list in sync with the user-scoped providers.
void invalidateUniUserData(void Function(ProviderOrFamily) invalidate) {
  invalidate(uniEmailProvider);
  invalidate(uniTeamNameProvider);
  invalidate(uniProfileProvider);
  invalidate(uniIsAdminProvider);
  invalidate(uniSquadProvider);
  invalidate(uniMembershipsProvider);
  invalidate(uniTransfersProvider);
  invalidate(uniManagerStatusProvider);
  invalidate(uniPasswordResetPendingProvider);
}

class _TotalsBuilder {
  int points = 0;
  int goals = 0;
  int assists = 0;
  int cleanSheets = 0;
  int form = 0;
}

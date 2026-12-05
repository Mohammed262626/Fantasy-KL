import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/lineup.dart';
import '../../core/models.dart';

final dbProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

/// The saved lineup for one entry + gameweek.
///
/// Fetched in parallel with the squad (instead of after it), so the pitch can
/// hydrate on the same frame the skeleton disappears. Auto-invalidates when
/// the squad changes; a transfer therefore refreshes the remapped lineup.
/// Kept alive on purpose: switching tabs must not throw the loaded lineup
/// away and refetch it. Pull-to-refresh invalidates it instead.
final lineupDraftProvider =
    FutureProvider.family<LineupDraft?, ({String entryId, String gwId})>((ref, key) async {
  final db = ref.read(dbProvider);
  final lineups = await db
      .from('lineups')
      .select('id, captain_player_id, vice_player_id, chip')
      .eq('entry_id', key.entryId)
      .eq('gameweek_id', key.gwId)
      .limit(1);
  if (lineups.isEmpty) return null;

  final rows = await db
      .from('lineup_players')
      .select('player_id, is_starter, slot')
      .eq('lineup_id', lineups.first['id']);

  final squad = await ref.watch(squadProvider(key.entryId).future);
  return LineupDraft.fromRows(
    List<Map<String, dynamic>>.from(rows),
    squadIds: squad.map((s) => s.playerId).toSet(),
    captain: lineups.first['captain_player_id'] as String?,
    vice: lineups.first['vice_player_id'] as String?,
    chip: lineups.first['chip'] as String?,
  );
});

/// All players joined with teams client-side (84 rows).
/// The public `players` bridge view has no embedded relation, so we join manually.
final playersProvider = FutureProvider<List<FPlayer>>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db
      .from('players')
      .select('id, name, position, price, status, team_id, photo_url');
  final teams = await db.from('real_teams').select('id, name, short_code');
  final tmap = <String, Map<String, dynamic>>{
    for (final t in teams) (t['id'] as String): t,
  };
  return rows
      .map((j) => FPlayer.fromJson({
            ...j,
            'real_teams': tmap[j['team_id']],
          }))
      .toList()
    ..sort((a, b) => b.price.compareTo(a.price));
});

/// Current user's fantasy entry.
final entryProvider = FutureProvider<FEntry?>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db.from('entries').select('id, name, total_points, free_transfers_bank');
  if (rows.isEmpty) return null;
  return FEntry.fromJson(rows.first);
});

/// Reactive squad stream. Realtime emits raw `squad_players` rows
/// (no embedded joins), so player info is joined from playersProvider.
/// Realtime, and kept alive across tabs so re-entering shows data instantly.
final squadProvider = StreamProvider.family<List<FSquadPlayer>, String>((ref, entryId) {
  final db = ref.read(dbProvider);
  return db
      .from('squad_players')
      .stream(primaryKey: ['id'])
      .eq('entry_id', entryId)
      .map((rows) {
        final players = ref.read(playersProvider).value ?? const <FPlayer>[];
        return rows
            .map((m) {
              final player = players.where((p) => p.id == m['player_id']).firstOrNull;
              if (player == null) return null;
              return FSquadPlayer(
                playerId: m['player_id'] as String,
                purchasedPrice: (m['purchased_price'] as num).toDouble(),
                player: player,
              );
            })
            .whereType<FSquadPlayer>()
            .toList()
          ..sort((a, b) {
            final p = a.player.positionOrder.compareTo(b.player.positionOrder);
            if (p != 0) return p;
            return b.purchasedPrice.compareTo(a.purchasedPrice);
          });
      });
});

/// Latest gameweek (nullable — season not started).
final currentGameweekProvider = FutureProvider<FGameweek?>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db
      .from('gameweeks')
      .select('id, number, title, deadline_at, is_published')
      .order('number', ascending: false)
      .limit(1);
  if (rows.isEmpty) return null;
  return FGameweek.fromJson(rows.first);
});

/// The next gameweek whose deadline has not passed (the open transfer window).
final openGameweekProvider = FutureProvider<FGameweek?>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db
      .from('gameweeks')
      .select('id, number, title, deadline_at, is_published, published_at')
      .gt('deadline_at', DateTime.now().toUtc().toIso8601String())
      .order('number', ascending: true)
      .limit(1);
  return rows.isEmpty ? null : FGameweek.fromJson(rows.first);
});

/// Transfers already recorded for the open gameweek (and their points hits).
class GwTransferLog {
  final int count;
  final int hits;
  final bool wildcard;
  final String? chip;
  GwTransferLog({required this.count, required this.hits, required this.wildcard, this.chip});
}

final gwTransferLogProvider = FutureProvider<GwTransferLog?>((ref) async {
  final gw = await ref.watch(openGameweekProvider.future);
  final entry = await ref.watch(entryProvider.future);
  if (gw == null || entry == null) return null;
  final db = ref.read(dbProvider);
  final rows = await db
      .from('transfers')
      .select('points_hit')
      .eq('entry_id', entry.id)
      .eq('gameweek_id', gw.id);
  var hits = 0;
  for (final r in rows) {
    hits += ((r['points_hit'] ?? 0) as num).toInt();
  }
  final lu = await db
      .from('lineups')
      .select('chip')
      .eq('entry_id', entry.id)
      .eq('gameweek_id', gw.id)
      .limit(1);
  final chip = lu.isEmpty ? null : (lu.first['chip'] as String?);
  final wildcard = chip == 'wildcard';
  return GwTransferLog(count: rows.length, hits: hits, wildcard: wildcard, chip: chip);
});

/// Season points per player (published gameweeks only).
final playerSeasonPointsProvider = FutureProvider<Map<String, int>>((ref) async {
  final db = ref.read(dbProvider);
  final gws = await db.from('gameweeks').select('id').eq('is_published', true);
  if (gws.isEmpty) return const {};
  final gwIds = gws.map((g) => g['id'] as String).toList();
  final fx = await db.from('fixtures').select('id').inFilter('gameweek_id', gwIds);
  if (fx.isEmpty) return const {};
  final fixtureIds = fx.map((f) => f['id'] as String).toList();
  final stats = await db
      .from('player_gameweek_stats')
      .select('player_id, points')
      .inFilter('fixture_id', fixtureIds);
  final m = <String, int>{};
  for (final s in stats) {
    final id = s['player_id'] as String;
    m[id] = (m[id] ?? 0) + ((s['points'] ?? 0) as num).toInt();
  }
  return m;
});

/// Points per player for **one** gameweek (published stats only).
///
/// `player_gameweek_stats` has no `gameweek_id` — the link goes through
/// `fixtures`, same as [playerSeasonPointsProvider].
final playerGwPointsProvider =
    FutureProvider.family<Map<String, int>, String>((ref, gwId) async {
  if (gwId.isEmpty) return const {};
  final db = ref.read(dbProvider);
  final fx = await db.from('fixtures').select('id').eq('gameweek_id', gwId);
  if (fx.isEmpty) return const {};
  final fixtureIds = fx.map((f) => f['id'] as String).toList();
  final stats = await db
      .from('player_gameweek_stats')
      .select('player_id, points')
      .inFilter('fixture_id', fixtureIds);
  final m = <String, int>{};
  for (final s in stats) {
    final id = s['player_id'] as String;
    m[id] = (m[id] ?? 0) + ((s['points'] ?? 0) as num).toInt();
  }
  return m;
});

/// Season chip usage, read from `entries` (`chip_*_gw` = the gameweek the chip
/// was played in, null = unused).
///
/// Note: the DB chip enum has exactly three values — `wildcard`, `bench_boost`
/// and `triple_captain`. There is no Free Hit, so no card is shown for it.
class ChipUsage {
  final int? wildcardGw;
  final int? benchBoostGw;
  final int? tripleCaptainGw;
  final int? freeHitGw;

  ChipUsage({this.wildcardGw, this.benchBoostGw, this.tripleCaptainGw, this.freeHitGw});

  bool used(String chip) => switch (chip) {
        'wildcard' => wildcardGw != null,
        'bench_boost' => benchBoostGw != null,
        'triple_captain' => tripleCaptainGw != null,
        'free_hit' => freeHitGw != null,
        _ => false,
      };
}

final chipUsageProvider = FutureProvider<ChipUsage?>((ref) async {
  final db = ref.read(dbProvider);
  final rows = await db
      .from('entries')
      .select('chip_wildcard_gw, chip_bench_boost_gw, chip_triple_captain_gw, chip_free_hit_gw');
  if (rows.isEmpty) return null;
  final r = rows.first;
  return ChipUsage(
    wildcardGw: (r['chip_wildcard_gw'] as num?)?.toInt(),
    benchBoostGw: (r['chip_bench_boost_gw'] as num?)?.toInt(),
    tripleCaptainGw: (r['chip_triple_captain_gw'] as num?)?.toInt(),
    freeHitGw: (r['chip_free_hit_gw'] as num?)?.toInt(),
  );
});

/// Opponent short code + home/away for each real team in the open gameweek.
/// Keyed by team *name* (FPlayer only exposes the name).
final teamNextFixtureProvider =
    FutureProvider<Map<String, ({String opp, bool home})>>((ref) async {
  final gw = await ref.watch(openGameweekProvider.future);
  if (gw == null) return const {};
  final db = ref.read(dbProvider);
  final fx = await db
      .from('fixtures')
      .select('home_team_id, away_team_id')
      .eq('gameweek_id', gw.id);
  if (fx.isEmpty) return const {};
  final teams = await db.from('real_teams').select('id, name, short_code');
  final byId = <String, Map<String, dynamic>>{
    for (final t in teams) t['id'] as String: t,
  };
  final m = <String, ({String opp, bool home})>{};
  for (final f in fx) {
    final h = byId[f['home_team_id'] as String];
    final a = byId[f['away_team_id'] as String];
    if (h == null || a == null) continue;
    m[h['name'] as String] = (opp: (a['short_code'] ?? '') as String, home: true);
    m[a['name'] as String] = (opp: (h['short_code'] ?? '') as String, home: false);
  }
  return m;
});

/// Arabic mapping of RPC error keys → friendly message.
String squadErrorAr(String message) {
  const m = {
    'no_fantasy_entry': 'لا يوجد فريق — أنشئ فريقك أولاً',
    'no fantasy entry': 'لا يوجد فريق — أنشئ فريقك أولاً',
    'player_not_found': 'اللاعب غير موجود',
    'player_unavailable': 'اللاعب غير متاح',
    'squad_full': 'تشكيلتك مكتملة (١٥ لاعباً)',
    'player_already_in_squad': 'اللاعب موجود بالفعل',
    'position_quota_reached': 'اكتمل عدد لاعبي هذا المركز (٢ حارس · ٥ دفاع · ٥ وسط · ٣ هجوم)',
    'max_1_goalkeeper': 'حارس واحد فقط في التشكيلة الأساسية',
    'max_2_per_team': 'لاعبان فقط كحد أقصى لكل دفعة',
    'max_4_per_batch': '٤ لاعبين كحد أقصى من كل دفعة',
    'max_3_per_team': '٤ لاعبين كحد أقصى من كل دفعة',
    'not_enough_budget': 'الميزانية غير كافية',
    'must_start_exactly_5': 'ابدأ بخمسة لاعبين بالضبط',
    'starting_5_must_be_1_gk_4_outfield': 'التشكيلة: حارس + ٤ في الميدان',
    'must start exactly 11 players': 'ابدأ بأحد عشر لاعباً بالضبط',
    'must_start_exactly_11_players': 'ابدأ بأحد عشر لاعباً بالضبط',
    'bench must be 4 players': 'مقاعد البدلاء أربعة لاعبين',
    'bench_must_be_4': 'مقاعد البدلاء أربعة لاعبين',
    'lineup must use your 15 players': 'اختر ١١ أساسياً و٤ بدلاء من لاعبيك الـ١٥',
    'lineup_must_use_squad': 'اختر ١١ أساسياً و٤ بدلاء من لاعبيك الـ١٥',
    'invalid starting formation': 'تشكيلة غير صالحة: حارس + ٣-٥ دفاع + ٢-٥ وسط + ١-٣ هجوم',
    'invalid_formation': 'تشكيلة غير صالحة: حارس + ٣-٥ دفاع + ٢-٥ وسط + ١-٣ هجوم',
    'captain and vice must differ': 'الكابتن ونائبه يجب أن يختلفا',
    'captain_and_vice_must_differ': 'الكابتن ونائبه يجب أن يختلفا',
    'captain_and_vice_must_be_starters': 'الكابتن والنائب من الأساسيين',
    'no_captain': 'اختر كابتن أولاً',
    'no_vice_captain': 'اختر نائب الكابتن',
    'lineup_locked_for_this_gameweek': 'الجولة مقفلة — انتظر النشر',
    'chip_already_used_this_season': 'الرقاقة مستخدمة من قبل',
    'entry_already_exists': 'لديك فريق بالفعل',
    'no_open_gameweek': 'لا توجد جولة مفتوحة للانتقالات الآن',
    'squad_incomplete': 'أكمل فريقك (١٥ لاعباً) أولاً',
    'position_mismatch': 'استبدل اللاعب ببديل في نفس المركز (حارس/دفاع/وسط/هجوم)',
    'player_out_not_in_squad': 'اللاعب ليس ضمن فريقك',
    'deadline_passed': 'انتهى وقت التعديل لهذه الجولة',
    'no_transfers': 'لم تحدد أي انتقال',
    'price_changed': 'تغيّر سعر أحد اللاعبين — حدّث القائمة وحاول مرة أخرى',
    'invalid_transfer': 'بيانات الانتقال غير صحيحة',
  };
  // Normalise both sides so Postgres messages ("lineup locked for this
  // gameweek") match the underscore keys used by the RPCs.
  String norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  final key = norm(message);
  for (final k in m.keys) {
    if (key.contains(norm(k))) return m[k]!;
  }
  final cleaned = message.replaceAll(RegExp(r'[^a-z0-9_ -]'), '').trim();
  return 'خطأ: $cleaned';
}

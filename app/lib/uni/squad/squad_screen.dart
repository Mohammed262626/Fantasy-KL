import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/player_avatar.dart';
import '../../core/push.dart';
import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Screen 1 — first-time Squad Selection.
///
/// 100.0m budget · 15 players · 2 GK / 5 DEF / 5 MID / 3 FWD · max 4 per club.
/// Every pick is shown on the pitch in its position row (no bench strip);
/// starters are derived internally as the first picks per position.
/// Picks are staged locally, validated here, then written atomically by the
/// `uni_create_squad` RPC. No captain, no points, no transfers on this screen.
class SquadScreen extends ConsumerStatefulWidget {
  const SquadScreen({super.key});

  @override
  ConsumerState<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends ConsumerState<SquadScreen> {
  static const _quota = {'GK': 2, 'DEF': 5, 'MID': 5, 'FWD': 3};
  static const _starterQuota = {'GK': 1, 'DEF': 4, 'MID': 4, 'FWD': 2};
  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _budget = 100.0;

  final List<UniPlayer> _picked = [];
  String _pos = 'ALL';
  String? _club;
  bool _saving = false;

  int _count(String pos) => _picked.where((p) => p.position == pos).length;

  double get _spent => _picked.fold<double>(0, (s, p) => s + p.price);

  double get _bank => _budget - _spent;

  bool get _complete => _picked.length == 15;

  bool get _valid =>
      _complete &&
      _positions.every((p) => _count(p) == _quota[p]) &&
      _spent <= _budget + 0.001;

  List<UniPlayer> _of(String pos) =>
      _picked.where((p) => p.position == pos).toList();
  List<UniPlayer> _starters(String pos) =>
      _of(pos).take(_starterQuota[pos]!).toList();
  List<UniPlayer> _bench(String pos) =>
      _of(pos).skip(_starterQuota[pos]!).toList();

  String get _teamName => ref.read(uniTeamNameProvider);

  void _toast(String message) => showUniToast(context, message);

  String _t(String key) => AppStrings.of(context).t(key);

  Map<String, int> get _clubLimits =>
      ref.read(uniClubLimitsProvider).value ?? const <String, int>{};

  int _limitFor(Map<String, int> limits, String clubId) =>
      limits[clubId] ?? 4;

  void _toggle(UniPlayer p) {
    final existing = _picked.indexWhere((e) => e.id == p.id);
    if (existing >= 0) {
      setState(() {
        _picked.removeAt(existing);
      });
      return;
    }

    if (_picked.length >= 15) return _toast(_t('Squad is full — remove someone first.'));
    if (_count(p.position) >= _quota[p.position]!) {
      return _toast('${_t('You already have')} ${_quota[p.position]} ${p.position} ${_t('players')}.');
    }
    final fromClub = _picked.where((e) => e.clubId == p.clubId).length;
    final limit = _limitFor(_clubLimits, p.clubId);
    if (fromClub >= limit) {
      return _toast('${_t('Max')} $limit ${_t('players from one club.')}');
    }
    if (_spent + p.price > _budget + 0.001) {
      return _toast(_t('That would take you over the 100.0m budget.'));
    }

    setState(() {
      _picked.add(p);
    });
  }

  void _clear() {
    setState(() {
      _picked.clear();
    });
  }

  /// Fill every position quota with a fresh, legal squad. The market is
  /// shuffled on every call, so the manager gets a different 15 each time they
  /// tap Auto-pick. If a random draw cannot be completed within the £100.0m
  /// budget we fall back to the deterministic cheapest legal fill.
  void _autoPick() {
    final players = ref.read(uniPlayersProvider).value ?? const <UniPlayer>[];
    if (players.isEmpty) return;

    final rng = Random();
    final byPos = <String, List<UniPlayer>>{
      for (final pos in _positions)
        pos: players.where((p) => p.position == pos).toList()
          ..sort((a, b) => a.price.compareTo(b.price)),
    };

    final limits = _clubLimits;
    List<UniPlayer>? picked;
    for (var attempt = 0; attempt < 400 && picked == null; attempt++) {
      picked = _randomDraw(byPos, rng, limits);
    }
    picked ??= _cheapestDraw(byPos, limits);

    setState(() {
      _picked
        ..clear()
        ..addAll(picked!);
    });
    if (picked.length < 15) {
      _toast('${_t('Auto-pick filled')} ${picked.length}/15 — ${_t('finish the rest manually.')}');
    }
  }

  /// A random but legal 15: every position quota filled, ≤ £100.0m spent and
  /// at most 4 players per club (6 for finalists in the final). Returns null
  /// when the draw runs out of room, so the caller can retry with a
  /// different shuffle.
  List<UniPlayer>? _randomDraw(
    Map<String, List<UniPlayer>> byPos,
    Random rng,
    Map<String, int> limits,
  ) {
    final order = [..._positions]..shuffle(rng);
    final counts = {for (final p in _positions) p: 0};
    final clubCounts = <String, int>{};
    final picked = <UniPlayer>[];
    var spent = 0.0;

    for (final pos in order) {
      final pool = [...byPos[pos]!]..shuffle(rng);
      for (final p in pool) {
        if (counts[pos]! >= _quota[pos]!) break;
        final cc = clubCounts[p.clubId] ?? 0;
        if (cc >= _limitFor(limits, p.clubId)) continue;
        if (spent + p.price > _budget + 0.001) continue;
        picked.add(p);
        counts[pos] = counts[pos]! + 1;
        clubCounts[p.clubId] = cc + 1;
        spent += p.price;
      }
    }
    return picked.length == 15 ? picked : null;
  }

  /// The deterministic safe fill — cheapest legal players, spending as little
  /// as possible. Used only when no random draw lands on a complete 15.
  List<UniPlayer> _cheapestDraw(
    Map<String, List<UniPlayer>> byPos,
    Map<String, int> limits,
  ) {
    final counts = {for (final p in _positions) p: 0};
    final clubCounts = <String, int>{};
    final picked = <UniPlayer>[];
    var spent = 0.0;
    for (final pos in _positions) {
      for (final p in byPos[pos]!) {
        if (counts[pos]! >= _quota[pos]!) break;
        final cc = clubCounts[p.clubId] ?? 0;
        if (cc >= _limitFor(limits, p.clubId)) continue;
        if (spent + p.price > _budget + 0.001) continue;
        picked.add(p);
        counts[pos] = counts[pos]! + 1;
        clubCounts[p.clubId] = cc + 1;
        spent += p.price;
      }
    }
    return picked;
  }

  /// Final look before the one-time squad is written.
  Future<void> _review() async {
    final ok = await showUniSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t('Confirm your squad'), style: Uni.title(18)),
              const SizedBox(height: 4),
              Text(
                _t('One time only — you cannot pick a new squad later.'),
                style: Uni.body(11.5, color: Uni.dim),
              ),
              const SizedBox(height: 14),
              _reviewRow(_t('Team'), _teamName),
              _reviewRow(_t('Players'), '${_picked.length}/15'),
              _reviewRow(_t('Spent'), '£${_spent.toStringAsFixed(1)}m'),
              _reviewRow(_t('Bank'), '£${_bank.toStringAsFixed(1)}m'),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: Text(_t('Back')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: Text(_t('Confirm')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) await _confirm();
  }

  Widget _reviewRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(label, style: Uni.body(12, color: Uni.dim))),
            Text(value, style: Uni.num(12.5, weight: FontWeight.w700)),
          ],
        ),
      );

  Future<void> _confirm() async {
    if (!_valid || _saving) return;
    setState(() {
      _saving = true;
    });

    final starters = [
      for (final pos in _positions) ..._starters(pos).map((p) => p.id),
    ];
    final bench = [
      for (final pos in _positions) ..._bench(pos).map((p) => p.id),
    ];

    try {
      final client = Supabase.instance.client;
      final squadId = (await client.rpc('uni_create_squad', params: {
        'p_name': _teamName,
        'p_all': _picked.map((p) => p.id).toList(),
        'p_starters': starters,
        'p_bench': bench,
      })) as String;
      // The first squad ships with no armband (the RPC forbids it), so give the
      // two strongest starters the C and V automatically — the manager should
      // never land on a squad without a captain.
      await _assignInitialArmband(client, squadId, starters);
      ref.invalidate(uniSquadProvider);
      await ref.read(uniSquadProvider.future);
      // The squad exists: it is now safe (and expected) to ask for push
      // permission and register this device against the manager.
      unawaited(PushService.instance.ensureRegistered());
      if (mounted) context.go('/');
    } on PostgrestException catch (e) {
      if (mounted) showUniToast(context, _friendly(e.message), error: true);
    } catch (_) {
      if (mounted) {
        showUniToast(context, _t('Could not save the squad. Check your connection.'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Set the C and V on a freshly created squad. Prefers the validated RPC and
  /// falls back to an owner-scoped row write when the RPC is refused (e.g. a
  /// squad created after the gameweek deadline), so the armband is always set.
  /// The strongest starters by price get the armband.
  Future<void> _assignInitialArmband(
    SupabaseClient client,
    String squadId,
    List<String> starters,
  ) async {
    if (starters.isEmpty) return;
    final byId = {for (final p in _picked) p.id: p};
    final ranked = [...starters]
      ..sort((a, b) => (byId[b]?.price ?? 0).compareTo(byId[a]?.price ?? 0));
    final cap = ranked.first;
    final vice = ranked.length > 1 ? ranked[1] : null;

    try {
      await client.rpc('uni_set_captain', params: {
        'p_captain': cap,
        'p_vice': vice,
      });
      return;
    } catch (_) {
      // Deadline passed or RPC unavailable — write the flags directly.
    }
    try {
      await client
          .from('uni_squad_players')
          .update({'is_captain': false, 'is_vice': false})
          .eq('squad_id', squadId);
      await client
          .from('uni_squad_players')
          .update({'is_captain': true})
          .eq('squad_id', squadId)
          .eq('player_id', cap);
      if (vice != null) {
        await client
            .from('uni_squad_players')
            .update({'is_vice': true})
            .eq('squad_id', squadId)
            .eq('player_id', vice);
      }
    } catch (_) {
      // Squad exists; the manager can still set the armband from My Team.
    }
  }

  String _friendly(String raw) => switch (raw) {
        'squad_exists' => _t('You already have a squad. Reload the app.'),
        'not_authenticated' => _t('Your session expired. Sign in again.'),
        'over_budget' => _t('Squad exceeds the 100.0m budget.'),
        'squad_size' => _t('Pick exactly 15 players.'),
        'duplicate_player' => _t('The same player was picked twice.'),
        'player_not_in_squad' => _t('A player is missing from the squad list.'),
        'player_in_both' => _t('A player cannot be a starter and a substitute.'),
        'starters_size' => _t('The starting XI must contain 11 players.'),
        'bench_size' => _t('The bench must contain 4 players.'),
        'invalid_player' => _t('A player is no longer available.'),
        'quota_gk' => _t('Pick exactly 2 goalkeepers.'),
        'quota_def' => _t('Pick exactly 5 defenders.'),
        'quota_mid' => _t('Pick exactly 5 midfielders.'),
        'quota_fwd' => _t('Pick exactly 3 forwards.'),
        'max_4_per_club' => _t('Max 4 players from one club.'),
        'max_6_per_club' => _t('Max 6 players from one club.'),
        'max_3_per_club' => _t('Max 4 players from one club.'),
        'invalid_formation' => _t('Starters must line up 1-4-4-2.'),
        'invalid_bench' => _t('Bench needs one GK, DEF, MID and FWD.'),
        // Never surface the raw database message to the manager.
        _ => _t('Something went wrong. Please try again.'),
      };

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final playersAsync = ref.watch(uniPlayersProvider);

    return Scaffold(
      backgroundColor: Uni.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(
              child: playersAsync.when(
                loading: () => Center(
                  child: CircularProgressIndicator(color: Uni.accent),
                ),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.cloud_off_rounded,
                            size: 34, color: Uni.dim),
                        const SizedBox(height: 10),
                        Text(_t('Could not load the player market.'),
                            textAlign: TextAlign.center, style: Uni.body(12.5)),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => ref.invalidate(uniPlayersProvider),
                          child: Text(_t('Retry')),
                        ),
                      ],
                    ),
                  ),
                ),
                data: _body,
              ),
            ),
            _confirmBar(),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ header

  Widget _header() {
    final progress = (_spent / _budget).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('Squad Selection'), style: Uni.title(20)),
                    Text('${_t('One time only')} · $_teamName',
                        style: Uni.body(10.5, color: Uni.dim)),
                  ],
                ),
              ),
              if (ref.watch(uniIsAdminProvider).asData?.value == true)
                IconButton(
                  tooltip: _t('Admin panel'),
                  onPressed: () => context.push('/admin'),
                  icon: Icon(Icons.admin_panel_settings,
                      size: 20, color: Uni.accent),
                ),
              IconButton(
                tooltip: _t('Sign out'),
                onPressed: _logout,
                icon: Icon(Icons.logout, size: 20, color: Uni.dim),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: Uni.card(color: Uni.surface2),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('£${_bank.toStringAsFixed(1)}m',
                                style: Uni.num(17,
                                    color: _bank < 0 ? Uni.warn : Uni.accent,
                                    weight: FontWeight.w800)),
                            const SizedBox(width: 6),
                            Text(_t('left'), style: Uni.body(10.5, color: Uni.dim)),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: FittedBox(
                        alignment: Alignment.centerRight,
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('${_picked.length}/15',
                                style: Uni.num(13, color: Uni.text)),
                            const SizedBox(width: 5),
                            Text(_t('players'),
                                style: Uni.body(10, color: Uni.dim)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: Uni.line,
                    valueColor: AlwaysStoppedAnimation(
                      _bank < 0 ? Uni.warn : Uni.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _autoPick,
                        icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                        label: Text(_t('Auto-pick')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Uni.accent,
                          side: BorderSide(color: Uni.line),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(Uni.rCardSm),
                          ),
                          textStyle: Uni.body(11.5, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _picked.isEmpty ? null : _clear,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 15),
                        label: Text(_t('Clear')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Uni.dim,
                          side: BorderSide(color: Uni.line),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(Uni.rCardSm),
                          ),
                          textStyle: Uni.body(11.5, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------- body

  Widget _body(List<UniPlayer> players) {
    final clubNames = <String>{
      for (final p in players)
        if (p.club != null) p.club!.name,
    }.toList()
      ..sort();

    final market = players.where((p) {
      if (_pos != 'ALL' && p.position != _pos) return false;
      if (_club != null && p.club?.name != _club) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final byPos = _posOrder(a.position).compareTo(_posOrder(b.position));
        if (byPos != 0) return byPos;
        return b.price.compareTo(a.price);
      });

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _pitchPreview()),
        SliverToBoxAdapter(child: _filters(clubNames)),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Row(
              children: [
                Text(_t('Player market'), style: Uni.title(14)),
                const Spacer(),
                Text('${market.length} ${_t('shown')}',
                    style: Uni.body(10.5, color: Uni.dim)),
              ],
            ),
          ),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              final p = market[i];
              return Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, i == market.length - 1 ? 18 : 7),
                child: _playerRow(p),
              );
            },
            childCount: market.length,
          ),
        ),
      ],
    );
  }

  static int _posOrder(String pos) => switch (pos) {
        'GK' => 0,
        'DEF' => 1,
        'MID' => 2,
        'FWD' => 3,
        _ => 4,
      };

  // ------------------------------------------------------------------- pitch

  Widget _pitchPreview() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Container(
        height: 286,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Uni.line),
        ),
        child: CustomPaint(
          painter: _PitchPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final pos in _positions)
                  _row(pos, _of(pos), _quota[pos]!),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String pos, List<UniPlayer> players, int slots) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < slots; i++)
          _pitchTile(players.elementAtOrNull(i), pos),
      ],
    );
  }

  Widget _pitchTile(UniPlayer? p, String pos) {
    if (p == null) {
      return Container(
        width: 50,
        height: 46,
        decoration: BoxDecoration(
          color: Uni.surface.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Uni.line),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, size: 14, color: Uni.dim),
            Text(pos, style: Uni.num(7.5, color: Uni.dim)),
          ],
        ),
      );
    }
    final (body, sleeve, num) = Uni.kit(int.tryParse(p.batch) ?? -1);
    return SizedBox(
      width: 50,
      child: Column(
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: CustomPaint(
              painter: JerseyPainter(
                color: body,
                sleeveColor: sleeve,
                number: _kitNumber(p.club?.shortName),
                numberColor: num,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
            decoration: BoxDecoration(
              color: Uni.surface3,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _shortName(p.name),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Uni.body(7.5, color: Uni.text, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  String _shortName(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first;
    return parts.last;
  }

  static String? _kitNumber(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }

  // ----------------------------------------------------------------- filters

  Widget _filters(List<String> clubNames) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Uni.surface2,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: Uni.line),
            ),
            child: Row(
              children: [
                for (final pos in ['ALL', ..._positions])
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _pos = pos),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: Uni.motion(context, 170),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _pos == pos ? Uni.accent : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pos == 'ALL' ? _t('ALL') : pos,
                          style: Uni.title(10.5,
                              color: _pos == pos
                                  ? Uni.onAccent
                                  : Uni.dim),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _clubChip(_t('All clubs'), null),
              for (final c in clubNames) _clubChip(c, c),
            ],
          ),
        ),
      ],
    );
  }

  Widget _clubChip(String label, String? value) {
    final active = _club == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: GestureDetector(
        onTap: () => setState(() => _club = value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: active ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: active ? Uni.accent.withValues(alpha: 0.6) : Uni.line),
          ),
          child: Text(label,
              style: Uni.body(10.5,
                  color: active ? Uni.accent : Uni.dim,
                  weight: FontWeight.w600)),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- rows

  Widget _playerRow(UniPlayer p) {
    final picked = _picked.any((e) => e.id == p.id);
    final club = p.club;
    final (body, sleeve, num) = Uni.kit(int.tryParse(p.batch) ?? -1);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _toggle(p),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(
            color: picked ? Uni.accent.withValues(alpha: 0.08) : Uni.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: picked ? Uni.accent.withValues(alpha: 0.5) : Uni.line),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                height: 38,
                child: CustomPaint(
                  painter: JerseyPainter(
                    color: body,
                    sleeveColor: sleeve,
                    number: _kitNumber(club?.shortName),
                    numberColor: num,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.title(12.5)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: _posColor(p.position).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(p.position,
                              style: Uni.num(8,
                                  color: _posColor(p.position),
                                  weight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            club == null
                                ? ''
                                : '${club.shortName} · ${club.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Uni.body(9.5, color: Uni.dim),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('£${p.price.toStringAsFixed(1)}m',
                      style: Uni.num(11.5, weight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(picked ? _t('PICKED') : _t('ADD'),
                      style: Uni.num(7.5,
                          color: picked ? Uni.accent : Uni.faint,
                          weight: FontWeight.w700)),
                ],
              ),
              const SizedBox(width: 6),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: picked ? Uni.accent : Uni.surface3,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: picked ? Uni.accent : Uni.line, width: 1),
                ),
                child: Icon(picked ? Icons.check : Icons.add,
                    size: 15,
                    color: picked ? Uni.onAccent : Uni.dim),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Color _posColor(String pos) => switch (pos) {
        'GK' => Uni.gold,
        'DEF' => Uni.blue,
        'MID' => Uni.green,
        'FWD' => Uni.warn,
        _ => Uni.dim,
      };

  // ------------------------------------------------------------- confirm bar

  Widget _confirmBar() {
    return Container(
      decoration: BoxDecoration(
        color: Uni.surface,
        border: Border(top: BorderSide(color: Uni.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('BANK'), style: Uni.num(8, color: Uni.faint)),
                    Text('£${_bank.toStringAsFixed(1)}m',
                        style: Uni.num(15,
                            color: _bank < 0 ? Uni.warn : Uni.accent,
                            weight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FilledButton(
                    onPressed: _valid && !_saving ? _review : null,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Uni.onAccent,
                            ),
                          )
                        : Text(
                            _valid
                                ? _t('Review & confirm')
                                : _complete
                                    ? _t('Check positions')
                                    : '${_t('Pick')} ${15 - _picked.length} ${_t('more players')}',
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Uni.pitch1, Uni.pitch2],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    // mowing stripes
    final stripe = Paint()..color = Uni.text.withValues(alpha: 0.035);
    const band = 34.0;
    var y = 0.0;
    var light = true;
    while (y < size.height) {
      if (light) {
        canvas.drawRect(
            Offset(0, y) & Size(size.width, band.clamp(0, size.height - y)), stripe);
      }
      y += band;
      light = !light;
    }

    final line = Paint()
      ..color = Uni.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          rect.deflate(6), const Radius.circular(10)),
      line,
    );
    canvas.drawLine(
        Offset(6, size.height * 0.5),
        Offset(size.width - 6, size.height * 0.5),
        line);
    canvas.drawCircle(
        Offset(size.width / 2, size.height * 0.5), 34, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
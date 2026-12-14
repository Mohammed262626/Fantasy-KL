import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';
import 'uni_pitch.dart';

/// Home > My Team — next opponent + difficulty, drag-to-swap, C/V.
/// Lineup edits are staged locally and written with the Save button.
class MyTeamTab extends ConsumerStatefulWidget {
  const MyTeamTab({super.key});

  @override
  ConsumerState<MyTeamTab> createState() => _MyTeamTabState();
}

class _MyTeamTabState extends ConsumerState<MyTeamTab> {
  // Staged lineup. Null until the first squad snapshot is loaded.
  List<String>? _starters;
  List<String>? _bench;
  String? _captain;
  String? _vice;
  String? _synced;
  String? _squadId;
  String? _userId;
  bool _draftTried = false;

  // Drag state.
  String? _draggingId;
  Set<String> _targets = const {};

  bool _saving = false;

  static const _posOrder = {'GK': 0, 'DEF': 1, 'MID': 2, 'FWD': 3};

  // ------------------------------------------------------------------ sync

  String _signature(UniSquad s) => [
    for (final p in s.starters) '${p.player.id}:${p.slot}',
    '|',
    for (final p in s.bench) '${p.player.id}:${p.subOrder}:${p.slot}',
    '|',
    s.captain?.player.id ?? '',
    s.vice?.player.id ?? '',
  ].join(',');

  void _syncFromSquad(UniSquad s) {
    final sig = _signature(s);
    // Switching accounts must never carry the previous manager's staged
    // lineup: drop local edits the moment the squad belongs to another user.
    if (_userId != null && _userId != s.userId) {
      _starters = null;
      _bench = null;
      _captain = null;
      _vice = null;
      _synced = null;
      _draftTried = false;
    }
    _squadId = s.id;
    _userId = s.userId;
    // A transfer swaps players in the roster underneath us. If a staged player
    // is no longer in the squad (sold), the staged edit can never be saved, so
    // drop it and adopt the fresh server lineup instead of showing a stale one
    // that still references the sold player.
    final roster = s.players.map((p) => p.player.id).toSet();
    if (_starters != null &&
        [..._starters!, ...?_bench].any((id) => !roster.contains(id))) {
      _starters = null;
      _bench = null;
      _captain = null;
      _vice = null;
      _synced = null;
      _draftTried = false;
    }
    if (_starters != null && _isDirty(s)) return; // keep unsaved edits
    if (_synced == sig && _starters != null) return;
    _starters = s.starters.map((p) => p.player.id).toList();
    _bench = s.bench.map((p) => p.player.id).toList();
    _captain = s.captain?.player.id;
    _vice = s.vice?.player.id;
    _synced = sig;
    if (!_draftTried) {
      _draftTried = true;
      // A lineup staged before the app/tab was closed should not be lost.
      unawaited(_restoreDraft(s));
    }
  }

  // ----------------------------------------------------------- draft autosave

  static String _draftKey(String uid, String squadId) =>
      'uni_lineup_draft_${uid}_$squadId';

  Future<void> _restoreDraft(UniSquad s) async {
    final uid = s.userId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftKey(uid, s.id));
      if (raw == null || !mounted) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final starters = (j['starters'] as List?)?.cast<String>() ?? const [];
      final bench = (j['bench'] as List?)?.cast<String>() ?? const [];
      final ids = s.players.map((p) => p.player.id).toSet();
      final all = [...starters, ...bench];
      if (starters.length != 11 ||
          bench.length != 4 ||
          all.toSet().length != 15 ||
          !all.every(ids.contains)) {
        await prefs.remove(_draftKey(uid, s.id));
        return;
      }

      // Reject a draft that no longer forms a legal XI (e.g. written by an
      // older build or after a transfer changed positions).
      final positions = {
        for (final p in s.players) p.player.id: p.player.position,
      };
      var gk = 0, def = 0, mid = 0, fwd = 0;
      for (final id in starters) {
        switch (positions[id]) {
          case 'GK':
            gk++;
          case 'DEF':
            def++;
          case 'MID':
            mid++;
          case 'FWD':
            fwd++;
        }
      }
      if (gk != 1 ||
          def < 3 ||
          def > 5 ||
          mid < 2 ||
          mid > 5 ||
          fwd < 1 ||
          fwd > 3) {
        await prefs.remove(_draftKey(uid, s.id));
        return;
      }

      var captain = _nonEmptyId(j['captain']);
      var vice = _nonEmptyId(j['vice']);
      if (!starters.contains(captain)) captain = null;
      if (!starters.contains(vice) || vice == captain) vice = null;

      if (!mounted || _isDirty(s)) return; // user already started editing
      setState(() {
        _starters = List<String>.from(starters);
        _bench = List<String>.from(bench);
        _captain = captain;
        _vice = vice;
        _synced = _signature(s);
      });
    } catch (_) {
      // Corrupt draft — ignore it and keep the server lineup.
    }
  }

  void _persistDraft() {
    final uid = _userId;
    final squadId = _squadId;
    if (uid == null || squadId == null || _starters == null) return;
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _draftKey(uid, squadId),
          jsonEncode({
            'starters': _starters,
            'bench': _bench,
            'captain': _captain,
            'vice': _vice,
          }),
        );
      } catch (_) {}
    }());
  }

  Future<void> _clearDraft() async {
    final uid = _userId;
    final squadId = _squadId;
    if (uid == null || squadId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey(uid, squadId));
    } catch (_) {}
  }

  static String? _nonEmptyId(Object? raw) {
    final s = (raw ?? '').toString().trim();
    return s.isEmpty ? null : s;
  }

  bool _isDirty(UniSquad s) {
    if (_starters == null) return false;
    final serverStarters = s.starters.map((p) => p.player.id).toList();
    final serverBench = s.bench.map((p) => p.player.id).toList();
    return !_sameList(_starters!, serverStarters) ||
        !_sameList(_bench!, serverBench) ||
        _captain != s.captain?.player.id ||
        _vice != s.vice?.player.id;
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Map<String, UniSquadPlayer> _byId(UniSquad s) => {
    for (final p in s.players) p.player.id: p,
  };

  /// A copy of [s] with the staged XI/bench/captain applied, so the pitch
  /// reflects drags immediately (before saving).
  UniSquad _stagedSquad(UniSquad s, Map<String, UniSquadPlayer> byId) {
    final starters = _starters ?? const <String>[];
    final bench = _bench ?? const <String>[];
    final players = <UniSquadPlayer>[
      for (var i = 0; i < starters.length; i++)
        if (byId[starters[i]] != null)
          _copy(
            byId[starters[i]]!,
            starter: true,
            slot: i + 1,
            captain: starters[i] == _captain,
            vice: starters[i] == _vice,
          ),
      for (var i = 0; i < bench.length; i++)
        if (byId[bench[i]] != null)
          _copy(
            byId[bench[i]]!,
            starter: false,
            slot: i + 12,
            subOrder: i + 1,
            captain: false,
            vice: false,
          ),
    ];
    return UniSquad(
      id: s.id,
      userId: s.userId,
      name: s.name,
      bank: s.bank,
      freeTransfers: s.freeTransfers,
      players: players,
    );
  }

  static UniSquadPlayer _copy(
    UniSquadPlayer p, {
    required bool starter,
    int? slot,
    int? subOrder,
    bool? captain,
    bool? vice,
  }) => UniSquadPlayer(
    id: p.id,
    player: p.player,
    isStarter: starter,
    isCaptain: captain ?? false,
    isVice: vice ?? false,
    subOrder: subOrder,
    slot: slot,
    createdAt: p.createdAt,
    purchasePrice: p.purchasePrice,
  );

  // -------------------------------------------------------------- drag/drop

  Set<String> _targetsFor(UniSquad s, String draggedId) {
    final byId = _byId(s);
    final isStarter = _starters!.contains(draggedId);
    final pool = isStarter ? _bench! : _starters!;
    return {
      for (final id in pool)
        if (id != draggedId && _swapLegal(byId, draggedId, id)) id,
    };
  }

  bool _swapLegal(Map<String, UniSquadPlayer> byId, String aId, String bId) {
    final aStarter = _starters!.contains(aId);
    final bStarter = _starters!.contains(bId);
    if (aStarter == bStarter) return false; // starter <-> bench only
    final a = byId[aId];
    final b = byId[bId];
    if (a == null || b == null) return false;
    if (a.player.position == b.player.position) return true;

    // Cross-position: the resulting XI must stay legal.
    final next = List<String>.from(_starters!);
    if (aStarter) {
      next[next.indexOf(aId)] = bId;
    } else {
      next[next.indexOf(bId)] = aId;
    }
    var gk = 0, def = 0, mid = 0, fwd = 0;
    for (final id in next) {
      switch (byId[id]?.player.position) {
        case 'GK':
          gk++;
        case 'DEF':
          def++;
        case 'MID':
          mid++;
        case 'FWD':
          fwd++;
      }
    }
    return gk == 1 &&
        def >= 3 &&
        def <= 5 &&
        mid >= 2 &&
        mid <= 5 &&
        fwd >= 1 &&
        fwd <= 3;
  }

  void _startDrag(UniSquad s, UniSquadPlayer sp) {
    setState(() {
      _draggingId = sp.player.id;
      _targets = _targetsFor(s, sp.player.id);
    });
  }

  void _endDrag() {
    if (_draggingId == null && _targets.isEmpty) return;
    setState(() {
      _draggingId = null;
      _targets = const {};
    });
  }

  void _swap(UniSquad s, String aId, String bId) {
    final byId = _byId(s);
    if (!_swapLegal(byId, aId, bId)) {
      _snack(context, _t('Invalid formation'));
      return;
    }
    setState(() {
      final aStarter = _starters!.contains(aId);
      if (aStarter) {
        final i = _starters!.indexOf(aId);
        final j = _bench!.indexOf(bId);
        _starters![i] = bId;
        _bench![j] = aId;
      } else {
        final i = _bench!.indexOf(aId);
        final j = _starters!.indexOf(bId);
        _bench![i] = bId;
        _starters![j] = aId;
      }
      _sortBench(byId);
      // C/V must stay in the XI. If the armband followed a player to the
      // bench, hand it to the first legal starter instead of leaving the
      // squad without a captain (that used to crash the save RPC).
      if (_captain != null && !_starters!.contains(_captain)) {
        _captain = _starters!.first;
      }
      if (_vice == null || _vice == _captain || !_starters!.contains(_vice)) {
        _vice = _nextStarter(_captain);
      }
      _draggingId = null;
      _targets = const {};
    });
    _persistDraft();
  }

  /// First starter different from [avoid], or null when there is only one.
  String? _nextStarter(String? avoid) {
    for (final id in _starters ?? const <String>[]) {
      if (id != avoid) return id;
    }
    return avoid;
  }

  void _sortBench(Map<String, UniSquadPlayer> byId) {
    final before = List<String>.from(_bench!);
    final order = {for (var i = 0; i < before.length; i++) before[i]: i};
    _bench!.sort((a, b) {
      final pa = _posOrder[byId[a]?.player.position] ?? 4;
      final pb = _posOrder[byId[b]?.player.position] ?? 4;
      if (pa != pb) return pa.compareTo(pb);
      return (order[a] ?? 0).compareTo(order[b] ?? 0);
    });
  }

  // -------------------------------------------------------------------- save

  Future<void> _save(UniSquad squad) async {
    if (_saving) return;
    setState(() => _saving = true);
    final starters = List<String>.from(_starters!);
    final bench = List<String>.from(_bench!);

    // Never send a null armband: the RPC treats NULL as "clear" and older
    // installs crashed on it (NOT NULL violation). Fall back to the first
    // starter so every save leaves a legal captain + vice.
    var cap = _captain;
    var vice = _vice;
    if (cap == null || !starters.contains(cap)) cap = starters.first;
    if (vice == null || vice == cap || !starters.contains(vice)) {
      vice = starters.firstWhere((id) => id != cap, orElse: () => cap!);
    }
    final resolvedCap = cap;
    final resolvedVice = vice;

    try {
      final client = Supabase.instance.client;
      await client.rpc(
        'uni_set_lineup',
        params: {'p_starters': starters, 'p_bench': bench},
      );
      if (resolvedCap != squad.captain?.player.id ||
          resolvedVice != squad.vice?.player.id) {
        await client.rpc(
          'uni_set_captain',
          params: {
            'p_captain': resolvedCap,
            'p_vice': resolvedVice == resolvedCap ? null : resolvedVice,
          },
        );
      }
      await _clearDraft();
      ref.invalidate(uniSquadProvider);
      await ref.read(uniSquadProvider.future);
      if (!mounted) return;
      setState(() {
        _starters = null;
        _bench = null;
        _synced = null;
        _draftTried = false;
        _draggingId = null;
        _targets = const {};
      });
      _snack(context, _t('Lineup saved.'));
    } on PostgrestException catch (e) {
      if (mounted) _snack(context, _friendly(_t, e.message));
    } catch (_) {
      if (mounted) {
        _snack(
          context,
          _t('Could not save the lineup. Check your connection.'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------- captain

  Future<void> _openActions(
    UniSquad squad,
    UniSquadPlayer sp,
    bool locked,
  ) async {
    final isStarter = _starters!.contains(sp.player.id);
    final isCaptain = _captain == sp.player.id;
    final isVice = _vice == sp.player.id;
    final opp = ref.read(uniNextOpponentsProvider).value?[sp.player.clubId];

    final action = await showUniSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 9, bottom: 6),
              decoration: BoxDecoration(
                color: Uni.faint,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 38,
                    decoration: BoxDecoration(
                      color: sp.player.club?.color ?? Uni.green,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sp.player.name, style: Uni.title(16)),
                        const SizedBox(height: 2),
                        Text(
                          '${sp.player.position} · ${sp.player.club?.name ?? ''}'
                          '${opp == null ? '' : ' · vs ${opp.shortName} (${opp.home ? 'H' : 'A'})'}',
                          style: Uni.body(11, color: Uni.dim),
                        ),
                        if (sp.player.hasFlag) ...[
                          const SizedBox(height: 6),
                          UniAvailabilityLine(
                            status: sp.player.status,
                            reason: sp.player.availabilityReason,
                            returnGameweek: sp.player.returnGameweek,
                            textSize: 11,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (isCaptain)
                    _badge('C', Uni.accent)
                  else if (isVice)
                    _badge('V', Uni.surface3),
                ],
              ),
            ),
            const Divider(),
            _action(
              ctx,
              isCaptain ? Icons.star_outline_rounded : Icons.star_rounded,
              isCaptain ? _t('Remove captain') : _t('Make captain'),
              'captain',
              enabled: !locked && isStarter,
            ),
            _action(
              ctx,
              Icons.workspace_premium_outlined,
              isVice ? _t('Remove vice-captain') : _t('Make vice-captain'),
              'vice',
              enabled: !locked && isStarter && !isCaptain,
            ),
            if (!isStarter)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
                child: Text(
                  _t('Only a starter can wear the armband.'),
                  style: Uni.body(10.5, color: Uni.faint),
                ),
              ),
            _action(ctx, Icons.info_outline_rounded, _t('Player info'), 'info'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (action == null || !mounted) return;

    switch (action) {
      case 'captain':
        setState(() {
          if (isCaptain) {
            _captain = _nextStarter(sp.player.id);
            if (_vice == null || _vice == _captain) {
              _vice = _nextStarter(_captain);
            }
          } else {
            _captain = sp.player.id;
            if (_vice == _captain) _vice = _nextStarter(_captain);
          }
        });
        _persistDraft();
      case 'vice':
        setState(() {
          if (isVice) {
            _vice = _nextStarter(_captain);
          } else {
            _vice = sp.player.id;
          }
        });
        _persistDraft();
      case 'info':
        await _info(sp);
    }
  }

  Widget _badge(String letter, Color bg) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      shape: BoxShape.circle,
      border: Border.all(color: Uni.line),
    ),
    child: Text(
      letter,
      style: Uni.num(
        10,
        color: bg == Uni.gold ? Uni.onAccent : Uni.text,
        weight: FontWeight.w800,
      ),
    ),
  );

  Widget _action(
    BuildContext ctx,
    IconData icon,
    String label,
    String value, {
    bool enabled = true,
  }) {
    return ListTile(
      enabled: enabled,
      dense: true,
      leading: Icon(icon, size: 20, color: enabled ? Uni.accent : Uni.faint),
      title: Text(
        label,
        style: Uni.body(13, color: enabled ? Uni.text : Uni.faint),
      ),
      onTap: enabled ? () => Navigator.of(ctx).pop(value) : null,
    );
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final squadAsync = ref.watch(uniSquadProvider);
    final gw = ref.watch(uniCurrentGameweekProvider).value;
    final opponents = ref.watch(uniNextOpponentsProvider).value ?? const {};
    final difficulty = ref.watch(uniClubDifficultyProvider).value ?? const {};

    return squadAsync.when(
      loading: () =>
          Center(child: CircularProgressIndicator(color: Uni.accent)),
      error: (e, _) => _Message(
        icon: Icons.cloud_off_rounded,
        text: _t('Could not load your squad.'),
        onRetry: () => ref.invalidate(uniSquadProvider),
      ),
      data: (squad) {
        if (squad == null) {
          return _Message(
            icon: Icons.groups_rounded,
            text: _t('No squad yet.'),
          );
        }
        _syncFromSquad(squad);

        final locked = gw?.isLocked ?? false;
        final dirty = _isDirty(squad);
        final star = squad.players.isEmpty
            ? null
            : (squad.players.toList()
                    ..sort((a, b) => b.player.price.compareTo(a.player.price)))
                  .first
                  .player
                  .id;

        return Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final pitchHeight =
                      box.maxHeight -
                      18 - // list padding
                      26 - // gameweek header
                      (locked ? 58 : 0); // locked banner
                  return ListView(
                    padding: const EdgeInsets.only(top: 4, bottom: 18),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        child: _gwHeader(gw),
                      ),
                      if (locked)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
                          child: _LockedBanner(),
                        ),
                      UniPitch(
                        squad: _stagedSquad(squad, _byId(squad)),
                        mode: PitchMode.opponent,
                        opponents: opponents,
                        difficulty: difficulty,
                        starId: star,
                        availableHeight: pitchHeight,
                        draggable: true,
                        locked: locked,
                        draggingId: _draggingId,
                        dropTargets: _targets,
                        onDragStarted: (sp) => _startDrag(squad, sp),
                        onDragEnded: _endDrag,
                        onSwap: (from, to) => _swap(squad, from, to),
                        onTap: (sp) => _openActions(squad, sp, locked),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (dirty) _saveBar(squad, locked),
          ],
        );
      },
    );
  }

  Widget _gwHeader(UniGameweek? gw) {
    if (gw == null) return const SizedBox.shrink();
    final isOpen = gw.isNextWindow;
    final label = gw.isFinished
        ? _t('Finished')
        : gw.isLive
        ? _t('Live')
        : isOpen
        ? _t('Open window')
        : _t('Locked');
    final color = gw.isFinished
        ? Uni.faint
        : gw.isLive
        ? Uni.amber
        : isOpen
        ? Uni.accent
        : Uni.warn;
    return Row(
      children: [
        Flexible(
          child: Text(
            '${_t('Gameweek')} ${gw.number}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Uni.num(11, color: Uni.faint),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Text(label, style: Uni.num(7.5, color: color)),
        ),
        const Spacer(),
        if (isOpen)
          Flexible(
            child: Text(
              _t('Next gameweek'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: Uni.body(9.5, color: Uni.faint),
            ),
          ),
      ],
    );
  }

  Future<void> _discard(UniSquad squad) async {
    await _clearDraft();
    if (!mounted) return;
    setState(() {
      _starters = null;
      _bench = null;
      _captain = null;
      _vice = null;
      _synced = null;
      _draftTried = false;
      _draggingId = null;
      _targets = const {};
    });
    _snack(context, _t('Unsaved changes discarded.'));
  }

  Widget _saveBar(UniSquad squad, bool locked) {
    return Container(
      decoration: BoxDecoration(
        color: Uni.surface,
        border: Border(top: BorderSide(color: Uni.line)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Icon(
              locked ? Icons.lock_clock : Icons.edit_note_rounded,
              size: 18,
              color: locked ? Uni.warn : Uni.amber,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                locked ? _t('Locked — deadline passed') : _t('Unsaved changes'),
                style: Uni.body(12, color: locked ? Uni.warn : Uni.amber),
              ),
            ),
            IconButton(
              tooltip: _t('Reset unsaved changes'),
              onPressed: _saving ? null : () => _discard(squad),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.undo_rounded, size: 18, color: Uni.dim),
            ),
            FilledButton(
              onPressed: _saving || locked ? null : () => _save(squad),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
              ),
              child: _saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Uni.onAccent,
                      ),
                    )
                  : Text(locked ? _t('Locked') : _t('Save team')),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- misc

  Future<void> _info(UniSquadPlayer sp) async {
    await showUniSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(sp.player.name, style: Uni.title(18)),
              const SizedBox(height: 6),
              _infoRow(_t('Position'), sp.player.position),
              _infoRow(_t('Club'), sp.player.club?.name ?? '—'),
              _infoRow(
                _t('Status'),
                sp.player.isActive ? _t('Available') : _t('Unavailable'),
              ),
              _infoRow(
                _t('Role'),
                _starters!.contains(sp.player.id)
                    ? _t('Starting XI')
                    : _t('Substitute'),
              ),
              const SizedBox(height: 10),
              Text(
                _t('Points and prices live in the Points and Transfers tabs.'),
                style: Uni.body(10.5, color: Uni.faint),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 100,
          child: Text(label, style: Uni.body(11.5, color: Uni.dim)),
        ),
        Expanded(child: Text(value, style: Uni.body(12))),
      ],
    ),
  );

  static String _friendly(
    String Function(String) t,
    String raw,
  ) => switch (raw) {
    'deadline_passed' => t('The deadline has passed — your squad is locked.'),
    'no_squad' => t('No squad found. Reload and try again.'),
    'captain_not_starting' => t('The captain must be in the starting XI.'),
    'vice_not_starting' => t('The vice-captain must be in the starting XI.'),
    'same_player' => t('Captain and vice must be different players.'),
    'invalid_formation' => t('Invalid formation'),
    'invalid_player' => t('One of the players is no longer in your squad.'),
    'duplicate_player' => t('The same player appears twice in the lineup.'),
    'starters_size' => t('The starting XI must contain exactly 11 players.'),
    'bench_size' => t('The bench must contain exactly 4 players.'),
    'player_in_both' => t(
      'A player cannot be both a starter and a substitute.',
    ),
    // Never surface the raw database message to the manager.
    _ => t('Something went wrong. Please try again.'),
  };

  String _t(String key) => AppStrings.of(context).t(key);

  void _snack(BuildContext context, String text) => showUniToast(context, text);
}

class _LockedBanner extends StatelessWidget {
  const _LockedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Uni.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Uni.amber.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_clock, size: 16, color: Uni.amber),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              AppStrings.of(
                context,
              ).t('Deadline passed — swaps and captain changes are locked.'),
              style: Uni.body(11, color: Uni.amber),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: Uni.dim),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: Uni.body(12.5)),
            if (onRetry != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onRetry,
                child: Text(AppStrings.of(context).t('Retry')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/paper_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/kamsa_segments.dart';
import '../../core/kamsa_top_bar.dart';
import '../../core/lineup.dart';
import '../../core/models.dart';
import '../../core/selection_rules.dart';
import '../../core/skeleton_pages.dart';
import '../../core/invalidate.dart';
import '../../core/paper_dialog.dart';
import '../../core/paper_theme.dart';
import '../../core/player_avatar.dart';
import 'squad_list_tab.dart';
import '../../core/theme.dart';
import '../home/home_providers.dart';
import 'deadline_banner.dart';
import 'pitch_providers.dart';
import 'pitch_stats_row.dart';
import 'player_picker_sheet.dart';

/// تشكيلتي — faithKamsa Pitch (design/05-pitch, design/11-pitch-colors).
/// FPL rules: 15-man squad, 11 starters (1 GK, 3-5 DEF, 2-5 MID, 1-3 FWD),
/// 4 substitutes in priority order.
class PitchScreen extends ConsumerStatefulWidget {
  const PitchScreen({super.key});

  @override
  ConsumerState<PitchScreen> createState() => _PitchScreenState();
}

class _PitchScreenState extends ConsumerState<PitchScreen>
    with WidgetsBindingObserver {
  // lineup draft — starters 0..10, bench 0..3 (player ids, null = empty)
  final List<String?> _starters = List<String?>.filled(11, null);
  final List<String?> _bench = List<String?>.filled(4, null);
  String? _captain;
  String? _vice;
  bool _saving = false;
  bool _dragHintSeen = false;
  bool _lineupReady = false;
  bool _blocked = false;
  bool _creatingEntry = false;
  bool _hasSavedLineup = false;

  /// Player id that just changed (add / swap) — drives the 900ms ink mark.
  String? _justChanged;
  Timer? _justChangedTimer;
  SharedPreferences? _prefsCache;
  String? _lastDraftKey;
  FEntry? _entry;

  /// Selected tab (0 تشكيلتي · 1 النقاط · 2 الانتقالات).
  int _tab = 0;
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _restorePrefs();
    WidgetsBinding.instance.addObserver(this);
    SharedPreferences.getInstance().then((p) {
      _prefsCache = p;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      unawaited(_saveDraft());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_saveDraft());
    _scroll.dispose();
    _justChangedTimer?.cancel();
    super.dispose();
  }

  void _setTab(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _restorePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _dragHintSeen = prefs.getBool('pitch_drag_hint_seen') ?? false;
    });
  }

  // ---------------------------------------------------------------- helpers

  bool _isBench(int slot) => slot >= 100;

  String? _idAt(int slot) => slot >= 100 ? _bench[slot - 100] : _starters[slot];

  void _setId(int slot, String? id) {
    if (slot >= 100) {
      _bench[slot - 100] = id;
    } else {
      _starters[slot] = id;
    }
    unawaited(_saveDraft());
  }

  FSquadPlayer? _byId(List<FSquadPlayer> squad, String? id) =>
      id == null ? null : squad.where((s) => s.playerId == id).firstOrNull;

  ({int gk, int def, int mid, int fwd}) _counts(List<FSquadPlayer> squad) {
    var gk = 0, def = 0, mid = 0, fwd = 0;
    for (final id in _starters) {
      final p = _byId(squad, id)?.player;
      if (p == null) continue;
      if (p.isGk) {
        gk++;
      } else if (p.isDef) {
        def++;
      } else if (p.isMid) {
        mid++;
      } else {
        fwd++;
      }
    }
    return (gk: gk, def: def, mid: mid, fwd: fwd);
  }

  bool _validXI(List<FSquadPlayer> squad) {
    final c = _counts(squad);
    return _starters.every((id) => id != null) &&
        c.gk == 1 &&
        c.def >= 3 &&
        c.def <= 5 &&
        c.mid >= 2 &&
        c.mid <= 5 &&
        c.fwd >= 1 &&
        c.fwd <= 3;
  }

  String _formationLabel(List<FSquadPlayer> squad) {
    final c = _counts(squad);
    if (c.gk == 0) return '—';
    return '${c.def}-${c.mid}-${c.fwd}';
  }

  /// A swap is legal if the XI still holds exactly one keeper (whenever the
  /// squad has one) and no more than one keeper among the starters.
  bool _canSwap(int a, int b, List<FSquadPlayer> squad) {
    if (a == b) return false;
    final aId = _idAt(a), bId = _idAt(b);
    if (aId == null && bId == null) return false;

    _setId(a, bId);
    _setId(b, aId);
    final c = _counts(squad);
    _setId(a, aId);
    _setId(b, bId);

    if (c.gk > 1) return false;
    final squadHasGk = squad.any((s) => s.player.isGk);
    if (squadHasGk && c.gk == 0) return false;

    // Hard upper bounds (never exceed FPL maxes)
    if (c.def > 5 || c.mid > 5 || c.fwd > 3) return false;

    // Full legality when XI complete (11 starters); lower-bound checks near complete
    final filled = _starters.whereType<String>().length;
    if (filled >= 11) {
      if (c.gk != 1) return false;
      if (c.def < 3 || c.def > 5) return false;
      if (c.mid < 2 || c.mid > 5) return false;
      if (c.fwd < 1 || c.fwd > 3) return false;
    } else if (filled >= 10) {
      if (c.def < 3 || c.mid < 2 || c.fwd < 1) return false;
    }
    return true;
  }

  Future<void> _createEntryIfNeeded() async {
    // The dialog owns (and disposes) its controller: removing it here while the
    // exit animation still paints the field crashed the route.
    final teamName = await CreateTeamDialog.show(context);
    if (teamName == null || !mounted) return;

    setState(() => _creatingEntry = true);
    try {
      await ref.read(dbProvider).rpc('create_my_entry', params: {'p_name': teamName});
      await invalidateGameData(ref);
      if (mounted) {
        _snack('تم إنشاء فريقك — اختار لاعبيك');
        context.go('/build-squad');
      }
    } catch (e) {
      if (mounted) _snack(squadErrorAr(_errText(e)));
    } finally {
      if (mounted) setState(() => _creatingEntry = false);
    }
  }

  String _errText(Object e) {
    final s = e.toString();
    final i = s.indexOf('"');
    final j = s.lastIndexOf('"');
    if (i >= 0 && j > i) return s.substring(i + 1, j);
    return s;
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  List<FSquadPlayer> _currentSquad() {
    final entry = _entry;
    if (entry == null) return const <FSquadPlayer>[];
    return ref.read(squadProvider(entry.id)).value ?? const <FSquadPlayer>[];
  }

  /// Slots of the starting XI grouped into pitch rows (GK/DEF/MID/FWD).
  /// Empty slots are distributed so the board stays fillable in a legal shape.
  ({List<int> gk, List<int> def, List<int> mid, List<int> fwd}) _rowSlots(
      List<FSquadPlayer> squad) {
    final gk = <int>[], def = <int>[], mid = <int>[], fwd = <int>[];
    final empty = <int>[];
    for (var i = 0; i < 11; i++) {
      final p = _byId(squad, _starters[i])?.player;
      if (p == null) {
        empty.add(i);
      } else if (p.isGk) {
        gk.add(i);
      } else if (p.isDef) {
        def.add(i);
      } else if (p.isMid) {
        mid.add(i);
      } else {
        fwd.add(i);
      }
    }
    for (final e in empty) {
      if (gk.isEmpty) {
        gk.add(e);
      } else if (def.length < 3) {
        def.add(e);
      } else if (mid.length < 2) {
        mid.add(e);
      } else if (fwd.isEmpty) {
        fwd.add(e);
      } else if (def.length < 5) {
        def.add(e);
      } else if (mid.length < 5) {
        mid.add(e);
      } else if (fwd.length < 3) {
        fwd.add(e);
      } else {
        mid.add(e);
      }
    }
    return (gk: gk, def: def, mid: mid, fwd: fwd);
  }

  Future<void> _openPicker({String? position, required int slot}) async {
    if (_blocked) return;
    final entry = _entry;
    if (entry == null) return _snack('أنشئ فريقك أولاً');
    final squad = _currentSquad();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => PlayerPickerSheet(
        squad: squad,
        position: position,
        onPicked: (p) => _addPlayer(p, slot),
      ),
    );
  }

  /// Adds the player to [slot]. Returns null on success, or the Arabic reason
  /// the server rejected it (shown inside the picker, not behind it).
  Future<String?> _addPlayer(FPlayer p, int slot) async {
    final entry = _entry;
    try {
      await ref.read(dbProvider).rpc('squad_add_player', params: {'p_player_id': p.id});
      if (entry != null) ref.invalidate(squadProvider(entry.id));
      if (mounted) {
        setState(() {
          _setId(slot, p.id);
          _markChanged(p.id);
        });
      }
      return null;
    } catch (e) {
      return squadErrorAr(_errText(e));
    }
  }

  /// Flags a chip for 900ms so the board shows "this just changed".
  void _markChanged(String playerId) {
    _justChangedTimer?.cancel();
    _justChanged = playerId;
    _justChangedTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _justChanged = null);
    });
  }

  Future<void> _removePlayer(FSquadPlayer sp) async {
    if (_blocked) return;
    final entry = _entry;
    try {
      await ref.read(dbProvider).rpc('squad_remove_player', params: {'p_player_id': sp.playerId});
      if (entry != null) ref.invalidate(squadProvider(entry.id));
      setState(() {
        for (var i = 0; i < 11; i++) {
          if (_starters[i] == sp.playerId) _starters[i] = null;
        }
        for (var i = 0; i < 4; i++) {
          if (_bench[i] == sp.playerId) _bench[i] = null;
        }
        if (_captain == sp.playerId) _captain = null;
        if (_vice == sp.playerId) _vice = null;
      });
    } catch (e) {
      _snack(squadErrorAr(_errText(e)));
    }
  }

  /// Hydrates the local draft from the server lineup (or a legal default).
  /// Called synchronously during build, so the first frame after the skeleton
  /// always has filled slots.
  // ------------------------------------------------------- draft autosave
  //
  // The board used to live only in memory: going to the background and being
  // killed by the OS lost the XI you had arranged. The transfers screen already
  // persisted its draft; this is the same idea (JSON in SharedPreferences).

  String? get _draftKey {
    final entry = _entry;
    if (entry == null) return null;
    final gw = ref.read(openGameweekProvider).value;
    if (gw == null) return null;
    return _lastDraftKey = 'pitch_draft_${entry.id}_${gw.id}';
  }

  Future<void> _saveDraft() async {
    // dispose() calls this after the widget is gone: never touch ref there
    final key = _lastDraftKey;
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({
        'starters': _starters,
        'bench': _bench,
        'captain': _captain,
        'vice': _vice,
      }),
    );
  }

  /// Local draft for this entry + gameweek, if it still fits the current squad.
  LineupDraft? _readSavedDraft(List<FSquadPlayer> squad) {
    final key = _draftKey;
    if (key == null) return null;
    final prefs = _prefsCache;
    final raw = prefs?.getString(key);
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final starters = (map['starters'] as List).cast<String>();
      final bench = (map['bench'] as List).cast<String>();
      final ids = <String>{...starters, ...bench};
      final squadIds = squad.map((s) => s.playerId).toSet();
      // a transfer may have removed someone since the draft was written
      if (ids.any((id) => !squadIds.contains(id)) || ids.length != 15) return null;
      final captain = map['captain'] as String?;
      final vice = map['vice'] as String?;
      return LineupDraft(
        starters: starters,
        bench: bench,
        captain: captain != null && ids.contains(captain) ? captain : null,
        vice: vice != null && ids.contains(vice) ? vice : null,
      );
    } catch (_) {
      return null;
    }
  }

  void _hydrateLineup(LineupDraft? draft, List<FSquadPlayer> squad) {
    // a local draft wins: it is the user's latest arrangement
    draft = _readSavedDraft(squad) ?? draft;
    if (draft == null) {
      _fillDefault(squad);
    } else {
      for (var i = 0; i < 11; i++) {
        _starters[i] = draft.starters[i];
      }
      for (var i = 0; i < 4; i++) {
        _bench[i] = draft.bench[i];
      }

      _captain = draft.captain != null && draft.starters.contains(draft.captain)
          ? draft.captain
          : draft.starters.first;
      _vice = draft.vice != null &&
              draft.starters.contains(draft.vice) &&
              draft.vice != _captain
          ? draft.vice
          : draft.starters.firstWhere((id) => id != _captain,
              orElse: () => _captain!);
    }
    _lineupReady = true;
  }

  /// Default 4-4-2: 1 GK + 4 DEF + 4 MID + 2 FWD starting, rest on the bench.
  void _fillDefault(List<FSquadPlayer> squad) {
    List<FSquadPlayer> byPos(bool Function(FPlayer) test) =>
        squad.where((s) => test(s.player)).toList()
          ..sort((a, b) => b.purchasedPrice.compareTo(a.purchasedPrice));

    final gks = byPos((p) => p.isGk);
    final defs = byPos((p) => p.isDef);
    final mids = byPos((p) => p.isMid);
    final fwds = byPos((p) => p.isFwd);

    final starters = <FSquadPlayer>[
      ...gks.take(1),
      ...defs.take(4),
      ...mids.take(4),
      ...fwds.take(2),
    ];
    final used = starters.map((s) => s.playerId).toSet();
    final bench = <FSquadPlayer>[
      ...gks.skip(1),
      ...defs.skip(4),
      ...mids.skip(4),
      ...fwds.skip(2),
    ].where((s) => !used.contains(s.playerId)).toList();

    for (var i = 0; i < 11; i++) {
      _starters[i] = i < starters.length ? starters[i].playerId : null;
    }
    for (var i = 0; i < 4; i++) {
      _bench[i] = i < bench.length ? bench[i].playerId : null;
    }
    if (starters.isNotEmpty) {
      final byPrice = [...starters]
        ..sort((a, b) => b.purchasedPrice.compareTo(a.purchasedPrice));
      _captain = byPrice.first.playerId;
      _vice = byPrice.length > 1 ? byPrice[1].playerId : null;
    }
  }

  Future<void> _saveLineup() async {
    if (_blocked) {
      return _snack('جارٍ تحديث التشكيلة — لحظة');
    }
    final entry = _entry;
    if (entry == null) return _snack('أنشئ فريقك أولاً');
    final squad = _currentSquad();
    if (squad.length != 15) return _snack(squadErrorAr('squad_incomplete'));
    if (!_validXI(squad)) return _snack(squadErrorAr('invalid_formation'));
    if (_captain == null) return _snack(squadErrorAr('no_captain'));
    if (_vice == null) return _snack(squadErrorAr('no_vice_captain'));
    if (_captain == _vice) return _snack(squadErrorAr('captain and vice must differ'));

    final gw = await ref.read(openGameweekProvider.future);
    if (gw == null) return _snack(squadErrorAr('no_open_gameweek'));

    setState(() => _saving = true);
    try {
      await ref.read(dbProvider).rpc('validate_and_save_lineup', params: {
        'p_gameweek_id': gw.id,
        'p_captain': _captain,
        'p_vice': _vice,
        'p_chip': null,
        'p_starters': _starters.whereType<String>().toList(),
        'p_bench': _bench.whereType<String>().toList(),
      });
      ref.invalidate(lineupDraftProvider((entryId: entry.id, gwId: gw.id)));
      // the captain/vice/XI just changed: home + standings must follow
      await invalidateGameData(ref, entryId: entry.id);
      if (mounted) _snack('تم حفظ التشكيلة ✓');
    } catch (e) {
      _snack(squadErrorAr(_errText(e)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------- sheet

  /// Where does this player sit on the board? (starter slot, else bench slot)
  int? _slotOf(String playerId) {
    for (var i = 0; i < 11; i++) {
      if (_starters[i] == playerId) return i;
    }
    for (var i = 0; i < 4; i++) {
      if (_bench[i] == playerId) return 99 + i;
    }
    return null;
  }

  void _slotMenu(int slot, FSquadPlayer sp) {
    if (_blocked) return;
    final isBench = _isBench(slot);
    // Removing a player would invalidate an already-saved XI, so it stays
    // behind "تبديل اللاعب" once a lineup exists. Before that (first-time or
    // partial squad) removal is just an undo and must be available.
    final canRemove = !_hasSavedLineup;
    showModalBottomSheet(
      context: context,
      backgroundColor: K.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _PlayerSheet(
        squadPlayer: sp,
        isBench: isBench,
        canRemove: canRemove,
        isCaptain: _captain == sp.playerId,
        isVice: _vice == sp.playerId,
        onCaptain: () {
          setState(() => _captain = sp.playerId);
          Navigator.pop(context);
          final e = _entry;
          if (e != null) invalidateGameData(ref, entryId: e.id);
        },
        onVice: () {
          setState(() => _vice = sp.playerId);
          Navigator.pop(context);
          final e = _entry;
          if (e != null) invalidateGameData(ref, entryId: e.id);
        },
        onSwitchRole: () {
          Navigator.pop(context);
          _promoteDemote(slot, sp);
        },
        onSwapPosition: () {
          Navigator.pop(context);
          _openSwapSlots(slot);
        },
        onSwitchPlayer: () {
          Navigator.pop(context);
          _openSwitchPicker(sp);
        },
        onRemove: () {
          Navigator.pop(context);
          _removePlayer(sp);
        },
      ),
    );
  }

  void _promoteDemote(int slot, FSquadPlayer sp) {
    if (_blocked) return;
    final squad = _currentSquad();
    int target = -1;
    if (_isBench(slot)) {
      // promote: swap with a starter of the same position first
      for (var i = 0; i < 11; i++) {
        final other = _byId(squad, _starters[i])?.player;
        if (other != null && other.position == sp.player.position) {
          target = i;
          break;
        }
      }
      if (target < 0) target = _starters.indexWhere((id) => id != null);
    } else {
      target = 100 + _bench.indexWhere((id) => id == null);
      if (target == 99) target = 100; // no empty bench slot (shouldn't happen)
    }
    if (target < 0 || target == slot) return;
    _swapSlots(slot, target);
  }

  void _openSwapSlots(int slot) {
    if (_blocked) return;
    _currentSquad();
    final squad = _currentSquad();
    final slots = List<int>.generate(11, (i) => i)
      ..removeWhere((s) => s == slot || _idAt(s) == null || _idAt(s) == _idAt(slot));
    if (slots.isEmpty) {
      _snack('لا يوجد متاح للتبديل');
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: K.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text('تبديل الموقع', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: K.text)),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: slots.length,
                separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                itemBuilder: (_, i) {
                  final s = slots[i];
                  final sp = _byId(squad, _idAt(s));
                  return ListTile(
                    leading: sp == null ? Icon(Icons.add_circle, color: K.cyan) : Icon(Icons.swap_horiz, color: K.cyan),
                    title: Text(sp?.player.name ?? 'فارغة', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(sp?.player.positionAr ?? ''),
                    trailing: Icon(Icons.arrow_forward_ios, size: 16, color: K.textDim),
                    onTap: () {
                      Navigator.pop(context);
                      if (_canSwap(slot, s, squad)) {
                        _swapSlots(slot, s);
                      } else {
                        _snack('التبديل غير مسموح');
                      }
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _swapSlots(int a, int b) {
    final squad = _currentSquad();
    if (!_canSwap(a, b, squad)) return;
    final aId = _idAt(a), bId = _idAt(b);
    _setId(a, bId);
    _setId(b, aId);
    unawaited(_saveDraft());
    if (_captain == aId) {
      _captain = bId;
    } else if (_captain == bId) {
      _captain = aId;
    }
    if (_vice == aId) {
      _vice = bId;
    } else if (_vice == bId) {
      _vice = aId;
    }
    setState(() {});
  }

  void _onSlotDrop(int from, int to, List<FSquadPlayer> squad) {
    if (_blocked) return;
    if (from == to) return;
    if (_canSwap(from, to, squad)) {
      _swapSlots(from, to);
    } else {
      _snack('تبديل غير مسموح — التشكيلة ستكون غير صالحة');
    }
  }

  void _markDragSeen() {
    if (!_dragHintSeen) {
      setState(() => _dragHintSeen = true);
      SharedPreferences.getInstance().then((p) => p.setBool('pitch_drag_hint_seen', true));
    }
  }

  Future<void> _openSwitchPicker(FSquadPlayer sp) async {
    if (_blocked) return;
    final entry = _entry;
    if (entry == null) return _snack('أنشئ فريقك أولاً');
    final squad = _currentSquad();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => PlayerPickerSheet(
        squad: squad,
        position: sp.player.position,
        replacingPlayerId: sp.playerId,
        onPicked: (p) async {
          Navigator.pop(context);
          try {
            // A squad change is a transfer: let the server enforce budget,
            // club/position limits and free-transfer hits, and remap the
            // saved lineup + captain/vice in one transaction.
            final res = await ref.read(dbProvider).rpc('apply_transfers', params: {
              'p_transfers': [
                {
                  'out': sp.playerId,
                  'in': p.id,
                  'expected_buy_price': p.price,
                  'expected_sell_price':
                      sellPriceFor(sp.purchasedPrice, sp.player.price),
                },
              ],
            });
            await invalidateGameData(ref, entryId: entry.id);
            if (!mounted) return null;
            setState(() {
              for (var i = 0; i < 11; i++) {
                if (_starters[i] == sp.playerId) _starters[i] = p.id;
              }
              for (var i = 0; i < 4; i++) {
                if (_bench[i] == sp.playerId) _bench[i] = p.id;
              }
              if (_captain == sp.playerId) _captain = p.id;
              if (_vice == sp.playerId) _vice = p.id;
              _markChanged(p.id);
            });
            final hits = res is Map ? ((res['hits'] as num?)?.toInt() ?? 0) : 0;
            _snack(hits > 0 ? 'تمت التبديلة — خصم $hits نقاط' : 'تمت التبديلة');
          } catch (e) {
            return squadErrorAr(_errText(e));
          }
          return null;
        },
      ),
    );
  }

  Widget _slotRow(List<FSquadPlayer> squad, List<int> slots,
      {required bool bench, String? position}) {
    if (slots.isEmpty) return const SizedBox.shrink();
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in slots)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: DragTarget<int>(
              onWillAcceptWithDetails: (_) => !_blocked,
              onAcceptWithDetails: (d) => _onSlotDrop(d.data, s, squad),
              builder: (context, candidate, _) {
                final sp = _byId(squad, _idAt(s));
                Widget makeChip() => _PlayerChip(
                      squadPlayer: sp,
                      slot: s,
                      isCaptain: _idAt(s) != null && _idAt(s) == _captain,
                      isVice: _idAt(s) != null && _idAt(s) == _vice,
                      justChanged: sp != null && _justChanged == sp.playerId,
                      order: bench ? s - 99 : null,
                      onTap: () {
                        if (sp == null) {
                          _openPicker(position: position, slot: s);
                        } else {
                          _slotMenu(s, sp);
                        }
                      },
                    );
                return Draggable<int>(
                  data: s,
                  dragAnchorStrategy: pointerDragAnchorStrategy,
                  onDragEnd: (_) => _markDragSeen(),
                  feedback: Material(
                    color: Colors.transparent,
                    child: Transform.scale(scale: 1.1, child: makeChip()),
                  ),
                  childWhenDragging: Opacity(opacity: 0.25, child: makeChip()),
                  // add / remove / swap animate instead of hard-cutting
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.92, end: 1).animate(anim),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(
                      key: ValueKey<String>(sp?.playerId ?? 'empty-$s'),
                      child: makeChip(),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
    return FittedBox(fit: BoxFit.scaleDown, child: row);
  }

  @override
  Widget build(BuildContext context) {
    final entryA = ref.watch(entryProvider);
    _entry = entryA.value;
    final squadAsync = entryA.value != null ? ref.watch(squadProvider(entryA.value!.id)) : null;
    final List<FSquadPlayer> squadList = squadAsync?.value ?? const <FSquadPlayer>[];

    final entry = entryA.value;
    final gwAsync = ref.watch(openGameweekProvider);
    final gw = gwAsync.value;
    final draftKey =
        (entry != null && gw != null) ? (entryId: entry.id, gwId: gw.id) : null;
    final draftAsync =
        draftKey == null ? null : ref.watch(lineupDraftProvider(draftKey));
    final draft = draftAsync?.value;

    // Stay on the skeleton until the squad, gameweek and saved lineup are all
    // available. This removes the empty-slot frame between data and hydration.
    final entryInitial = entryA.isLoading && !entryA.hasValue;
    final squadInitial = entry != null &&
        squadAsync != null &&
        squadAsync.isLoading &&
        !squadAsync.hasValue;
    final gwInitial = entry != null && gwAsync.isLoading && !gwAsync.hasValue;
    final draftInitial =
        draftAsync != null && draftAsync.isLoading && !draftAsync.hasValue;
    if (entryInitial || squadInitial || gwInitial || draftInitial) {
      return Scaffold(
        backgroundColor: K.canvas,
        body: SafeArea(bottom: false, child: PitchSkeleton()),
      );
    }

    // Hydrate synchronously on the first data frame.
    final squadIds = squadList.map((s) => s.playerId).toSet();
    _blocked = false;
    _hasSavedLineup = draft != null;
    if (entry != null) {
      if (!_lineupReady) {
        _hydrateLineup(draft, squadList);
      } else {
        final localIds = <String>{
          ..._starters.whereType<String>(),
          ..._bench.whereType<String>(),
          ?_captain,
        };
        final stale = localIds.any((id) => !squadIds.contains(id));
        if (stale) {
          // A transfer was applied elsewhere: replace the draft with the
          // remapped server lineup, or wait behind a progress bar until it
          // arrives (never show an empty slot).
          final draftFresh = draft == null ||
              draft.allIds.every((id) => squadIds.contains(id));
          if (draftFresh) {
            _hydrateLineup(draft, squadList);
          } else {
            _blocked = true;
          }
        }
      }
    }

    final rows = _rowSlots(squadList);
    final profile = ref.watch(myProfileProvider).value;

    return Scaffold(
      backgroundColor: K.canvas,
      body: SafeArea(
        bottom: false,
        child: PaperRefresh(
          onRefresh: () => refreshShared(ref),
          child: CustomScrollView(
                physics: kPaperScrollPhysics,
          controller: _scroll,
          slivers: [
            // shared top bar — KaMSA Fantasy + GW + budget (design/05-pitch)
            SliverToBoxAdapter(
              child: KamsaTopBar(
                gwNumber: gw?.number,
                subtitle: 'رابطة أطباء المستقبل (جامعة كسلا)',
                displayName: (profile?['display_name'] ?? '') as String,
                trailing: entryA.value == null
                    ? null
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: K.panel,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: K.lineDark),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('الميزانية:',
                                style: TextStyle(fontSize: 10.5, color: K.textDim)),
                            const SizedBox(width: 4),
                            Text(money(budgetInBank(squadList)),
                                style: GoogleFonts.jetBrainsMono(
                                    fontSize: 11.5, fontWeight: FontWeight.w700, color: K.primary)),
                          ],
                        ),
                      ),
              ),
            ),
            // ---------------- تشكيلتي · النقاط · الانتقالات ----------------
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: KamsaSegments(
                  labels: const ['الملعب', 'القائمة'],
                  index: _tab,
                  onChanged: _setTab,
                ),
              ),
            ),

            // resyncing after a transfer / save: keep the board, block input
            if (_blocked)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(14, 6, 14, 0),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: K.cyan,
                    backgroundColor: K.panel,
                  ),
                ),
              ),

            // ------------------------ tab 0 · تشكيلتي (the board) ----------
            if (_tab == 0) ...[
              // deadline banner (design #2) — hidden with no open gameweek
              if (gw != null) SliverToBoxAdapter(child: DeadlineBanner(gw: gw)),
              // 4-cell stats row (design #3)
              const SliverToBoxAdapter(child: PitchStatsRow()),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('تشكيلتي',
                            style: GoogleFonts.spaceGrotesk(
                                fontSize: 20, fontWeight: FontWeight.w800, color: K.text)),
                      ),
                      if (entryA.value != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                              color: K.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: K.outline)),
                          child: Text(
                              '${_formationLabel(squadList)} • ${_validXI(squadList) ? 'صالح' : 'غير صالح'}',
                              style: TextStyle(
                                  fontSize: 10, fontWeight: FontWeight.w700, color: K.cyan)),
                        ),
                    ],
                  ),
                ),
              ),
              if (entryA.value == null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 24, 14, 24),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(Icons.sports_soccer, size: 48, color: K.textDim),
                          const SizedBox(height: 8),
                          Text('أنشئ فريقك أولاً',
                              style: TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700, color: K.text)),
                          const SizedBox(height: 6),
                          FilledButton(
                              onPressed: _creatingEntry ? null : _createEntryIfNeeded,
                              child: _creatingEntry
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('إنشاء الفريق')),
                          if (_creatingEntry) ...[
                            const SizedBox(height: 8),
                            Text('جاري تجهيز فريقك…',
                                style: TextStyle(fontSize: 11.5, color: K.textDim)),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (squadList.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                            decoration: BoxDecoration(
                              color: K.cyan.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: K.cyan.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.sports_soccer, color: K.cyan, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'فريقك فارغ — ابنِ تشكيلتك الأولى على الملعب',
                                    style: TextStyle(fontSize: 11.5, color: K.text, height: 1.3),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                FilledButton(
                                  onPressed: () => context.go('/build-squad'),
                                  style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                                  child: const Text('ابدأ البناء'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (squadList.length < 15)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: K.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: K.amber.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, color: K.amber, size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'فريقك ناقص ${15 - squadList.length} لاعباً (${squadList.length}/15) — أكمل التشكيلة من الانتقالات',
                                    style: TextStyle(fontSize: 11, color: K.text, height: 1.3),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => context.go('/transfers'),
                                  child: const Text('الانتقالات'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      // pitch board — grows to fill the remaining height
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                          child: Container(
                            decoration: BoxDecoration(
                                color: K.header,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: K.lineDark)),
                            child: CustomPaint(
                              painter: const _PitchPainter(),
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 280),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    _slotRow(squadList, rows.gk, bench: false, position: 'GK'),
                                    _slotRow(squadList, rows.def, bench: false, position: 'DEF'),
                                    _slotRow(squadList, rows.mid, bench: false, position: 'MID'),
                                    _slotRow(squadList, rows.fwd, bench: false, position: 'FWD'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!_dragHintSeen)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                                color: K.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: K.cyan.withValues(alpha: 0.3))),
                            child: Row(
                              children: [
                                Icon(Icons.touch_app, color: K.cyan, size: 18),
                                const SizedBox(width: 6),
                                Expanded(
                                    child: Text('اسحب اللاعبين لمبادلة المواقع',
                                        style: TextStyle(fontSize: 11, color: K.text))),
                                TextButton(onPressed: _markDragSeen, child: const Text('فهمت')),
                              ],
                            ),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.event_seat, size: 16, color: K.textDim),
                                const SizedBox(width: 6),
                                Text('البدلاء',
                                    style: GoogleFonts.spaceGrotesk(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: K.text)),
                                const Spacer(),
                                Text('رتّبهم بالسحب',
                                    style: TextStyle(fontSize: 10, color: K.textDim)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                  color: K.surface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: K.outline)),
                              child: Center(
                                  child: _slotRow(squadList, const [100, 101, 102, 103],
                                      bench: true)),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _saveLineup,
                            icon: _saving
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.save_outlined),
                            label: const Text('حفظ التشكيلة'),
                            style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],

            // ------------------------ tab 1 · القائمة ----------------------
            if (_tab == 1)
              SliverToBoxAdapter(
                child: SquadListTab(
                  squad: squadList,
                  starterIds: _starters.whereType<String>().toList(),
                  benchIds: _bench.whereType<String>().toList(),
                  captainId: _captain,
                  viceId: _vice,
                  bank: 100.0 - squadList.fold<double>(0, (a, b) => a + b.purchasedPrice),
                  freeTransfers: entry?.bank ?? 1,
                  onOpen: (sp) {
                    final slot = _slotOf(sp.playerId);
                    if (slot != null) _slotMenu(slot, sp);
                  },
                ),
              ),

          ],
        ),
            ),
      ),
    );
  }
}

// ================= Pitch painter (stripes + FPL markings) =================

class _PitchPainter extends CustomPainter {
  const _PitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const band = 44.0;
    final gr1 = Paint()..color = K.grass1;
    var y = 0.0;
    while (y < size.height) {
      canvas.drawRect(Offset(0, y) & Size(size.width, band), gr1);
      y += band;
      final gr2 = Paint()..color = K.grass2;
      final band2 = math.min(band, size.height - y);
      if (band2 > 0) canvas.drawRect(Offset(0, y) & Size(size.width, band2), gr2);
      y += band;
    }

    final dot = Paint()..color = Colors.white.withValues(alpha: 0.20);
    for (var dy = 0.0; dy < size.height; dy += 8) {
      for (var dx = 0.0; dx < size.width; dx += 8) {
        canvas.drawCircle(Offset(dx, dy), 0.75, dot);
      }
    }

    final s = size.width / 360.0;
    final hTarget = 480.0 * s;
    final scaleY = size.height / hTarget;

    final white = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s;

    Path rectPath(double x, double y, double w, double h, {double rx = 0}) =>
        Path()
          ..addRRect(RRect.fromRectAndRadius(
              Rect.fromLTWH(x * s, y * s * scaleY, w * s, h * s * scaleY),
              Radius.circular(rx * s)));

    canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(8 * s, 8 * s * scaleY, 344 * s, 464 * s * scaleY),
          Radius.circular(4 * s),
        ),
        white);

    canvas.drawLine(Offset(8 * s, 240 * s * scaleY), Offset(352 * s, 240 * s * scaleY), white);
    canvas.drawCircle(Offset(180 * s, 240 * s * scaleY), 44 * s, white);
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawCircle(Offset(180 * s, 240 * s * scaleY), 3 * s, fill);

    canvas.drawPath(rectPath(96, 8, 168, 72), white);
    canvas.drawPath(rectPath(138, 8, 84, 26), white);
    canvas.drawCircle(Offset(180 * s, 50 * s * scaleY), 2.5 * s, fill);
    final topArcPath = Path()
      ..moveTo(144 * s, 80 * s * scaleY)
      ..arcToPoint(Offset(216 * s, 80 * s * scaleY), radius: Radius.circular(38 * s), clockwise: false);
    canvas.drawPath(topArcPath, white);

    canvas.drawPath(rectPath(96, 400, 168, 72), white);
    final bottomArc = Path()
      ..moveTo(144 * s, 400 * s * scaleY)
      ..arcToPoint(Offset(216 * s, 400 * s * scaleY), radius: Radius.circular(38 * s));
    canvas.drawPath(bottomArc, white);

    canvas.drawArc(Rect.fromCircle(center: Offset(8 * s, 8 * s * scaleY), radius: 16 * s), 0, math.pi / 2, false, white);
    canvas.drawArc(Rect.fromCircle(center: Offset(352 * s, 8 * s * scaleY), radius: 16 * s), math.pi / 2, math.pi / 2, false, white);
    canvas.drawArc(Rect.fromCircle(center: Offset(8 * s, 472 * s * scaleY), radius: 16 * s), -math.pi / 2, math.pi / 2, false, white);
    canvas.drawArc(Rect.fromCircle(center: Offset(352 * s, 472 * s * scaleY), radius: 16 * s), math.pi, math.pi / 2, false, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ================= FPL-style player sheet =================

class _PlayerSheet extends ConsumerWidget {
  const _PlayerSheet({
    required this.squadPlayer,
    required this.isBench,
    required this.canRemove,
    required this.isCaptain,
    required this.isVice,
    required this.onCaptain,
    required this.onVice,
    required this.onSwitchRole,
    required this.onSwapPosition,
    required this.onSwitchPlayer,
    required this.onRemove,
  });

  final FSquadPlayer squadPlayer;
  final bool isBench;
  final bool canRemove;
  final bool isCaptain;
  final bool isVice;
  final VoidCallback onCaptain;
  final VoidCallback onVice;
  final VoidCallback onSwitchRole;
  final VoidCallback onSwapPosition;
  final VoidCallback onSwitchPlayer;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = squadPlayer.player;
    final pointsMap = ref.watch(playerSeasonPointsProvider).value;
    final fx = ref.watch(teamNextFixtureProvider).value?[p.teamName];
    final posColor = switch (p.position) {
      'GK' => K.amber,
      'DEF' => K.sky,
      'MID' => K.cyan,
      _ => K.green,
    };

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                // photo (cached) with the batch-kit fallback
                PlayerAvatar(
                  name: p.name,
                  photoUrl: p.photoUrl,
                  batchShort: p.teamShort,
                  size: 72,
                  showJersey: true,
                ),
                const SizedBox(height: 10),
                Text('${p.name} (${p.positionAr})',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 7),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _pill(p.positionAr, posColor),
                    if (p.teamName.isNotEmpty)
                      _pill(
                        p.teamShort.isNotEmpty
                            ? 'دفعة ${p.teamShort.replaceAll('B', '')}'
                            : p.teamName,
                        batchColor(p.teamShort),
                      ),
                    if (!p.isAvailable) _pill('غير متاح', K.red),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _statTile('السعر', '£${p.price.toStringAsFixed(1)}m'),
                if (pointsMap != null)
                  _statTile('نقاط الموسم', '${pointsMap[squadPlayer.playerId] ?? 0}'),
                if (fx != null)
                  _statTile('الجولة القادمة', 'ضد ${fx.opp} ${fx.home ? '(داخل)' : '(خارج)'}'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          if (!isBench) ...[
            ListTile(
              leading: Icon(Icons.workspace_premium, color: isCaptain ? K.gold : K.textDim),
              title: const Text('تعيين كابتن (×٢)'),
              trailing: isCaptain
                  ? Text('كابتن',
                      style: TextStyle(fontSize: 11, color: K.gold, fontWeight: FontWeight.w700))
                  : null,
              onTap: onCaptain,
            ),
            ListTile(
              leading: Icon(Icons.person_add_alt, color: isVice ? K.primary : K.textDim),
              title: const Text('تعيين نائب الكابتن'),
              trailing: isVice
                  ? Text('نائب',
                      style: TextStyle(fontSize: 11, color: K.primary, fontWeight: FontWeight.w700))
                  : null,
              onTap: onVice,
            ),
          ],
          ListTile(
            leading: Icon(isBench ? Icons.arrow_upward : Icons.arrow_downward, color: K.cyan),
            title: Text(isBench ? 'ترقيته إلى الأساسيين' : 'إسناده إلى البدلاء'),
            onTap: onSwitchRole,
          ),
          ListTile(
            leading: Icon(Icons.swap_horiz, color: K.cyan),
            title: const Text('تبديل الموقع'),
            onTap: onSwapPosition,
          ),
          ListTile(
            leading: Icon(Icons.sync_alt, color: K.cyan),
            title: const Text('تبديل اللاعب'),
            subtitle: Text('بيع هذا اللاعب وشراء بديل في نفس المركز',
                style: TextStyle(fontSize: 10.5, color: K.textDim)),
            onTap: onSwitchPlayer,
          ),
          if (canRemove)
            ListTile(
              leading: Icon(Icons.delete_outline, color: K.red),
              title: Text('إزالة من الفريق', style: TextStyle(color: K.red)),
              onTap: onRemove,
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(text,
            style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w700)),
      );

  Widget _statTile(String label, String value) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: K.row,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: K.outline),
          ),
          child: Column(
            children: [
              Text(label, style: TextStyle(fontSize: 9.5, color: K.textDim)),
              const SizedBox(height: 3),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      );
}

// ================= Player chip (jersey + nameplate) =================

class _PlayerChip extends StatelessWidget {
  const _PlayerChip({
    required this.squadPlayer,
    required this.slot,
    required this.isCaptain,
    required this.isVice,
    required this.onTap,
    this.justChanged = false,
    this.order,
  });

  final FSquadPlayer? squadPlayer;
  final int slot;
  final bool isCaptain;
  final bool isVice;
  final VoidCallback onTap;

  /// Draws the 900ms ink mark after an add / swap.
  final bool justChanged;
  final int? order;

  /// Kit colours for the batches, all inside the «ورق كسلا» earthy family.
  static const _kitPalette = [
    Color(0xFF1D4630), // B29 deep grass
    Color(0xFFBF5520), // B30 burnt orange
    Color(0xFFC0973C), // B31 ochre
    Color(0xFF6B4A2E), // B32 cocoa
    Color(0xFF3D5C55), // B33 slate green
    Color(0xFF8E3B2C), // B34 brick
    Color(0xFF77733A), // B35 olive
  ];

  Color _kitColor(String? teamShort) {
    if (teamShort == null || teamShort.isEmpty) return K.cyan;
    final m = RegExp(r'(\d+)').firstMatch(teamShort);
    final n = m == null ? 0 : int.parse(m.group(1)!);
    return _kitPalette[n % _kitPalette.length];
  }

  /// The batch number printed on the chest, e.g. `29` for `B29`.
  static String? kitNumber(String? teamShort) {
    if (teamShort == null || teamShort.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(teamShort)?.group(1);
  }

  @override
  Widget build(BuildContext context) {
    final sp = squadPlayer;
    final gk = sp?.player.isGk ?? false;

    if (sp == null) {
      return GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 42,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: K.text.withValues(alpha: 0.55), width: 1.4),
              ),
              child: Center(child: Icon(Icons.add, color: K.text.withValues(alpha: 0.55), size: 18)),
            ),
            const SizedBox(height: 4),
            Text('اختر لاعباً',
                style: TextStyle(fontSize: 9, color: K.text.withValues(alpha: 0.55), fontWeight: FontWeight.w700)),
          ],
        ),
      );
    }

    final kit = gk ? K.gold : _kitColor(sp.player.teamShort);

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: EdgeInsets.only(top: isCaptain || isVice ? 6 : 0),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      width: 44,
                      height: 38,
                      child: CustomPaint(
                        painter: JerseyPainter(
                          color: kit,
                          number: kitNumber(sp.player.teamShort),
                          numberColor: P.paper,
                        ),
                      ),
                    ),
                    // availability flag — the manager sees the doubt on the pitch
                    if (!sp.player.isAvailable)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 13,
                          height: 13,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: K.red,
                            shape: BoxShape.circle,
                            border: Border.all(color: P.ink, width: 1.2),
                          ),
                          child: Text('!',
                              style: TextStyle(
                                  fontSize: 8, height: 1, fontWeight: FontWeight.w900,
                                  color: P.paper)),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                PlayerAvatar(
                  name: sp.player.name,
                  photoUrl: sp.player.photoUrl,
                  batchShort: sp.player.teamShort,
                  size: 26,
                ),
                const SizedBox(height: 3),
                Container(
                  width: 92,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 4)],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        color: K.text,
                        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                  text: sp.player.name,
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                              TextSpan(
                                  text: ' (${sp.player.positionAr})',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: K.header.withValues(alpha: 0.7))),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            color: K.header,
                            height: 1.1,
                          ),
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        color: K.header,
                        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
                        child: Text(
                          sp.purchasedPrice.toStringAsFixed(1),
                          textAlign: TextAlign.center,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: K.primary,
                            height: 1.1,
                          ),
                        ),
                      ),
                      // "ink just stamped": a rust rule that fades out after a change
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 2.5,
                        color: justChanged ? K.primary : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isCaptain || isVice)
            Positioned(
              top: -4,
              right: 4,
              child: Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: K.canvas,
                  border: Border.all(color: K.text, width: 1),
                  boxShadow: isCaptain
                      ? [BoxShadow(color: K.gold.withValues(alpha: 0.5), blurRadius: 8)]
                      : null,
                ),
                child: Text(
                  isCaptain ? 'C' : 'V',
                  style: GoogleFonts.jetBrainsMono(fontSize: 8.5, fontWeight: FontWeight.w900, color: K.text),
                ),
              ),
            ),
          if (order != null)
            Positioned(
              top: -4,
              left: 2,
              child: Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: P.paper,
                  border: Border.all(color: K.outline, width: 0.8),
                ),
                child: Text('$order',
                    style: GoogleFonts.jetBrainsMono(
                        fontSize: 8.5, fontWeight: FontWeight.w700, color: K.text)),
              ),
            ),
        ],
      ),
    );
  }
}

// ================= Jersey painter =================


import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/kamsa_top_bar.dart' show money;
import '../../core/models.dart';
import '../../core/paper_theme.dart';
import '../../core/selection_rules.dart';
import '../../core/theme.dart';
import 'ffm_player_tile.dart';
import 'pitch_providers.dart';
import 'squad_builder_picker.dart';

/// First-time squad builder — the FFM "My Team" concept:
/// a painted pitch with kit tiles, name + price plates, a substitutes row,
/// a live bank/count strip and one confirm action.
///
/// Unlike the old pick-one-write-one flow, every pick is staged locally.
/// Nothing reaches the server until «تأكيد الفريق», which calls the atomic
/// `create_squad` RPC (squad + XI + captain/vice in one transaction). A mispick
/// is therefore undoable and a failure leaves the team untouched.
///
/// Slot layout is fixed, which also fixes the audit's slot bug: the 11 starter
/// slots are GK, DEF×4, MID×4, FWD×2 and the 4 bench slots are GK/DEF/MID/FWD.
/// Together that is exactly the FPL quota 2/5/5/3, so a player can never land
/// in the wrong row.
class SquadBuilderScreen extends ConsumerStatefulWidget {
  const SquadBuilderScreen({super.key});

  @override
  ConsumerState<SquadBuilderScreen> createState() => _SquadBuilderScreenState();
}

class _SquadBuilderScreenState extends ConsumerState<SquadBuilderScreen> {
  /// GK, DEF×4, MID×4, FWD×2 — index order is the 4-4-2 board.
  final List<FPlayer?> _starters = List<FPlayer?>.filled(11, null);

  /// GK, DEF, MID, FWD.
  final List<FPlayer?> _bench = List<FPlayer?>.filled(4, null);

  String? _captain;
  String? _vice;
  bool _saving = false;
  String? _error;
  String? _justPicked;
  Timer? _justPickedTimer;

  static const _starterPositions = [
    'GK', 'DEF', 'DEF', 'DEF', 'DEF', 'MID', 'MID', 'MID', 'MID', 'FWD', 'FWD',
  ];
  static const _benchPositions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];

  static const _positionAr = {
    'GK': 'حراس',
    'DEF': 'دفاع',
    'MID': 'وسط',
    'FWD': 'هجوم',
  };

  @override
  void dispose() {
    _justPickedTimer?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------------ state

  List<FPlayer> get _picked => [
        ..._starters.whereType<FPlayer>(),
        ..._bench.whereType<FPlayer>(),
      ];

  double get _spent => _picked.fold<double>(0, (sum, p) => sum + p.price);

  double get _bank => kSquadBudget - _spent;

  int _count(String pos) => _picked.where((p) => p.position == pos).length;

  bool get _complete => _starters.every((p) => p != null) && _bench.every((p) => p != null);

  /// The XI is always a legal 4-4-2 once the 11 slots are filled, because the
  /// slots themselves are 1 GK / 4 DEF / 4 MID / 2 FWD.
  bool get _xiLegal {
    if (_starters.any((p) => p == null)) return false;
    final gk = _starters.where((p) => p!.isGk).length;
    final def = _starters.where((p) => p!.isDef).length;
    final mid = _starters.where((p) => p!.isMid).length;
    final fwd = _starters.where((p) => p!.isFwd).length;
    return gk == 1 && def >= 3 && def <= 5 && mid >= 2 && mid <= 5 && fwd >= 1 && fwd <= 3;
  }

  bool get _canConfirm =>
      _complete && _xiLegal && _captain != null && _vice != null && !_saving;

  void _markPicked(String id) {
    _justPickedTimer?.cancel();
    _justPicked = id;
    _justPickedTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _justPicked = null);
    });
  }

  /// Captain = most expensive starter, vice = next one, until the user overrides.
  void _normalizeCaptain() {
    final starters = _starters.whereType<FPlayer>().toList()
      ..sort((a, b) => b.price.compareTo(a.price));
    if (starters.isEmpty) {
      _captain = null;
      _vice = null;
      return;
    }
    if (_captain == null || !starters.any((p) => p.id == _captain)) {
      _captain = starters.first.id;
    }
    if (_vice == null || _vice == _captain || !starters.any((p) => p.id == _vice)) {
      final rest = starters.where((p) => p.id != _captain).toList();
      _vice = rest.isEmpty ? null : rest.first.id;
    }
  }

  void _put(String pos, bool bench, int index, FPlayer p) {
    setState(() {
      if (bench) {
        _bench[index] = p;
      } else {
        _starters[index] = p;
      }
      _normalizeCaptain();
      _markPicked(p.id);
      _error = null;
    });
  }

  void _remove(bool bench, int index) {
    setState(() {
      if (bench) {
        _bench[index] = null;
      } else {
        _starters[index] = null;
      }
      _normalizeCaptain();
      _error = null;
    });
  }

  // ------------------------------------------------------------ interactions

  Future<void> _openPicker(String pos, bool bench, int index) async {
    final players = ref.read(playersProvider).value;
    if (players == null) return;
    final choice = await showModalBottomSheet<FPlayer>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => SquadBuilderPicker(
        players: players,
        position: pos,
        picked: _picked,
        bank: _bank,
      ),
    );
    if (choice == null || !mounted) return;
    _put(pos, bench, index, choice);
  }

  Future<void> _openActions(FPlayer p, bool bench, int index) async {
    final isCaptain = _captain == p.id;
    final isVice = _vice == p.id;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: P.paper,
      useSafeArea: true,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 4,
            margin: const EdgeInsets.only(top: 8, bottom: 6),
            decoration: BoxDecoration(
              color: P.hair,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 30,
                  decoration: BoxDecoration(
                    color: batchColor(p.teamShort),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name,
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w800, color: P.ink)),
                      Text('${p.teamShort} · ${p.positionAr} · ${money(p.price)}',
                          style: TextStyle(fontSize: 11, color: P.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1.4),
          if (!bench)
            ListTile(
              leading: Icon(Icons.star, color: isCaptain ? P.sand : P.muted),
              title: const Text('تعيين كابتن'),
              trailing: isCaptain ? const Icon(Icons.check) : null,
              onTap: isCaptain ? null : () => Navigator.pop(ctx, 'captain'),
            ),
          if (!bench)
            ListTile(
              leading: Icon(Icons.star_half, color: isVice ? P.sand : P.muted),
              title: const Text('تعيين نائب الكابتن'),
              trailing: isVice ? const Icon(Icons.check) : null,
              onTap: isVice ? null : () => Navigator.pop(ctx, 'vice'),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('إزالة من التشكيلة'),
            onTap: () => Navigator.pop(ctx, 'remove'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'captain') {
      setState(() {
        if (_vice == p.id) _vice = _captain;
        _captain = p.id;
      });
    } else if (action == 'vice') {
      setState(() {
        if (_captain == p.id) _captain = _vice;
        _vice = p.id;
      });
    } else if (action == 'remove') {
      _remove(bench, index);
    }
  }

  // -------------------------------------------------------------- auto pick

  /// Fills every empty slot within budget, respecting batch limits.
  ///
  /// For each slot it reserves the cheapest available price for the slots that
  /// are still empty, so the last picks can always be paid for.
  void _autoPick() {
    final all = (ref.read(playersProvider).value ?? const <FPlayer>[])
        .where((p) => p.isAvailable)
        .toList();
    if (all.isEmpty) return;

    final picked = _picked.map((p) => p.id).toSet();
    final slots = <({String pos, bool bench, int index})>[
      for (var i = 0; i < 11; i++)
        if (_starters[i] == null) (pos: _starterPositions[i], bench: false, index: i),
      for (var i = 0; i < 4; i++)
        if (_bench[i] == null) (pos: _benchPositions[i], bench: true, index: i),
    ];
    if (slots.isEmpty) return;

    final chosen = <({String pos, bool bench, int index, FPlayer player})>[];
    var spent = _spent;
    int clubOf(FPlayer p) => chosen.where((c) => c.player.teamName == p.teamName).length;
    bool taken(FPlayer p) =>
        picked.contains(p.id) || chosen.any((c) => c.player.id == p.id);

    /// Cheapest still-available price for [pos], used as the money the later
    /// slots must keep in hand before this slot may spend.
    double cheapest(String pos) {
      final prices = all
          .where((p) => p.position == pos && !taken(p))
          .map((p) => p.price)
          .toList()
        ..sort();
      return prices.isEmpty ? 0 : prices.first;
    }

    for (var i = 0; i < slots.length; i++) {
      final slot = slots[i];
      var reserve = 0.0;
      for (var j = i + 1; j < slots.length; j++) {
        reserve += cheapest(slots[j].pos);
      }
      final ceiling = kSquadBudget - spent - reserve;
      final eligible = all
          .where((p) =>
              p.position == slot.pos &&
              !taken(p) &&
              clubOf(p) < kClubLimit &&
              p.price <= ceiling + 0.001)
          .toList()
        ..sort((a, b) => b.price.compareTo(a.price));
      if (eligible.isEmpty) break;
      final pick = eligible.first;
      chosen.add((pos: slot.pos, bench: slot.bench, index: slot.index, player: pick));
      spent += pick.price;
    }

    if (chosen.isEmpty) {
      _snack('تعذّر الاختيار التلقائي — الميزانية لا تسمح');
      return;
    }

    setState(() {
      for (final c in chosen) {
        if (c.bench) {
          _bench[c.index] = c.player;
        } else {
          _starters[c.index] = c.player;
        }
      }
      _normalizeCaptain();
      _error = null;
    });

    if (!_complete) {
      _snack('أكملنا ${_picked.length}/15 — أكمل الباقي يدويًا');
    }
  }

  // ---------------------------------------------------------------- confirm

  Future<void> _confirm() async {
    if (!_canConfirm) {
      final missing = 15 - _picked.length;
      setState(() => _error = missing > 0
          ? 'باقي $missing لاعباً لإكمال الفريق'
          : 'اختر الكابتن ونائبه من الأساسيين');
      return;
    }
    final entry = ref.read(entryProvider).value;
    if (entry == null) {
      setState(() => _error = 'أنشئ فريقك أولاً');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(dbProvider).rpc('create_squad', params: {
        'p_player_ids': _picked.map((p) => p.id).toList(),
        'p_starters': _starters.map((p) => p!.id).toList(),
        'p_bench': _bench.map((p) => p!.id).toList(),
        'p_captain': _captain,
        'p_vice': _vice,
      });
      ref.invalidate(squadProvider(entry.id));
      ref.invalidate(entryProvider);
      if (!mounted) return;
      _snack('تم تأكيد فريقك ✓');
      context.go('/pitch');
    } catch (e) {
      setState(() => _error = squadErrorAr(_errText(e)));
    } finally {
      if (mounted) setState(() => _saving = false);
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
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final entryAsync = ref.watch(entryProvider);
    final entry = entryAsync.value;
    final gw = ref.watch(openGameweekProvider).value;
    final playersAsync = ref.watch(playersProvider);
    final squadAsync = entry == null ? null : ref.watch(squadProvider(entry.id));
    final existing = squadAsync?.value ?? const <FSquadPlayer>[];

    if (entryAsync.isLoading && !entryAsync.hasValue) {
      return Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(title: const Text('بناء الفريق')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (entry == null) return _guard('أنشئ فريقك أولاً', 'اذهب إلى تشكيلتي');

    final squadPending = squadAsync != null && !squadAsync.hasValue && !squadAsync.hasError;
    if (squadPending || (existing.isEmpty && squadAsync?.isLoading == true)) {
      return Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(title: const Text('بناء الفريق')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (existing.isNotEmpty) {
      return _guard(
        'فريقك فيه ${existing.length} لاعباً بالفعل',
        'إدارة الفريق من شاشة التشكيلة',
        hint: 'شاشة البناء مخصّصة لأول اختيار فقط. أكمل فريقك من الملعب أو الانتقالات.',
      );
    }

    if (playersAsync.isLoading && !playersAsync.hasValue) {
      return Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(title: const Text('بناء الفريق')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (playersAsync.hasError) {
      return _guard('تعذّر تحميل اللاعبين', 'إعادة المحاولة',
          onAction: () => ref.invalidate(playersProvider));
    }

    final body = CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _statusStrip()),
        SliverToBoxAdapter(child: _quotaStrip()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
            child: _pitchBoard(),
          ),
        ),
        SliverToBoxAdapter(child: _benchRow()),
        SliverToBoxAdapter(child: _summary(gw)),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
      ],
    );

    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        title: const Text('بناء الفريق'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'إلغاء',
          onPressed: () => context.go('/pitch'),
        ),
        actions: [
          TextButton.icon(
            onPressed: _saving ? null : _autoPick,
            icon: const Icon(Icons.auto_awesome, size: 17),
            label: const Text('تلقائي'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(bottom: false, child: body),
      bottomNavigationBar: _confirmBar(),
    );
  }

  Widget _guard(String title, String action, {String? hint, VoidCallback? onAction}) {
    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(title: const Text('بناء الفريق')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.groups_2_outlined, size: 52, color: K.textDim),
              const SizedBox(height: 12),
              Text(title,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: K.text)),
              if (hint != null) ...[
                const SizedBox(height: 6),
                Text(hint,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: K.textDim, height: 1.4)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onAction ?? () => context.go('/pitch'),
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------- pieces

  Widget _statusStrip() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      child: Row(
        children: [
          Expanded(
            child: _pill(
              label: 'المتبقي في البنك',
              value: money(_bank < 0 ? 0 : _bank),
              tone: _bank < 0 ? K.red : K.primary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _pill(
              label: 'اللاعبون',
              value: '${_picked.length}/15',
              tone: _complete ? K.cyan : K.amber,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _pill(
              label: 'المنفق',
              value: money(_spent),
              tone: K.textDim,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill({required String label, required String value, required Color tone}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: K.panel,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: K.lineDark, width: 1.2),
      ),
      child: Column(
        children: [
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8.5, color: K.textDim)),
          const SizedBox(height: 2),
          Text(value,
              maxLines: 1,
              style: GoogleFonts.jetBrainsMono(
                  fontSize: 12, fontWeight: FontWeight.w800, color: tone)),
        ],
      ),
    );
  }

  Widget _quotaStrip() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: Row(
        children: [
          for (final pos in _positions) ...[
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                decoration: BoxDecoration(
                  color: _count(pos) >= positionCap(pos)
                      ? K.cyan.withValues(alpha: 0.14)
                      : K.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: K.outline, width: 1),
                ),
                child: Column(
                  children: [
                    Text(_positionAr[pos]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 8.5, color: K.textDim)),
                    Text('${_count(pos)}/${positionCap(pos)}',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: _count(pos) >= positionCap(pos) ? K.cyan : K.text,
                        )),
                  ],
                ),
              ),
            ),
            if (pos != 'FWD') const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _pitchBoard() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.lineDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: const _BuilderPitchPainter(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            children: [
              _slotRow(bench: false, slots: const [0]),
              const SizedBox(height: 6),
              _slotRow(bench: false, slots: const [1, 2, 3, 4]),
              const SizedBox(height: 6),
              _slotRow(bench: false, slots: const [5, 6, 7, 8]),
              const SizedBox(height: 6),
              _slotRow(bench: false, slots: const [9, 10]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _slotRow({required bool bench, required List<int> slots}) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in slots)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: _tileFor(bench, s),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tileFor(bool bench, int index) {
    final p = bench ? _bench[index] : _starters[index];
    final pos = bench ? _benchPositions[index] : _starterPositions[index];
    return FfmPlayerTile(
      player: p,
      position: pos,
      isCaptain: p != null && p.id == _captain,
      isVice: p != null && p.id == _vice,
      justChanged: p != null && p.id == _justPicked,
      onTap: p == null
          ? () => _openPicker(pos, bench, index)
          : () => _openActions(p, bench, index),
    );
  }

  Widget _benchRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_seat, size: 15, color: K.textDim),
              const SizedBox(width: 6),
              Text('البدلاء',
                  style: GoogleFonts.spaceGrotesk(
                      fontSize: 13, fontWeight: FontWeight.w800, color: K.text)),
              const Spacer(),
              Text('حارس · دفاع · وسط · هجوم',
                  style: TextStyle(fontSize: 9.5, color: K.textDim)),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: K.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: K.outline, width: 1.2),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Column(
                          children: [
                            FfmPlayerTile(
                              player: _bench[i],
                              position: _benchPositions[i],
                              justChanged: _bench[i] != null && _bench[i]!.id == _justPicked,
                              onTap: _bench[i] == null
                                  ? () => _openPicker(_benchPositions[i], true, i)
                                  : () => _openActions(_bench[i]!, true, i),
                            ),
                            const SizedBox(height: 3),
                            Text('${i + 1}',
                                style: GoogleFonts.jetBrainsMono(
                                    fontSize: 9, color: K.textDim)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(FGameweek? gw) {
    final deadline = gw == null
        ? '—'
        : '${_two(gw.deadlineAt.toLocal().day)}/${_two(gw.deadlineAt.toLocal().month)} · ${_two(gw.deadlineAt.toLocal().hour)}:${_two(gw.deadlineAt.toLocal().minute)}';
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 0),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: K.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.lineDark, width: 1.2),
      ),
      child: Row(
        children: [
          _cell('الميزانية', '£100.0m'),
          _divider(),
          _cell('المتبقي', money(_bank < 0 ? 0 : _bank)),
          _divider(),
          _cell('لاعبون', '${_picked.length}/15'),
          _divider(),
          _cell('الموعد النهائي', deadline),
        ],
      ),
    );
  }

  Widget _cell(String label, String value) => Expanded(
        child: Column(
          children: [
            Text(label, style: TextStyle(fontSize: 8.5, color: K.textDim)),
            const SizedBox(height: 2),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.jetBrainsMono(
                    fontSize: 10.5, fontWeight: FontWeight.w800, color: K.text)),
          ],
        ),
      );

  Widget _divider() => Container(width: 1, height: 24, color: K.lineDark);

  Widget _confirmBar() {
    return Container(
      decoration: BoxDecoration(
        color: K.header,
        border: Border(top: BorderSide(color: K.lineDark, width: 2)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, size: 16, color: K.red),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(_error!,
                          style: TextStyle(fontSize: 11, color: K.red)),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('المتبقي', style: TextStyle(fontSize: 9.5, color: K.textDim)),
                    Text(money(_bank < 0 ? 0 : _bank),
                        style: GoogleFonts.jetBrainsMono(
                            fontSize: 15, fontWeight: FontWeight.w800, color: K.primary)),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _confirm,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(_complete ? 'تأكيد الفريق' : 'باقي ${15 - _picked.length}'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      backgroundColor: _canConfirm ? K.primary : K.badgeBg,
                      foregroundColor: _canConfirm ? K.header : K.textDim,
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

  static String _two(int v) => v.toString().padLeft(2, '0');
}

// ============================ pitch painter ============================

class _BuilderPitchPainter extends CustomPainter {
  const _BuilderPitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const band = 46.0;
    final g1 = Paint()..color = K.grass1;
    final g2 = Paint()..color = K.grass2;
    var y = 0.0;
    var light = true;
    while (y < size.height) {
      final h = math.min(band, size.height - y);
      canvas.drawRect(Offset(0, y) & Size(size.width, h), light ? g1 : g2);
      y += band;
      light = !light;
    }

    final s = size.width / 360.0;
    final scaleY = size.height / 430.0;
    final white = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * s;

    Rect r(double x, double y, double w, double h) =>
        Rect.fromLTWH(x * s, y * s * scaleY, w * s, h * s * scaleY);

    canvas.drawRRect(
      RRect.fromRectAndRadius(r(8, 8, 344, 414).deflate(0), Radius.circular(4 * s)),
      white,
    );
    canvas.drawLine(
      Offset(8 * s, 215 * s * scaleY),
      Offset(352 * s, 215 * s * scaleY),
      white,
    );
    canvas.drawCircle(Offset(180 * s, 215 * s * scaleY), 40 * s, white);
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.75);
    canvas.drawCircle(Offset(180 * s, 215 * s * scaleY), 2.6 * s, fill);
    canvas.drawRect(r(105, 8, 150, 58), white);
    canvas.drawRect(r(145, 8, 70, 22), white);
    canvas.drawRect(r(105, 364, 150, 58), white);
    canvas.drawRect(r(145, 400, 70, 22), white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
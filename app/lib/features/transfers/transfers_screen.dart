import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/kamsa_top_bar.dart';
import '../../core/models.dart';
import '../../core/notifications.dart';
import '../../core/selection_rules.dart';
import '../../core/skeleton_pages.dart';
import '../../core/theme.dart';
import '../home/home_providers.dart';
import '../pitch/pitch_providers.dart';

// ---------- design tokens (10-transfers / 09-transfer-confirm) ----------
const _muted = Color(0xFF8DA2C0);
const _panel = Color(0xFF0D1F3D);
const _panel2 = Color(0xFF0B1A33);
const _surface2 = Color(0xFF112649);
const _border = Color(0xFF1A355F);
const _emerald = Color(0xFF10B981);
const _danger = Color(0xFFEF4444);

class _Pending {
  final FSquadPlayer out;
  final FPlayer inP;
  _Pending(this.out, this.inP);
}

/// سوق الانتقالات — design/10-transfers (+ 09-transfer-confirm sheet).
class TransfersScreen extends ConsumerStatefulWidget {
  const TransfersScreen({super.key, this.embedded = false});

  /// When true only the body is rendered — no [Scaffold], no `SafeArea` and no
  /// top bar — so the screen can live inside the pitch screen's tabs.
  final bool embedded;

  @override
  ConsumerState<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends ConsumerState<TransfersScreen> {
  final List<_Pending> _pending = [];
  bool _draftRestored = false;
  String? _chip; // wildcard | free_hit, chosen for this batch
  final TextEditingController _search = TextEditingController();

  String _query = '';
  String _pos = 'ALL'; // ALL | GK | DEF | MID | FWD
  String? _team;
  String _sort = 'points'; // points | price_desc | price_asc
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _money(double v) {
    final sign = v < 0 ? '-' : '';
    return '$sign£${v.abs().toStringAsFixed(1)}m';
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 12.5, color: Colors.white)),
        backgroundColor: K.surface,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Widget _loadingSkeleton() => widget.embedded
        ? const ColoredBox(color: K.canvas, child: TransfersSkeleton())
        : const Scaffold(
            backgroundColor: K.canvas,
            body: SafeArea(bottom: false, child: TransfersSkeleton()),
          );

  @override
  Widget build(BuildContext context) {
    final entryAsync = ref.watch(entryProvider);
    if (entryAsync.isLoading && !entryAsync.hasValue) return _loadingSkeleton();

    final entry = entryAsync.value;
    if (entry == null) {
      return Scaffold(
        backgroundColor: K.canvas,
        body: const Center(
          child: Text('سجّل دخولك وأنشئ فريقك أولاً',
              style: TextStyle(color: _muted, fontSize: 13)),
        ),
      );
    }

    final squadAsync = ref.watch(squadProvider(entry.id));
    final playersAsync = ref.watch(playersProvider);
    // First load only: keep the current squad/market visible on refresh.
    if ((squadAsync.isLoading && !squadAsync.hasValue) ||
        (playersAsync.isLoading && !playersAsync.hasValue)) {
      return _loadingSkeleton();
    }

    final squad = squadAsync.value ?? const <FSquadPlayer>[];
    final players = playersAsync.value ?? const <FPlayer>[];
    final points = ref.watch(playerSeasonPointsProvider).value ?? const <String, int>{};
    final fixtures = ref.watch(teamNextFixtureProvider).value ?? const <String, ({String opp, bool home})>{};
    final openGw = ref.watch(openGameweekProvider).value;
    final latestGw = ref.watch(currentGameweekProvider).value;
    final chips = ref.watch(chipUsageProvider).value;
    final log = ref.watch(gwTransferLogProvider).value;

    // Restore the local draft once data is available (offline-safe).
    if (!_draftRestored &&
        squad.length == 15 &&
        players.isNotEmpty &&
        openGw != null) {
      _draftRestored = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _restoreDraft(squad, players));
    }

    // keep only pending pairs whose OUT is still in the squad
    final squadIds = squad.map((s) => s.playerId).toSet();
    final activePending = _pending.where((p) => squadIds.contains(p.out.playerId)).toList();

    final spent = squad.fold<double>(0, (s, e) => s + e.purchasedPrice);
    final bank = 100.0 - spent;
    final delta = activePending.fold<double>(0, (s, p) =>
        s + p.inP.price - sellPriceFor(p.out.purchasedPrice, p.out.player.price));
    final remaining = bank - delta;

    final used = log?.count ?? 0;
    final ftBank = entry.bank;
    final freeLeft = math.max(0, ftBank - used);
    var pendingHits = 0;
    for (var i = 0; i < activePending.length; i++) {
      if (used + i + 1 > ftBank) pendingHits += kTransferHit;
    }
    final chipFree = _chip != null || log?.chip == 'wildcard' || log?.chip == 'free_hit';
    final totalHits = chipFree ? 0 : (log?.hits ?? 0) + pendingHits;

    final gwNumber = openGw?.number ?? latestGw?.number;

    // market filters
    final pendingInIds = activePending.map((p) => p.inP.id).toSet();
    final teamNames = players.map((p) => p.teamName).where((n) => n.isNotEmpty).toSet().toList()..sort();
    final q = _query.trim();
    final market = players.where((p) {
      if (!p.isAvailable) return false;
      if (squadIds.contains(p.id) || pendingInIds.contains(p.id)) return false;
      if (_pos != 'ALL' && p.position != _pos) return false;
      if (_team != null && p.teamName != _team) return false;
      if (q.isNotEmpty && !p.name.contains(q) && !p.teamName.contains(q)) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        switch (_sort) {
          case 'price_desc':
            return b.price.compareTo(a.price);
          case 'price_asc':
            return a.price.compareTo(b.price);
          default:
            return (points[b.id] ?? 0).compareTo(points[a.id] ?? 0);
        }
      });

    final canTrade = openGw != null && squad.length == 15;

    final list = ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        _statsRibbon(freeLeft, remaining, totalHits),
        if (openGw != null) _chipBar(chips),
        if (openGw == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: _notice(
              latestGw == null
                  ? 'لم يُعلن أي جولة بعد — سيُفتح سوق الانتقالات مع إعلان الجولة الأولى.'
                  : 'انتهت مهلة الجولة $latestGw — سوق الانتقالات مغلق حتى إعلان الجولة القادمة.',
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: _pendingCard(activePending, delta, remaining),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: _filters(teamNames),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: _marketTable(market, points, fixtures, squad, activePending, canTrade),
        ),
      ],
    );

    // Embedded inside the pitch screen's tabs: the shell already provides the
    // Scaffold, the SafeArea and the top bar.
    if (widget.embedded) {
      return Container(
        color: K.canvas,
        child: Column(
          children: [
            Expanded(child: list),
            _cta(activePending, totalHits, canTrade),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: K.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(gwNumber),
            Expanded(child: list),
            _cta(activePending, totalHits, canTrade),
          ],
        ),
      ),
    );
  }

  // ---------- header ----------

  Widget _header(int? gwNumber) {
    final profile = ref.watch(myProfileProvider).value;
    return KamsaTopBar(
      gwNumber: gwNumber,
      subtitle: 'سوق الانتقالات الرسمي • Transfers',
      displayName: (profile?['display_name'] ?? '') as String,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: K.canvas,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: K.cyan.withValues(alpha: 0.3)),
        ),
        child: Text(
          gwNumber == null ? 'قبل الانطلاق' : 'الجولة $gwNumber (GW$gwNumber)',
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: K.cyan),
        ),
      ),
    );
  }

  // ---------- stats ribbon ----------

  Widget _chipBar(ChipUsage? chips) {
    Widget item(String id, String label, int? usedGw) {
      final used = usedGw != null;
      final active = _chip == id;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: FilterChip(
          label: Text(used ? '$label • GW$usedGw' : label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: used
                      ? _muted.withValues(alpha: 0.6)
                      : (active ? K.canvas : Colors.white))),
          selected: active,
          selectedColor: K.cyan,
          backgroundColor: _panel,
          side: BorderSide(color: used ? _border : K.cyan.withValues(alpha: 0.4)),
          onSelected:
              used ? null : (_) => setState(() => _chip = active ? null : id),
          visualDensity: VisualDensity.compact,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
      child: Row(
        children: [
          const Icon(Icons.bolt, size: 16, color: K.cyan),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  item('wildcard', 'Wildcard', chips?.wildcardGw),
                  item('free_hit', 'Free Hit', chips?.freeHitGw),
                  if (_chip != null)
                    const Padding(
                      padding: EdgeInsetsDirectional.only(start: 4),
                      child: Text('الخصم ملغى',
                          style: TextStyle(fontSize: 10.5, color: _emerald)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statsRibbon(int freeLeft, double remaining, int hits) {
    Widget cell(String label, Widget value, String caption) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: _border), right: BorderSide(color: _border)),
          ),
          child: Column(
            children: [
              Text(label, style: const TextStyle(fontSize: 10.5, color: _muted, height: 1)),
              const SizedBox(height: 4),
              value,
              const SizedBox(height: 3),
              Text(caption,
                  style: GoogleFonts.jetBrainsMono(
                      fontSize: 8.5, color: _muted.withValues(alpha: 0.8), letterSpacing: 0.3)),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: _panel2,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
        children: [
          cell(
            'تبديلات مجانية',
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.autorenew, size: 15, color: K.cyan),
                const SizedBox(width: 2),
                Text('$freeLeft',
                    style: GoogleFonts.jetBrainsMono(
                        fontSize: 15, fontWeight: FontWeight.w800, color: K.cyan, height: 1)),
              ],
            ),
            'FREE TRANSFER',
          ),
          cell(
            'الميزانية في البنك',
            Text(_money(remaining),
                style: GoogleFonts.jetBrainsMono(
                    fontSize: 14, fontWeight: FontWeight.w800, color: K.amber, height: 1)),
            'IN BANK',
          ),
          cell(
            'النقاط المخصومة',
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('-$hits',
                    style: GoogleFonts.jetBrainsMono(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: hits > 0 ? _danger : _muted,
                        height: 1)),
                const SizedBox(width: 2),
                Text('pts',
                    style: TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w700, color: hits > 0 ? _danger : _muted)),
              ],
            ),
            'COST',
          ),
        ],
      ),
    );
  }

  Widget _notice(String text) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock, size: 16, color: K.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 11.5, color: _muted, height: 1.45)),
          ),
        ],
      ),
    );
  }

  // ---------- pending transfers ----------

  Widget _pendingCard(List<_Pending> pending, double delta, double remaining) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: _panel2,
              border: Border(bottom: BorderSide(color: _border)),
            ),
            child: Row(
              children: [
                const Icon(Icons.swap_horiz, size: 18, color: K.cyan),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('التبديلات المجهزة للجولة',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: K.canvas,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: K.cyan.withValues(alpha: 0.3)),
                  ),
                  child: Text('${pending.length} مجهزة (Pending)',
                      style: GoogleFonts.jetBrainsMono(
                          fontSize: 9.5, fontWeight: FontWeight.w700, color: K.cyan)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: pending.isEmpty
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
                    decoration: BoxDecoration(
                      color: K.canvas,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _border),
                    ),
                    child: Text(
                      'لا توجد انتقالات مجهزة — اضغط + بجانب لاعب في السوق لبدء انتقال.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: _muted.withValues(alpha: 0.85)),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < pending.length; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        _pendingPair(pending[i], i),
                      ],
                    ],
                  ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: const BoxDecoration(
              color: _panel2,
              border: Border(top: BorderSide(color: _border)),
            ),
            child: Row(
              children: [
                const Text('فارق الرصيد المحسوب:',
                    style: TextStyle(fontSize: 10.5, color: _muted)),
                const Spacer(),
                Text(_money(-delta),
                    style: GoogleFonts.jetBrainsMono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: delta > 0 ? _danger : _emerald)),
                const SizedBox(width: 4),
                Text('(الميزانية المتبقية ${_money(remaining)})',
                    style: const TextStyle(fontSize: 9.5, color: K.cyan, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pendingPair(_Pending p, int index) {
    return Column(
      children: [
        _pendingPlayerRow(
          player: p.out.player,
          price: p.out.purchasedPrice,
          incoming: false,
          onRemove: () {
            setState(() => _pending.removeAt(index));
            _saveDraft();
          },
        ),
        Transform.translate(
          offset: const Offset(0, -3),
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: _panel2,
              shape: BoxShape.circle,
              border: Border.all(color: _border),
            ),
            child: const Icon(Icons.swap_vert, size: 13, color: K.cyan),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -6),
          child: _pendingPlayerRow(
            player: p.inP,
            price: p.inP.price,
            incoming: true,
            onRemove: () {
            setState(() => _pending.removeAt(index));
            _saveDraft();
          },
          ),
        ),
      ],
    );
  }

  Widget _pendingPlayerRow({
    required FPlayer player,
    required double price,
    required bool incoming,
    required VoidCallback onRemove,
  }) {
    final accent = incoming ? _emerald : _danger;
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: K.canvas,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: incoming ? 0.5 : 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            child: Icon(incoming ? Icons.arrow_upward : Icons.arrow_downward,
                size: 14, color: incoming ? K.canvas : Colors.white),
          ),
          const SizedBox(width: 8),
          _kit(accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(player.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: incoming ? _emerald : Colors.white)),
                    ),
                    const SizedBox(width: 4),
                    _posChip(player),
                  ],
                ),
                Text(player.teamName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: _muted)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_money(price),
                  style: GoogleFonts.jetBrainsMono(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: accent)),
              Text(incoming ? 'سعر الشراء' : 'سعر البيع',
                  style: const TextStyle(fontSize: 8.5, color: _muted)),
            ],
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.close, size: 15, color: _muted.withValues(alpha: 0.7)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- filters ----------

  Widget _filters(List<String> teamNames) {
    Widget posTab(String key, String label) {
      final active = _pos == key;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _pos = key),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: active ? K.cyan : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? K.canvas : _muted)),
          ),
        ),
      );
    }

    Widget select({
      required String label,
      required List<PopupMenuEntry<String>> items,
      required ValueChanged<String> onSelected,
    }) {
      return Expanded(
        child: PopupMenuButton<String>(
          onSelected: onSelected,
          color: K.surface,
          itemBuilder: (_) => items,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w600, color: Colors.white)),
                ),
                const Icon(Icons.expand_more, size: 16, color: _muted),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, size: 18, color: _muted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(fontSize: 12.5, color: Colors.white),
                  cursorColor: K.cyan,
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'بحث بالاسم أو الدفعة...',
                    hintStyle: TextStyle(fontSize: 12.5, color: _muted.withValues(alpha: 0.9)),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  _search.clear();
                  setState(() {
                    _query = '';
                    _pos = 'ALL';
                    _team = null;
                    _sort = 'points';
                  });
                },
                child: const Icon(Icons.tune, size: 18, color: _muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _border),
          ),
          child: Row(
            children: [
              posTab('ALL', 'الكل'),
              posTab('GK', 'حارس'),
              posTab('DEF', 'دفاع'),
              posTab('MID', 'وسط'),
              posTab('FWD', 'هجوم'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            select(
              label: _team ?? 'جميع الدفعات (All Batches)',
              items: [
                const PopupMenuItem(value: '__all__', child: Text('جميع الدفعات (All Batches)')),
                for (final t in teamNames) PopupMenuItem(value: t, child: Text(t)),
              ],
              onSelected: (v) => setState(() => _team = v == '__all__' ? null : v),
            ),
            const SizedBox(width: 8),
            select(
              label: switch (_sort) {
                'price_desc' => 'السعر: من الأعلى',
                'price_asc' => 'السعر: من الأقل',
                _ => 'إجمالي النقاط (Total Pts)',
              },
              items: const [
                PopupMenuItem(value: 'points', child: Text('إجمالي النقاط (Total Pts)')),
                PopupMenuItem(value: 'price_desc', child: Text('السعر: من الأعلى')),
                PopupMenuItem(value: 'price_asc', child: Text('السعر: من الأقل')),
              ],
              onSelected: (v) => setState(() => _sort = v),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- market table ----------

  Widget _marketTable(
    List<FPlayer> market,
    Map<String, int> points,
    Map<String, ({String opp, bool home})> fixtures,
    List<FSquadPlayer> squad,
    List<_Pending> pending,
    bool canTrade,
  ) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: const BoxDecoration(
            color: _panel2,
            borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
            border: Border(
              top: BorderSide(color: _border),
              left: BorderSide(color: _border),
              right: BorderSide(color: _border),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text('قائمة سوق اللاعبين (${market.length} لاعب)',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
              const SizedBox(width: 46, child: Text('السعر', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: _muted, fontWeight: FontWeight.w700))),
              const SizedBox(width: 34, child: Text('النقاط', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: _muted, fontWeight: FontWeight.w700))),
              const SizedBox(width: 56, child: Text('القادمة', textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10, color: _muted, fontWeight: FontWeight.w700))),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
            border: Border.all(color: _border),
          ),
          child: market.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text('لا يوجد لاعبون مطابقون لهذا البحث.',
                      style: TextStyle(fontSize: 11.5, color: _muted.withValues(alpha: 0.8))),
                )
              : Column(
                  children: [
                    for (var i = 0; i < market.length; i++) ...[
                      if (i > 0) const Divider(height: 1, thickness: 1, color: _border),
                      _marketRow(market[i], points[market[i].id], fixtures[market[i].teamName],
                          squad, pending, canTrade),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _marketRow(
    FPlayer p,
    int? pts,
    ({String opp, bool home})? fixture,
    List<FSquadPlayer> squad,
    List<_Pending> pending,
    bool canTrade,
  ) {
    return InkWell(
      onTap: canTrade ? () => _pickOut(p, squad, pending) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: canTrade ? K.cyan : _surface2,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.add,
                  size: 16, color: canTrade ? K.canvas : _muted, weight: 700),
            ),
            const SizedBox(width: 7),
            _kit(K.cyan),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12.3, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                      const SizedBox(width: 4),
                      _posChip(p),
                    ],
                  ),
                  Text(p.teamName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9.8, color: _muted)),
                ],
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 46,
              child: Text(_money(p.price),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.jetBrainsMono(
                      fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
            SizedBox(
              width: 34,
              child: Text('${pts ?? 0}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.jetBrainsMono(
                      fontSize: 11.5, fontWeight: FontWeight.w800, color: K.cyan)),
            ),
            SizedBox(
              width: 56,
              child: fixture == null
                  ? const Center(
                      child: Text('—', style: TextStyle(fontSize: 11, color: _muted)))
                  : Container(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: fixture.home ? _emerald : _muted,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${fixture.opp} (${fixture.home ? 'H' : 'A'})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 8.8, fontWeight: FontWeight.w800, color: K.canvas),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _posChip(FPlayer p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: K.canvas,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(p.positionAr,
          style: GoogleFonts.jetBrainsMono(fontSize: 8.5, color: _muted, fontWeight: FontWeight.w700)),
    );
  }

  Widget _kit(Color accent) {
    return SizedBox(
      width: 24,
      height: 26,
      child: Icon(Icons.shield, size: 22, color: accent),
    );
  }

  // ---------- pick OUT ----------

  Future<void> _pickOut(FPlayer inP, List<FSquadPlayer> squad, List<_Pending> pending) async {
    final pendingOut = pending.map((p) => p.out.playerId).toSet();
    final pendingNet = pendingNetSpend(
      pending.map((p) => (
            price: p.inP.price,
            soldPrice: sellPriceFor(p.out.purchasedPrice, p.out.player.price),
          )),
    );

    final eligible = squad.where((sp) {
      if (sp.player.position != inP.position) return false;
      if (pendingOut.contains(sp.playerId)) return false;
      return canBuyPlayer(
        player: inP,
        squad: squad,
        replacingPlayerId: sp.playerId,
        pendingNetSpend: pendingNet,
      );
    }).toList();

    if (!mounted) return;
    if (eligible.isEmpty) {
      _snack('لا يوجد لاعب مؤهل للاستبدال (نفس المركز، حد الفريق، أو الميزانية).');
      return;
    }

    final picked = await showModalBottomSheet<FSquadPlayer>(
      context: context,
      backgroundColor: K.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('اختر لاعباً للبيع',
                            style: TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                        const SizedBox(height: 2),
                        Text('الانتقال إلى ${inP.name} • ${_money(inP.price)}',
                            style: const TextStyle(fontSize: 11, color: _muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final sp in eligible)
                    ListTile(
                      dense: true,
                      leading: Icon(sp.player.isGk ? Icons.sports_handball : Icons.shield,
                          size: 20, color: K.cyan),
                      title: Text(sp.player.name,
                          style: const TextStyle(fontSize: 13, color: Colors.white)),
                      subtitle: Text('${sp.player.teamName} • ${_money(sp.purchasedPrice)}',
                          style: const TextStyle(fontSize: 10.5, color: _muted)),
                      trailing: Text(_money(sp.purchasedPrice),
                          style: GoogleFonts.jetBrainsMono(fontSize: 12, color: _danger)),
                      onTap: () => Navigator.of(ctx).pop(sp),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;
    setState(() => _pending.add(_Pending(picked, inP)));
    await _saveDraft();
  }

  // ---------- CTA ----------

  Widget _cta(List<_Pending> pending, int hits, bool canTrade) {
    final enabled = canTrade && pending.isNotEmpty && !_busy;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [K.canvas, Colors.transparent],
        ),
      ),
      child: GestureDetector(
        onTap: enabled
            ? () => _openConfirm(pending, hits, canTrade)
            : () {
                if (!canTrade) {
                  _snack('سوق الانتقالات مغلق حالياً.');
                } else if (pending.isEmpty) {
                  _snack('أضف انتقالاً واحداً على الأقل.');
                }
              },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: enabled ? K.cyan : K.cyan.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            boxShadow: enabled
                ? [BoxShadow(color: K.cyan.withValues(alpha: 0.2), blurRadius: 18)]
                : null,
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle,
                  size: 23, color: enabled ? K.canvas : K.canvas.withValues(alpha: 0.5)),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('تأكيد التبديلات (Transfers Confirm)',
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w900,
                            color: K.canvas.withValues(alpha: enabled ? 1 : 0.55))),
                    Text(
                      '${pending.length} انتقال • ${hits > 0 ? 'خصم $hits نقاط' : 'بدون خصم نقاط'}',
                      style: GoogleFonts.jetBrainsMono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: K.canvas.withValues(alpha: enabled ? 0.85 : 0.45)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: K.canvas,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('تأكيد',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: enabled ? K.cyan : K.cyan.withValues(alpha: 0.4))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- confirmation sheet (design 09) ----------

  Future<void> _openConfirm(List<_Pending> pending, int hits, bool canTrade) async {
    if (pending.isEmpty) return;
    final entry = ref.read(entryProvider).value;
    if (entry == null) return;
    final squad = ref.read(squadProvider(entry.id)).value ?? const <FSquadPlayer>[];
    final spent = squad.fold<double>(0, (s, e) => s + e.purchasedPrice);
    final delta = pending.fold<double>(0, (s, p) => s + p.inP.price - p.out.purchasedPrice);
    final remaining = 100.0 - spent - delta;
    final gw = ref.read(openGameweekProvider).value;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: K.canvas,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.92,
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: _border, borderRadius: BorderRadius.circular(999)),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: K.cyan.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: K.cyan.withValues(alpha: 0.35)),
                        ),
                        child: const Icon(Icons.swap_horiz, size: 21, color: K.cyan),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('تأكيد الانتقالات',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                            Text(
                              '${pending.length} انتقال${gw == null ? '' : ' • الجولة ${gw.number}'}',
                              style: const TextStyle(fontSize: 11, color: _muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _summaryCell('الانتقالات', '${pending.length}', K.cyan),
                      const SizedBox(width: 8),
                      _summaryCell('تكلفة النقاط', '-$hits', hits > 0 ? _danger : _muted),
                      const SizedBox(width: 8),
                      _summaryCell('الرصيد بعدها', _money(remaining), K.amber),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text('سجل الانتقال التكتيكي',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 8),
                  for (final p in pending) ...[
                    _confirmPair(p),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 6),
                  const Text('تشكيلتك بعد الانتقالات',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 8),
                  _pitchPreview(squad, pending),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline, size: 15, color: K.cyan),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            hits > 0
                                ? 'سيتم خصم $hits نقاط من نتيجة الجولة. استخدم الوايلد كارد قبل الموعد لإلغاء الخصم.'
                                : 'انتقالاتك ضمن الحد المجاني لهذه الجولة — لن تُخصم نقاط.',
                            style: TextStyle(fontSize: 10.8, color: _muted, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: GestureDetector(
                onTap: () {
                  Navigator.of(ctx).pop();
                  _apply(pending);
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(
                    color: K.cyan,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text('تأكيد الانتقالات وخصم النقاط',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w900, color: K.canvas)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCell(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _border),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 9.5, color: _muted)),
            const SizedBox(height: 3),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.jetBrainsMono(
                    fontSize: 13, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _confirmPair(_Pending p) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          _confirmPlayer(p.out.player, p.out.purchasedPrice, false),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Icon(Icons.south, size: 18, color: K.cyan),
          ),
          _confirmPlayer(p.inP, p.inP.price, true),
        ],
      ),
    );
  }

  Widget _confirmPlayer(FPlayer player, double price, bool incoming) {
    final accent = incoming ? K.cyan : _danger;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(incoming ? Icons.person_add : Icons.person_remove, size: 19, color: accent),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
              Text('${player.teamName} • ${incoming ? 'شراء' : 'بيع'}',
                  style: TextStyle(fontSize: 10, color: incoming ? K.cyan : _danger)),
            ],
          ),
        ),
        Text(_money(price),
            style: GoogleFonts.jetBrainsMono(
                fontSize: 12, fontWeight: FontWeight.w700, color: accent)),
      ],
    );
  }

  Widget _pitchPreview(List<FSquadPlayer> squad, List<_Pending> pending) {
    final outs = pending.map((p) => p.out.playerId).toSet();
    final newIds = pending.map((p) => p.inP.id).toSet();
    final players = [
      ...squad.where((s) => !outs.contains(s.playerId)).map((s) => s.player),
      ...pending.map((p) => p.inP),
    ];
    final gk = players.where((p) => p.isGk).toList();
    final def = players.where((p) => p.isDef).toList();
    final mid = players.where((p) => p.isMid).toList();
    final fwd = players.where((p) => p.isFwd).toList();

    Widget chip(FPlayer p) {
      final isNew = newIds.contains(p.id);
      return Expanded(
        child: Column(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isNew ? K.cyan : _surface2,
                border: Border.all(
                    color: isNew ? K.cyan : _border, width: isNew ? 2 : 1),
                boxShadow: isNew
                    ? [BoxShadow(color: K.cyan.withValues(alpha: 0.5), blurRadius: 10)]
                    : null,
              ),
              child: Icon(p.isGk ? Icons.sports_handball : Icons.shield,
                  size: 15, color: isNew ? K.canvas : _muted),
            ),
            const SizedBox(height: 2),
            Text(p.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 8.2,
                    fontWeight: isNew ? FontWeight.w800 : FontWeight.w600,
                    color: isNew ? K.cyan : _muted)),
          ],
        ),
      );
    }

    List<Widget> rows(List<FPlayer> list) {
      final result = <Widget>[];
      for (var i = 0; i < list.length; i += 2) {
        result.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              chip(list[i]),
              if (i + 1 < list.length) chip(list[i + 1]) else const Spacer(),
            ],
          ),
        ));
      }
      return result;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.grass1.withValues(alpha: 0.5)),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF10321B), Color(0xFF0A2413)],
        ),
      ),
      child: Column(
        children: [
          if (def.isNotEmpty) ...[
            ...rows(def),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
            const SizedBox(height: 6),
          ],
          if (mid.isNotEmpty) ...[
            ...rows(mid),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
            const SizedBox(height: 6),
          ],
          if (fwd.isNotEmpty) ...[
            ...rows(fwd),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.12)),
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              const Spacer(),
              if (gk.isNotEmpty) chip(gk.first) else const Spacer(),
              const Spacer(),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- apply ----------

  String _newBatchId() {
    final r = math.Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hex(int x) => x.toRadixString(16).padLeft(2, '0');
    final s = b.map(hex).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-'
        '${s.substring(16, 20)}-${s.substring(20)}';
  }

  Future<void> _apply(List<_Pending> pending) async {
    if (_busy || pending.isEmpty) return;
    setState(() => _busy = true);
    final entry = ref.read(entryProvider).value;
    try {
      final db = ref.read(dbProvider);
      final params = <String, dynamic>{
        'p_transfers': [
          for (final p in pending)
            {
              'out': p.out.playerId,
              'in': p.inP.id,
              'expected_buy_price': p.inP.price,
              'expected_sell_price':
                  sellPriceFor(p.out.purchasedPrice, p.out.player.price),
            },
        ],
        'p_batch_id': _newBatchId(),
      };
      if (_chip != null) params['p_chip'] = _chip;
      final res = await db.rpc('apply_transfers', params: params);
      if (!mounted) return;
      await _clearDraft();
      setState(() {
        _pending.clear();
        _chip = null;
        _busy = false;
      });
      if (entry != null) {
        ref.invalidate(entryProvider);
        ref.invalidate(squadProvider(entry.id));
        final gw = ref.read(openGameweekProvider).value;
        if (gw != null) {
          ref.invalidate(lineupDraftProvider((entryId: entry.id, gwId: gw.id)));
        }
      }
      ref.invalidate(gwTransferLogProvider);
      ref.invalidate(chipUsageProvider);
      ref.invalidate(playerSeasonPointsProvider);
      final hits = res is Map ? ((res['hits'] as num?)?.toInt() ?? 0) : 0;
      NotificationService.instance.notifyTransfer(pending.length, hits);
      _snack(hits > 0
          ? 'تم تأكيد ${pending.length} انتقال — خصم $hits نقاط.'
          : 'تم تأكيد ${pending.length} انتقال بنجاح.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final msg = squadErrorAr(_errText(e));
      _snack(msg);
      // prices moved under us: refresh the market and keep the draft
      if (msg.contains('تغيّر سعر')) {
        ref.invalidate(playersProvider);
        ref.invalidate(squadProvider(entry?.id ?? ''));
      }
    }
  }

  // ---------- offline draft ----------

  String _errText(Object e) {
    final s = e.toString();
    final i = s.indexOf('message:');
    return i >= 0 ? s.substring(i + 8).trim() : s;
  }

  String? _draftKey() {
    final entry = ref.read(entryProvider).value;
    final gw = ref.read(openGameweekProvider).value;
    if (entry == null || gw == null) return null;
    return 'transfer_draft_${entry.id}_${gw.id}';
  }

  Future<void> _saveDraft() async {
    final key = _draftKey();
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    final data = [
      for (final p in _pending)
        {
          'out': p.out.playerId,
          'in': p.inP.id,
          'out_price': p.out.purchasedPrice,
          'in_price': p.inP.price,
        },
    ];
    if (data.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(data));
    }
  }

  Future<void> _clearDraft() async {
    final key = _draftKey();
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  Future<void> _restoreDraft(
      List<FSquadPlayer> squad, List<FPlayer> players) async {
    final key = _draftKey();
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return;

    List<dynamic> rows;
    try {
      rows = jsonDecode(raw) as List<dynamic>;
    } catch (_) {
      await prefs.remove(key);
      return;
    }

    final bySquad = {for (final s in squad) s.playerId: s};
    final byPlayer = {for (final p in players) p.id: p};
    final restored = <_Pending>[];
    final usedOut = <String>{};
    final usedIn = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final out = bySquad[row['out']];
      final inP = byPlayer[row['in']];
      if (out == null || inP == null) continue;
      if (usedOut.contains(out.playerId) || usedIn.contains(inP.id)) continue;
      if (out.player.position != inP.position) continue;
      usedOut.add(out.playerId);
      usedIn.add(inP.id);
      restored.add(_Pending(out, inP));
    }
    if (!mounted) return;
    setState(() {
      _pending
        ..clear()
        ..addAll(restored);
    });
    if (restored.isEmpty) await prefs.remove(key);
  }
}

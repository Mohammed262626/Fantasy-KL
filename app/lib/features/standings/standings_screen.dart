import 'package:flutter/material.dart';
import '../../core/paper_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/kamsa_segments.dart';
import '../../core/kamsa_top_bar.dart';
import '../../core/models.dart';
import '../../core/skeleton_pages.dart';
import '../../core/theme.dart';
import '../../design/ffm_theme.dart';
import '../home/home_providers.dart';
import '../pitch/pitch_providers.dart';

// ---------- design tokens (18-standings) ----------
Color get _muted => K.textDim; // text-secondary
Color get _sky => K.primary;
Color get _amberBadge => K.gold;

/// GW points per entry for the latest published gameweek.
final _gwPointsProvider = FutureProvider<Map<String, int>>((ref) async {
  final gws = await ref.watch(gameweeksProvider.future);
  FGameweek? latest;
  for (final g in gws) {
    if (g.isPublished) latest = g;
  }
  if (latest == null) return const {};
  final db = ref.read(dbProvider);
  final rows = await db
      .from('entry_gameweek_results')
      .select('entry_id, total_points')
      .eq('gameweek_id', latest.id);
  return {
    for (final r in rows) (r['entry_id'] as String): ((r['total_points'] ?? 0) as num).toInt(),
  };
});

/// الترتيب — design/18-standings — live leaderboard.
class StandingsScreen extends ConsumerStatefulWidget {
  const StandingsScreen({super.key});

  @override
  ConsumerState<StandingsScreen> createState() => _StandingsScreenState();
}

class _StandingsScreenState extends ConsumerState<StandingsScreen> {
  String? _batchFilter; // null = الدوري العام
  bool _expanded = false;

  static String _n(int v) {
    final s = v.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  static String _initials(String? name) {
    final raw = (name ?? '').trim();
    if (raw.isEmpty) return '—';
    final words = raw
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && w != 'د.' && w != 'د')
        .toList();
    if (words.isEmpty) return '—';
    if (words.length == 1) {
      return String.fromCharCodes(words.first.runes.take(2));
    }
    return '${String.fromCharCodes(words[0].runes.take(1))}.'
        '${String.fromCharCodes(words[1].runes.take(1))}';
  }

  @override
  Widget build(BuildContext context) {
    final lbAsync = ref.watch(leaderboardProvider);
    final gwsAsync = ref.watch(gameweeksProvider);

    if ((lbAsync.isLoading && !lbAsync.hasValue) ||
        (gwsAsync.isLoading && !gwsAsync.hasValue)) {
      return Scaffold(
        backgroundColor: K.canvas,
        body: SafeArea(bottom: false, child: StandingsSkeleton()),
      );
    }

    final lb = lbAsync.value ?? const <LBRow>[];
    final gws = gwsAsync.value ?? const <FGameweek>[];
    final profile = ref.watch(myProfileProvider).value;
    final gwPoints = ref.watch(_gwPointsProvider).value ?? const <String, int>{};
    final rankMove = ref.watch(rankMoveProvider).value;

    final uid = Supabase.instance.client.auth.currentUser?.id;
    final myBatch = (profile?['batch'] ?? '') as String;

    FGameweek? currentGw;
    FGameweek? latestPublished;
    for (final g in gws) {
      currentGw = g;
      if (g.isPublished) latestPublished = g;
    }

    // per-gameweek leader (real)
    LBRow? gwLeader;
    if (latestPublished != null && gwPoints.isNotEmpty) {
      var best = -1;
      for (final r in lb) {
        final p = gwPoints[r.entryId];
        if (p != null && p > best) {
          best = p;
          gwLeader = r;
        }
      }
    }

    // batch aggregates (real)
    final batchSums = <String, (int sum, int count)>{};
    for (final r in lb) {
      if (r.batch.isEmpty) continue;
      final prev = batchSums[r.batch] ?? (0, 0);
      batchSums[r.batch] = (prev.$1 + r.totalPoints, prev.$2 + 1);
    }
    final topBatches = batchSums.entries.toList()
      ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final hasDerby = topBatches.length >= 2;

    final visible = _batchFilter == null
        ? lb
        : lb.where((r) => r.batch == _batchFilter).toList();

    LBRow? me;
    for (final r in lb) {
      if (r.userId == uid) me = r;
    }

    // top 5 + my row (collapsed), or everything
    final List<LBRow> rows;
    if (_expanded || visible.length <= 6) {
      rows = visible;
    } else {
      final head = visible.take(5).toList();
      final meInVisible = visible.where((r) => r.userId == uid).firstOrNull;
      if (meInVisible != null && !head.contains(meInVisible)) {
        rows = [...head, meInVisible];
      } else {
        rows = head;
      }
    }

    return Scaffold(
      backgroundColor: K.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(gwNumber: currentGw?.number, displayName: (profile?['display_name'] ?? '') as String),
            Expanded(
              child: PaperRefresh(
                onRefresh: () => refreshShared(ref),
                child: ListView(
                physics: kPaperScrollPhysics,
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  // league system notice
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                    child: _leagueNotice(myBatch),
                  ),

                  // segmented tabs
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: _segments(myBatch),
                  ),

                  // manager of the gameweek (real)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                    child: _gwLeaderCard(gwLeader, latestPublished, gwPoints),
                  ),

                  // section header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('ترتيب دوري أطباء وطلاب كسلا العام',
                                  style: TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w700, color: K.text)),
                              const SizedBox(height: 2),
                              Text('${_n(lb.length)} مدرب مسجل في الرابطة',
                                  style: TextStyle(
                                      fontSize: 11, color: _muted.withValues(alpha: 0.7))),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _openFilter(batchSums.keys.toList()..sort()),
                          child: Container(
                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: K.navy,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: K.outline),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.tune, size: 14, color: _sky),
                                SizedBox(width: 4),
                                Text('تصفية', style: TextStyle(fontSize: 12, color: _sky)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // table
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                    child: _table(rows, gwPoints, me, visible.length, rankMove),
                  ),

                  // batch derby
                  if (hasDerby)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
                      child: _derbyCard(topBatches, currentGw?.number, gws.length),
                    ),
                ],
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- header ----------

  Widget _header({required int? gwNumber, required String displayName}) {
    return KamsaTopBar(
      gwNumber: gwNumber,
      subtitle: 'الترتيب والدوريات',
      displayName: displayName,
      trailing: gwNumber == null
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: K.navy,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: K.outline),
              ),
              child: Row(
                children: [
                  Text('GW$gwNumber',
                      style: GoogleFonts.jetBrainsMono(
                          fontSize: 12, fontWeight: FontWeight.w700, color: K.cyan)),
                  const SizedBox(width: 6),
                  Text('الجولة $gwNumber', style: TextStyle(fontSize: 12, color: _muted)),
                ],
              ),
            ),
    );
  }

  // ---------- league notice ----------

  Widget _leagueNotice(String myBatch) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: Ffm.plateCard(
        color: Ffm.panel,
        radius: BorderRadius.circular(10),
        border: Ffm.green.withValues(alpha: 0.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Ffm.plate,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Ffm.green.withValues(alpha: 0.45)),
            ),
            child: const Icon(Icons.verified_outlined, size: 20, color: Ffm.green),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('نظام دوريات KaMSA التلقائي', style: Ffm.title(12)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                          color: Ffm.green, borderRadius: BorderRadius.circular(3)),
                      child: Text('مفعّل',
                          style: Ffm.num(8.5,
                              color: Ffm.plate, weight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  myBatch.isEmpty
                      ? 'تسجيلك يشمل الدوري العام تلقائياً — دوري الدفعة يُضاف عند تحديد دفعتك.'
                      : 'أنت مسجل تلقائياً في الدوري العام ودوري دفعة $myBatch.',
                  style: Ffm.label(11, color: Ffm.dim),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- segmented tabs ----------

  Widget _segments(String myBatch) {
    return KamsaSegments(
      style: KamsaSegmentStyle.filled,
      labels: ['الترتيب العام', if (myBatch.isNotEmpty) 'دوري دفعتك (دفعة $myBatch)'],
      index: myBatch.isNotEmpty && _batchFilter == myBatch ? 1 : 0,
      onChanged: (i) => setState(() => _batchFilter = i == 1 ? myBatch : null),
    );
  }

  // ---------- gameweek leader ----------

  Widget _gwLeaderCard(LBRow? leader, FGameweek? gw, Map<String, int> gwPoints) {
    if (gw == null || leader == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: Ffm.plateCard(
          color: Ffm.panel,
          radius: BorderRadius.circular(10),
          border: const Color(0x33F6F1E7),
        ),
        child: Text(
          gw == null
              ? 'لم تُنشر أي جولة بعد — سيظهر الأعلى نقاطاً هنا بعد اعتماد أول جولة.'
              : 'لم تُحتسب نتائج الجولة بعد.',
          style: Ffm.label(11.5, color: Ffm.dim),
        ),
      );
    }
    final pts = gwPoints[leader.entryId] ?? 0;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: Ffm.plateCard(
        color: Ffm.plate,
        radius: BorderRadius.circular(10),
        border: Ffm.gold.withValues(alpha: 0.45),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Ffm.panelSoft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Ffm.gold.withValues(alpha: 0.5)),
                  ),
                  alignment: Alignment.center,
                  child: Text(_initials(leader.displayName),
                      style: Ffm.num(12, color: Ffm.gold, weight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration:
                                const BoxDecoration(color: Ffm.gold, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Text('الأعلى في الجولة (GW${gw.number})',
                              style: Ffm.label(9.5, color: Ffm.gold, spacing: 0.5)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(leader.teamName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Ffm.title(14, color: Ffm.white)),
                      Text(
                        '${leader.displayName}${leader.batch.isEmpty ? '' : ' • دفعة ${leader.batch}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ffm.label(10.5, color: Ffm.dim),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Ffm.panelSoft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x33F6F1E7)),
                  ),
                  child: Column(
                    children: [
                      Text('نقاط الجولة', style: Ffm.label(9, color: Ffm.dim)),
                      Text('$pts',
                          style: Ffm.num(19, color: Ffm.gold, weight: FontWeight.w800)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: kFfmBarHeight,
            child: Row(
              children: [
                Expanded(child: Container(color: Ffm.gold)),
                Container(width: 34, color: Ffm.green),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- standings table ----------

  Widget _table(List<LBRow> rows, Map<String, int> gwPoints, LBRow? me, int total, RankMove? rankMove) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: Ffm.plateCard(
        color: Ffm.panel,
        radius: BorderRadius.circular(10),
        border: const Color(0x33F6F1E7),
      ),
      child: Column(
        children: [
          // header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Ffm.band,
              border: Border(bottom: BorderSide(color: Color(0x33F6F1E7))),
            ),
            child: Row(
              children: [
                SizedBox(
                    width: 34,
                    child: Text('المركز',
                        textAlign: TextAlign.center,
                        style: Ffm.label(10, color: Ffm.dim))),
                Expanded(
                    child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('الفريق والمدرب',
                      style: Ffm.label(10, color: Ffm.dim)),
                )),
                SizedBox(
                    width: 40,
                    child: Text('GW',
                        textAlign: TextAlign.center,
                        style: Ffm.label(10, color: Ffm.dim))),
                SizedBox(
                    width: 52,
                    child: Text('المجموع',
                        textAlign: TextAlign.center,
                        style: Ffm.label(10, color: Ffm.gold))),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('لا يوجد مدربون بعد.',
                  style: Ffm.label(11.5, color: Ffm.dim)),
            )
          else
            for (var i = 0; i < rows.length; i++)
              _rowWidget(
                rows[i],
                gwPts: gwPoints[rows[i].entryId],
                isMe: rows[i].userId == me?.userId,
                isLeader: rows[i].overallRank == 1,
                even: i.isEven,
                move: rankMove,
              ),
          if (!_expanded && total > rows.length)
            GestureDetector(
              onTap: () => setState(() => _expanded = true),
              child: Container(
                width: double.infinity,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: const BoxDecoration(
                  color: Ffm.band,
                  border: Border(top: BorderSide(color: Color(0x33F6F1E7))),
                ),
                child: Text('عرض الكل (${_n(total)})',
                    style: Ffm.label(11.5, color: Ffm.gold)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _rowWidget(
    LBRow r, {
    required int? gwPts,
    required bool isMe,
    required bool isLeader,
    required bool even,
    RankMove? move,
  }) {
    final bar = isMe
        ? Ffm.green
        : isLeader
            ? Ffm.gold
            : move == null || move.delta == 0
                ? Ffm.faint
                : move.climbed
                    ? Ffm.green
                    : Ffm.red;

    return Container(
      decoration: BoxDecoration(
        color: isMe
            ? const Color(0xFF242019)
            : (even ? Ffm.plate : Ffm.panelSoft),
        border: Border(
          bottom: const BorderSide(color: Color(0x22F6F1E7)),
          left: isMe
              ? const BorderSide(color: Ffm.green, width: 3)
              : isLeader
                  ? const BorderSide(color: Ffm.gold, width: 3)
                  : BorderSide.none,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                SizedBox(
                  width: 36,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${r.overallRank}',
                          textAlign: TextAlign.center,
                          style: Ffm.num(13,
                              color: isLeader
                                  ? Ffm.gold
                                  : isMe
                                      ? Ffm.green
                                      : Ffm.white,
                              weight: FontWeight.w800)),
                      // real FPL movement: ▲ climbed / ▼ dropped since last GW
                      if (isMe && move != null && move.delta != 0)
                        Text(
                          move.climbed ? '▲${move.delta}' : '▼${move.delta.abs()}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 8.5,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace',
                            color: move.climbed ? Ffm.green : Ffm.red,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Ffm.plate,
                          border: Border.all(
                            color: isMe
                                ? Ffm.green
                                : (isLeader ? Ffm.gold : Ffm.kit(r.batch)),
                            width: isMe ? 2 : 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(_initials(r.displayName),
                            style: Ffm.num(9,
                                color: isMe
                                    ? Ffm.green
                                    : isLeader
                                        ? Ffm.gold
                                        : Ffm.dim,
                                weight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(r.teamName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Ffm.title(12, color: Ffm.white)),
                                ),
                                if (isLeader) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                        color: Ffm.gold,
                                        borderRadius: BorderRadius.circular(3)),
                                    child: Text('1#',
                                        style: Ffm.num(8.5,
                                            color: Ffm.plate,
                                            weight: FontWeight.w800)),
                                  ),
                                ],
                                if (isMe) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(
                                        color: Ffm.green,
                                        borderRadius: BorderRadius.circular(3)),
                                    child: Text('فريقك',
                                        style: Ffm.label(8.5,
                                            color: Ffm.plate, spacing: 0)),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              '${r.displayName}${r.batch.isEmpty ? '' : ' • دفعة ${r.batch}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Ffm.label(10, color: Ffm.dim),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text(gwPts?.toString() ?? '—',
                      textAlign: TextAlign.center,
                      style: Ffm.num(11, color: Ffm.dim)),
                ),
                SizedBox(
                  width: 52,
                  child: Text('${r.totalPoints}',
                      textAlign: TextAlign.center,
                      style: Ffm.num(13.5,
                          color: isLeader
                              ? Ffm.gold
                              : isMe
                                  ? Ffm.green
                                  : Ffm.white,
                          weight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          SizedBox(height: kFfmBarHeight, child: Container(color: bar)),
        ],
      ),
    );
  }

  // ---------- filter sheet ----------

  Future<void> _openFilter(List<String> batches) async {
    final current = _batchFilter;
    final picked = await showModalBottomSheet<String?>(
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
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('تصفية حسب الدفعة',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: K.text)),
              ),
            ),
            for (final b in ['ALL', ...batches])
              ListTile(
                dense: true,
                onTap: () => Navigator.of(ctx).pop(b),
                leading: Icon(
                  (b == 'ALL' && current == null) || b == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 18,
                  color: K.cyan,
                ),
                title: Text(b == 'ALL' ? 'الكل' : 'دفعة $b',
                    style: TextStyle(fontSize: 13, color: K.text)),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _batchFilter = picked == 'ALL' ? null : picked);
  }

  // ---------- batch derby ----------

  Widget _derbyCard(List<MapEntry<String, (int, int)>> top, int? gwNumber, int totalGws) {
    final a = top[0];
    final b = top[1];
    final sumA = a.value.$1;
    final sumB = b.value.$1;
    final total = sumA + sumB;
    final diff = (sumA - sumB).abs();
    final leaderName = sumA >= sumB ? a.key : b.key;
    final avgA = a.value.$2 == 0 ? 0.0 : sumA / a.value.$2;
    final avgB = b.value.$2 == 0 ? 0.0 : sumB / b.value.$2;

    Widget side(MapEntry<String, (int, int)> e, int sum, double avg, Color accent, Color valueColor) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: K.navy,
            borderRadius: BorderRadius.circular(8),
            border: Border(
              top: BorderSide(color: accent, width: 2),
              left: BorderSide(color: K.outline),
              right: BorderSide(color: K.outline),
              bottom: BorderSide(color: K.outline),
            ),
          ),
          child: Column(
            children: [
              Text('دفعة ${e.key} (${_n(e.value.$2)} مدرب)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: accent)),
              const SizedBox(height: 3),
              Text('${_n(sum)} ن',
                  style: GoogleFonts.jetBrainsMono(
                      fontSize: 15, fontWeight: FontWeight.w800, color: valueColor)),
              const SizedBox(height: 2),
              Text('معدل: ${avg.toStringAsFixed(1)}',
                  style: TextStyle(fontSize: 10, color: _muted.withValues(alpha: 0.7))),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [K.navy, K.navy]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.sports_soccer, size: 18, color: K.cyan),
              const SizedBox(width: 6),
              Expanded(
                child: Text('ديربي الدفعات (Batches Derby)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: K.text)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: K.canvas,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: K.cyan.withValues(alpha: 0.4)),
                ),
                child: Text(
                    gwNumber == null ? 'قبل الانطلاق' : 'الجولة $gwNumber${totalGws > 0 ? ' من $totalGws' : ''}',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: K.cyan)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(a, sumA, avgA, K.cyan, K.cyan),
              const SizedBox(width: 8),
              side(b, sumB, avgB, _amberBadge, K.text),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('+${_n(diff)} نقطة لصالح دفعة $leaderName',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: K.cyan)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: K.navy,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: K.outline),
            ),
            padding: const EdgeInsets.all(2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Row(
                children: [
                  Expanded(
                    flex: total == 0 ? 1 : sumA,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [K.cyan, _sky]),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: total == 0 ? 1 : sumB,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [K.red, _amberBadge]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

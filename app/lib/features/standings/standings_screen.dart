import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/kamsa_top_bar.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../home/home_providers.dart';
import '../pitch/pitch_providers.dart';

// ---------- design tokens (18-standings) ----------
const _muted = Color(0xFFA2C9FF); // text-secondary
const _sky = Color(0xFF38BDF8);
const _rowA = Color(0xFF0D1B33);
const _rowB = Color(0xFF09152B);
const _line = Color(0xFF132545);
const _tableHead = Color(0xFF0E2142);
const _tableBg = Color(0xFF0B1933);
const _tableBorder = Color(0xFF1A2D50);
const _amberBadge = Color(0xFFFFB95F);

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
    final lb = ref.watch(leaderboardProvider).value ?? const <LBRow>[];
    final gws = ref.watch(gameweeksProvider).value ?? const <FGameweek>[];
    final profile = ref.watch(myProfileProvider).value;
    final gwPoints = ref.watch(_gwPointsProvider).value ?? const <String, int>{};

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
              child: ListView(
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
                              const Text('ترتيب دوري أطباء وطلاب كسلا العام',
                                  style: TextStyle(
                                      fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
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
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: K.navy,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFF1E3458)),
                            ),
                            child: Row(
                              children: const [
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
                    child: _table(rows, gwPoints, me, visible.length),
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
                border: Border.all(color: const Color(0xFF1E3458)),
              ),
              child: Row(
                children: [
                  Text('GW$gwNumber',
                      style: GoogleFonts.jetBrainsMono(
                          fontSize: 12, fontWeight: FontWeight.w700, color: K.cyan)),
                  const SizedBox(width: 6),
                  Text('الجولة $gwNumber', style: const TextStyle(fontSize: 12, color: _muted)),
                ],
              ),
            ),
    );
  }

  // ---------- league notice ----------

  Widget _leagueNotice(String myBatch) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [K.navy, Color(0xFF081833)]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.cyan.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: K.cyan.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: K.cyan.withValues(alpha: 0.4)),
            ),
            child: const Icon(Icons.verified_outlined, size: 20, color: K.cyan),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('نظام دوريات KaMSA التلقائي',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(color: K.cyan, borderRadius: BorderRadius.circular(3)),
                      child: const Text('مفعّل',
                          style: TextStyle(
                              fontSize: 9, fontWeight: FontWeight.w800, color: K.canvas)),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  myBatch.isEmpty
                      ? 'تسجيلك يشمل الدوري العام تلقائياً — دوري الدفعة يُضاف عند تحديد دفعتك.'
                      : 'أنت مسجل تلقائياً في الدوري العام ودوري دفعة $myBatch.',
                  style: TextStyle(fontSize: 11, color: _muted.withValues(alpha: 0.8), height: 1.5),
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
    Widget tab(String label, bool active, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            decoration: BoxDecoration(
              color: active ? K.cyan : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              boxShadow: active
                  ? [BoxShadow(color: K.cyan.withValues(alpha: 0.35), blurRadius: 12)]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? K.canvas : _muted.withValues(alpha: 0.8),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF081730),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1A2C4E)),
      ),
      child: Row(
        children: [
          tab('الترتيب العام', _batchFilter == null, () => setState(() => _batchFilter = null)),
          if (myBatch.isNotEmpty) ...[
            const SizedBox(width: 4),
            tab('دوري دفعتك (دفعة $myBatch)', _batchFilter == myBatch,
                () => setState(() => _batchFilter = myBatch)),
          ],
        ],
      ),
    );
  }

  // ---------- gameweek leader ----------

  Widget _gwLeaderCard(LBRow? leader, FGameweek? gw, Map<String, int> gwPoints) {
    if (gw == null || leader == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: K.navy,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF1D355D)),
        ),
        child: Text(
          gw == null
              ? 'لم تُنشر أي جولة بعد — سيظهر الأعلى نقاطاً هنا بعد اعتماد أول جولة.'
              : 'لم تُحتسب نتائج الجولة بعد.',
          style: TextStyle(fontSize: 11.5, color: _muted.withValues(alpha: 0.8)),
        ),
      );
    }
    final pts = gwPoints[leader.entryId] ?? 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF0E2448), Color(0xFF0B1C3A)]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1D355D)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: K.canvas,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: K.cyan.withValues(alpha: 0.5)),
            ),
            alignment: Alignment.center,
            child: Text(_initials(leader.displayName),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: K.cyan)),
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
                      decoration: const BoxDecoration(color: K.cyan, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Text('الأعلى في الجولة (GW${gw.number})',
                        style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                            color: K.cyan)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(leader.teamName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                Text(
                  '${leader.displayName}${leader.batch.isEmpty ? '' : ' • دفعة ${leader.batch}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: _muted.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF06142C),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF1F375F)),
            ),
            child: Column(
              children: [
                const Text('نقاط الجولة', style: TextStyle(fontSize: 10, color: _muted)),
                Text('$pts',
                    style: GoogleFonts.jetBrainsMono(
                        fontSize: 18, fontWeight: FontWeight.w800, color: K.cyan, height: 1.15)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- standings table ----------

  Widget _table(List<LBRow> rows, Map<String, int> gwPoints, LBRow? me, int total) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _tableBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _tableBorder),
      ),
      child: Column(
        children: [
          // header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: _tableHead,
              border: Border(bottom: BorderSide(color: Color(0xFF1C335A))),
            ),
            child: const Row(
              children: [
                SizedBox(width: 34, child: Text('المركز', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _muted, letterSpacing: 0.3))),
                Expanded(child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('الفريق والمدرب', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _muted)),
                )),
                SizedBox(width: 40, child: Text('GW', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _muted))),
                SizedBox(width: 52, child: Text('المجموع', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: K.cyan))),
              ],
            ),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('لا يوجد مدربون بعد.',
                  style: TextStyle(fontSize: 11.5, color: _muted.withValues(alpha: 0.7))),
            )
          else
            for (var i = 0; i < rows.length; i++)
              _rowWidget(
                rows[i],
                gwPts: gwPoints[rows[i].entryId],
                isMe: rows[i].userId == me?.userId,
                isLeader: rows[i].overallRank == 1,
                even: i.isEven,
              ),
          if (!_expanded && total > rows.length)
            GestureDetector(
              onTap: () => setState(() => _expanded = true),
              child: Container(
                width: double.infinity,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: const BoxDecoration(
                  color: _tableHead,
                  border: Border(top: BorderSide(color: Color(0xFF1C335A))),
                ),
                child: Text('عرض الكل (${_n(total)})',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _sky)),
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
  }) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFF0D274C) : (even ? _rowA : _rowB),
        border: isMe
            ? const Border(top: BorderSide(color: K.cyan, width: 2), bottom: BorderSide(color: K.cyan, width: 2))
            : const Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('${r.overallRank}',
                textAlign: TextAlign.center,
                style: GoogleFonts.jetBrainsMono(
                    fontSize: 13,
                    fontWeight: isMe ? FontWeight.w800 : FontWeight.w700,
                    color: isMe ? K.cyan : Colors.white)),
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
                    color: K.canvas,
                    border: Border.all(
                      color: isMe
                          ? K.cyan
                          : (isLeader ? _amberBadge.withValues(alpha: 0.7) : const Color(0xFF1C3258)),
                      width: isMe ? 2 : 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(_initials(r.displayName),
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: isMe ? K.cyan : _muted)),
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
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                          ),
                          if (isLeader) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                  color: _amberBadge, borderRadius: BorderRadius.circular(3)),
                              child: const Text('1#',
                                  style: TextStyle(
                                      fontSize: 9, fontWeight: FontWeight.w800, color: K.canvas)),
                            ),
                          ],
                          if (isMe) ...[
                            const SizedBox(width: 5),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                  color: K.cyan, borderRadius: BorderRadius.circular(3)),
                              child: const Text('فريقك',
                                  style: TextStyle(
                                      fontSize: 9, fontWeight: FontWeight.w900, color: K.canvas)),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        '${r.displayName}${r.batch.isEmpty ? '' : ' • دفعة ${r.batch}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: _muted.withValues(alpha: 0.8)),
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
                style: GoogleFonts.jetBrainsMono(fontSize: 11.5, color: _muted)),
          ),
          SizedBox(
            width: 52,
            child: Text('${r.totalPoints}',
                textAlign: TextAlign.center,
                style: GoogleFonts.jetBrainsMono(
                    fontSize: 13.5,
                    fontWeight: isMe ? FontWeight.w800 : FontWeight.w700,
                    color: isMe || isLeader ? K.cyan : Colors.white)),
          ),
        ],
      ),
    );

    if (!isMe) return content;
    return Container(
      decoration: BoxDecoration(
        boxShadow: [BoxShadow(color: K.cyan.withValues(alpha: 0.22), blurRadius: 15)],
      ),
      child: content,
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
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('تصفية حسب الدفعة',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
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
                    style: const TextStyle(fontSize: 13, color: Colors.white)),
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
            color: const Color(0xFF081833),
            borderRadius: BorderRadius.circular(8),
            border: Border(
              top: BorderSide(color: accent, width: 2),
              left: const BorderSide(color: Color(0xFF152A4E)),
              right: const BorderSide(color: Color(0xFF152A4E)),
              bottom: const BorderSide(color: Color(0xFF152A4E)),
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
        gradient: const LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [K.navy, Color(0xFF07152B)]),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1A2E52)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.sports_soccer, size: 18, color: K.cyan),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('ديربي الدفعات (Batches Derby)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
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
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: K.cyan)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(a, sumA, avgA, K.cyan, K.cyan),
              const SizedBox(width: 8),
              side(b, sumB, avgB, _amberBadge, Colors.white),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('+${_n(diff)} نقطة لصالح دفعة $leaderName',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: K.cyan)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: const Color(0xFF051124),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFF172B4F)),
            ),
            padding: const EdgeInsets.all(2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Row(
                children: [
                  Expanded(
                    flex: total == 0 ? 1 : sumA,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [K.cyan, _sky]),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: total == 0 ? 1 : sumB,
                    child: Container(
                      decoration: const BoxDecoration(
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

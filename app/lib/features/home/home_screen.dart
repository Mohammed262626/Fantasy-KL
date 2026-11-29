import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/kamsa_top_bar.dart';
import '../../core/models.dart';
import '../../core/skeleton_pages.dart';
import '../../core/theme.dart';
import '../auth/login_screen.dart' show OverlappingPing;
import '../pitch/pitch_providers.dart';
import 'home_providers.dart';

// ---------- design tokens (14-home) ----------
const _heroTop = Color(0xFF142C52);
const _heroBot = Color(0xFF0C1F3D);
const _tileTop = Color(0xFF102444);
const _tileBot = Color(0xFF0A1A33);
const _notifBot = Color(0xFF091B36);
const _matchMid = Color(0xFF142E56);
const _boxDark = Color(0xFF09172E);
const _slate200 = Color(0xFFE2E8F0);
const _slate300 = Color(0xFFCBD5E1);
const _slate400 = Color(0xFF94A3B8);
const _slate950 = Color(0xFF020617);
const _cyan300 = Color(0xFF67E8F9);
const _cyan400 = Color(0xFF22D3EE);
const _emerald300 = Color(0xFF6EE7B7);
const _emerald400 = Color(0xFF34D399);
const _rose400 = Color(0xFFFB7185);
const _amber300 = Color(0xFFFCD34D);

/// الرئيسية — KaMSA Home Dashboard (design/14-home) — live data.
class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> with SingleTickerProviderStateMixin {
  late final AnimationController _ping =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  Timer? _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _ping.dispose();
    super.dispose();
  }

  // ---------- helpers ----------

  static String _money(double v) =>
      v % 1 == 0 ? '£${v.toInt()}m' : '£${v.toStringAsFixed(1)}m';

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _fmtKickoff(DateTime utc) {
    final d = utc.toLocal();
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    final day = days[d.weekday - 1];
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final mm = _two(d.minute);
    final suffix = d.hour >= 12 ? 'م' : 'ص';
    return '$day $h12:$mm $suffix';
  }

  static String _relTime(DateTime? t) {
    if (t == null) return '';
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inHours < 1) return 'منذ ${diff.inMinutes} د';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
    return 'منذ ${diff.inDays} يوم';
  }

  static String _statusAr(String s) => switch (s) {
        'injured' => 'إصابة',
        'suspended' => 'إيقاف',
        'unavailable' => 'غير متاح',
        _ => 'غير جاهز',
      };

  @override
  Widget build(BuildContext context) {
    // ---------- live data ----------
    final entryAsync = ref.watch(entryProvider);
    final gwsAsync = ref.watch(gameweeksProvider);

    // First load only: keep showing data during background refreshes.
    if ((entryAsync.isLoading && !entryAsync.hasValue) ||
        (gwsAsync.isLoading && !gwsAsync.hasValue)) {
      return const Scaffold(
        backgroundColor: K.canvas,
        body: SafeArea(bottom: false, child: HomeSkeleton()),
      );
    }

    final entry = entryAsync.value;
    final squadAsync = entry == null
        ? null
        : ref.watch(squadProvider(entry.id));
    final squad = squadAsync?.value ?? const <FSquadPlayer>[];
    final gws = gwsAsync.value ?? const <FGameweek>[];
    final lb = ref.watch(leaderboardProvider).value ?? const <LBRow>[];
    final profile = ref.watch(myProfileProvider).value;
    final result = ref.watch(latestGwResultProvider).value;
    final lineup = ref.watch(myLineupProvider).value;
    final players = ref.watch(playersProvider).value ?? const <FPlayer>[];

    FGameweek? currentGw;
    FGameweek? latestPublished;
    for (final g in gws) {
      currentGw = g;
      if (g.isPublished) latestPublished = g;
    }

    final fixtures = currentGw == null
        ? const <FFixture>[]
        : (ref.watch(gwFixturesProvider(currentGw.id)).value ?? const <FFixture>[]);

    final uid = Supabase.instance.client.auth.currentUser?.id;
    LBRow? me;
    for (final r in lb) {
      if (r.userId == uid) me = r;
    }

    double spent = 0;
    for (final p in squad) {
      spent += p.purchasedPrice;
    }
    final squadValue = spent;
    final bank = 100.0 - spent;
    final complete = squad.length == 7;

    // lineup lock countdown
    final deadline = currentGw?.deadlineAt.toLocal();
    final locked = deadline == null || !deadline.isAfter(_now);
    var days = 0, hours = 0, mins = 0;
    if (!locked) {
      final diff = deadline.difference(_now);
      days = diff.inDays;
      hours = diff.inHours % 24;
      mins = diff.inMinutes % 60;
    }

    // captain
    String? captainName;
    final captainId = lineup?['captain_player_id'] as String?;
    if (captainId != null) {
      for (final p in players) {
        if (p.id == captainId) captainName = p.name;
      }
    }

    // first squad player flagged unavailable
    FSquadPlayer? issue;
    for (final s in squad) {
      if (!s.player.isAvailable) {
        issue = s;
        break;
      }
    }

    return Scaffold(
      backgroundColor: K.canvas,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [K.homeTop, K.canvas, Color(0xFF020B18)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _header(
                gwNumber: currentGw?.number,
                entry: entry,
                profile: profile,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                  children: [
                    _hero(
                      gwNumber: currentGw?.number,
                      totalGws: gws.length,
                      complete: complete,
                      squadCount: squad.length,
                      locked: locked,
                      days: days,
                      hours: hours,
                      mins: mins,
                      freeTransfers: entry?.bank ?? 1,
                    ),
                    const SizedBox(height: 16),
                    _tiles(
                      gwPoints: result?.totalPoints,
                      gwNumber: latestPublished?.number,
                      rank: me?.overallRank,
                      totalPlayers: lb.length,
                      squadValue: squadValue,
                      bank: bank,
                    ),
                    const SizedBox(height: 18),
                    _notificationsHeader(),
                    const SizedBox(height: 8),
                    _notificationsCard(
                      result: result,
                      issue: issue,
                      captainName: captainName,
                      gwNumber: currentGw?.number,
                    ),
                    const SizedBox(height: 18),
                    _fixturesHeader(),
                    const SizedBox(height: 8),
                    if (fixtures.isEmpty)
                      _emptyFixtures(currentGw)
                    else
                      for (final f in fixtures) ...[
                        _fixtureCard(f),
                        const SizedBox(height: 8),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- header ----------

  Widget _header({
    required int? gwNumber,
    required FEntry? entry,
    required Map<String, dynamic>? profile,
  }) {
    final displayName = (profile?['display_name'] ?? profile?['username'] ?? entry?.name) as String?;
    return KamsaTopBar(
      gwNumber: gwNumber,
      subtitle: 'دوري طلاب طب كسلا',
      displayName: displayName,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _tileTop.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: K.cyan.withValues(alpha: 0.4)),
          boxShadow: [BoxShadow(color: K.cyan.withValues(alpha: 0.35), blurRadius: 15, spreadRadius: -2)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              children: [
                const Text('مجموع',
                    style: TextStyle(fontSize: 10, color: _cyan300, fontWeight: FontWeight.w600)),
                const SizedBox(width: 3),
                Text('${(entry?.totalPoints ?? 0).toInt()}',
                    style: GoogleFonts.outfit(
                        fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                const SizedBox(width: 3),
                const Text('نقطة',
                    style: TextStyle(fontSize: 9, color: _slate300, fontWeight: FontWeight.w500)),
              ],
            ),
            Text('Total Pts',
                style: GoogleFonts.outfit(
                    fontSize: 9, color: _cyan400.withValues(alpha: 0.8), height: 1.1)),
          ],
        ),
      ),
    );
  }

  // ---------- hero countdown ----------

  Widget _hero({
    required int? gwNumber,
    required int totalGws,
    required bool complete,
    required int squadCount,
    required bool locked,
    required int days,
    required int hours,
    required int mins,
    required int freeTransfers,
  }) {
    final gwPill = gwNumber == null
        ? 'قبل انطلاق الموسم'
        : 'الجولة $gwNumber من $totalGws • Gameweek $gwNumber of $totalGws';
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_heroTop, _heroBot],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: K.cyan.withValues(alpha: 0.35)),
        boxShadow: [BoxShadow(color: K.cyan.withValues(alpha: 0.35), blurRadius: 15, spreadRadius: -2)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned(
              top: -48,
              left: -48,
              child: Container(
                width: 128,
                height: 128,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    K.cyan.withValues(alpha: 0.15),
                    K.cyan.withValues(alpha: 0),
                  ]),
                ),
              ),
            ),
            Positioned(
              bottom: -40,
              right: -40,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    const Color(0xFF2563EB).withValues(alpha: 0.10),
                    const Color(0xFF2563EB).withValues(alpha: 0),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF083344).withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: _cyan400.withValues(alpha: 0.3)),
                          ),
                          child: Text(gwPill,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFA5F3FC))),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (complete ? K.emerald : K.amber).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: (complete ? K.emerald : K.amber).withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(complete ? Icons.check_circle : Icons.error_outline,
                                size: 13, color: complete ? _emerald400 : K.amber),
                            const SizedBox(width: 4),
                            Text(
                              complete ? 'تشكيلتك مكتملة' : 'التشكيلة غير مكتملة ($squadCount/7)',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: complete ? _emerald400 : K.amber),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(Icons.timer_outlined, size: 16, color: _cyan400),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text('الوقت المتبقي لإقفال التشكيلة (Lineup Lock)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _slate200)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _countBox(_two(days), 'يوم / Days', false),
                      const SizedBox(width: 10),
                      _countBox(_two(hours), 'ساعة / Hrs', false),
                      const SizedBox(width: 10),
                      _countBox(_two(mins), 'دقيقة / Min', true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(height: 1, color: Colors.white.withValues(alpha: 0.1)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => context.go('/transfers'),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: [_cyan400, K.cyan]),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 6),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text('إدارة الانتقالات (Transfers)',
                                    style: TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w800, color: _slate950)),
                                const SizedBox(width: 6),
                                const Icon(Icons.arrow_back, size: 14, color: _slate950),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: K.emerald.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 8,
                              height: 8,
                              child: OverlappingPing(controller: _ping, color: K.emerald),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('$freeTransfers انتقال مجاني',
                                    style: const TextStyle(
                                        fontSize: 11, fontWeight: FontWeight.w700, color: _emerald300)),
                                const Text('بدون خصم نقاط',
                                    style: TextStyle(fontSize: 9, color: _slate400, height: 1.1)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _countBox(String value, String label, bool highlight) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: _boxDark.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Column(
          children: [
            Text(value,
                style: GoogleFonts.outfit(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: highlight ? _cyan400 : Colors.white)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: _cyan300)),
          ],
        ),
      ),
    );
  }

  // ---------- stat tiles ----------

  Widget _tiles({
    required int? gwPoints,
    required int? gwNumber,
    required int? rank,
    required int totalPlayers,
    required double squadValue,
    required double bank,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tile(
          label: gwNumber == null ? 'نقاط الجولة' : 'نقاط الجولة $gwNumber',
          value: gwPoints?.toString() ?? '—',
          valueColor: Colors.white,
          valueSize: 20,
          caption: gwNumber == null ? 'GW Pts' : 'GW$gwNumber Pts',
          captionColor: _cyan400.withValues(alpha: 0.9),
        ),
        const SizedBox(width: 8),
        _tile(
          label: 'الترتيب العام',
          value: rank == null ? '—' : '#$rank',
          valueColor: _cyan300,
          valueSize: 20,
          caption: totalPlayers > 0 ? 'من $totalPlayers' : '—',
          captionColor: _emerald400,
          captionBold: true,
        ),
        const SizedBox(width: 8),
        _tile(
          label: 'قيمة الفريق',
          value: _money(squadValue),
          valueColor: _amber300,
          valueSize: 16,
          caption: 'Squad Val',
          captionColor: _slate400,
        ),
        const SizedBox(width: 8),
        _tile(
          label: 'في البنك',
          value: _money(bank),
          valueColor: Colors.white,
          valueSize: 16,
          caption: 'In Bank',
          captionColor: _slate400,
        ),
      ],
    );
  }

  Widget _tile({
    required String label,
    required String value,
    required Color valueColor,
    required double valueSize,
    required String caption,
    required Color captionColor,
    bool captionBold = false,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_tileTop, _tileBot],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10, fontWeight: FontWeight.w600, color: _slate400, height: 1.2)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: GoogleFonts.outfit(
                      fontSize: valueSize, fontWeight: FontWeight.w800, color: valueColor)),
            ),
            const SizedBox(height: 4),
            Text(caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                    fontSize: 9,
                    fontWeight: captionBold ? FontWeight.w700 : FontWeight.w400,
                    color: captionColor)),
          ],
        ),
      ),
    );
  }

  // ---------- notifications ----------

  Widget _notificationsHeader() {
    return Row(
      children: [
        const Icon(Icons.notifications_active_outlined, size: 15, color: _cyan400),
        const SizedBox(width: 6),
        const Expanded(
          child: Text('آخر الإشعارات / Notifications',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _slate200)),
        ),
      ],
    );
  }

  Widget _notificationsCard({
    required GwResult? result,
    required FSquadPlayer? issue,
    required String? captainName,
    required int? gwNumber,
  }) {
    final items = <Widget>[];

    // 1) results published (real)
    if (result != null) {
      items.add(_notifRow(
        icon: Icons.check_circle_outline,
        color: _emerald400,
        title: 'اعتماد نتائج الجولة ${result.gameweek.number}',
        titleColor: Colors.white,
        time: _relTime(result.gameweek.publishedAt),
        body: TextSpan(children: [
          const TextSpan(text: 'نقاطك في الجولة: '),
          TextSpan(
              text: '${result.totalPoints}',
              style: const TextStyle(color: _emerald300, fontWeight: FontWeight.w700)),
          const TextSpan(text: ' — أُضيفت إلى مجموعك الكلي.'),
        ]),
      ));
    }

    // 2) squad availability (real player status)
    if (issue != null) {
      items.add(_notifRow(
        icon: Icons.warning_amber_rounded,
        color: _rose400,
        title: 'تنبيه حالة لاعب في تشكيلتك',
        titleColor: const Color(0xFFFDA4AF),
        badge: _statusAr(issue.player.status),
        time: '',
        body: TextSpan(children: [
          TextSpan(
              text: '${issue.player.name} (${issue.player.teamName})',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          TextSpan(text: ' — الحالة: ${_statusAr(issue.player.status)}. راجع تشكيلتك قبل الإقفال.'),
        ]),
      ));
    }

    // 3) captain status (real lineup)
    if (gwNumber != null) {
      final hasCaptain = captainName != null;
      items.add(_notifRow(
        icon: Icons.star_outline,
        color: _amber300,
        title: hasCaptain ? 'كابتنك للجولة $gwNumber' : 'لم تختر كابتن بعد',
        titleColor: _amber300,
        time: '',
        body: hasCaptain
            ? TextSpan(children: [
                TextSpan(
                    text: captainName,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                const TextSpan(text: ' هو كابتنك — نقاطه تُضاعف ×2 في هذه الجولة.'),
              ])
            : const TextSpan(
                text: 'افتح تشكيلتي واختر الكابتن قبل إقفال الجولة — مضاعفة نقاطه ×2.'),
      ));
    }

    if (items.isEmpty) {
      items.add(_notifRow(
        icon: Icons.hourglass_empty,
        color: _slate400,
        title: 'لا إشعارات حتى الآن',
        titleColor: _slate300,
        time: '',
        body: const TextSpan(text: 'ستظهر هنا نتائج الجولات وحالة لاعبيك عند توفرها.'),
      ));
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_tileTop, _notifBot],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            items[i],
            if (i != items.length - 1)
              Container(height: 1, color: Colors.white.withValues(alpha: 0.05)),
          ],
        ],
      ),
    );
  }

  Widget _notifRow({
    required IconData icon,
    required Color color,
    required String title,
    required Color titleColor,
    required String time,
    required InlineSpan body,
    String? badge,
  }) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (badge != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: color.withValues(alpha: 0.3)),
                        ),
                        child: Text(badge,
                            style: TextStyle(
                                fontSize: 9, fontWeight: FontWeight.w700, color: color)),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Expanded(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700, color: titleColor)),
                    ),
                    if (time.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(time, style: const TextStyle(fontSize: 10, color: _slate400)),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text.rich(body,
                    style: const TextStyle(fontSize: 11, color: _slate300, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- fixtures ----------

  Widget _fixturesHeader() {
    return Row(
      children: [
        const Icon(Icons.calendar_month_outlined, size: 15, color: _cyan400),
        const SizedBox(width: 6),
        const Expanded(
          child: Text('مباريات هذا الأسبوع / This Week\'s Fixtures',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _slate200)),
        ),
        GestureDetector(
          onTap: () => context.go('/fixtures'),
          child: const Text('جدول المباريات الكامل',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _cyan400)),
        ),
      ],
    );
  }

  Widget _emptyFixtures(FGameweek? gw) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_tileTop, _notifBot],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Text(
        gw == null
            ? 'لا يوجد جدول مباريات بعد — سيُعلن مع انطلاق الموسم.'
            : 'لا توجد مباريات مجدولة لهذه الجولة بعد.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11.5, color: _slate400),
      ),
    );
  }

  Widget _fixtureCard(FFixture f) {
    final postponed = f.status == 'postponed';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_tileTop, _matchMid, _tileTop],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text(f.homeName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                    Text('(${f.homeShort})',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.w500, color: _cyan300)),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: K.cyan.withValues(alpha: 0.2)),
                ),
                child: Column(
                  children: [
                    Text('VS',
                        style: GoogleFonts.outfit(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: K.amber,
                            letterSpacing: 1)),
                    const SizedBox(height: 2),
                    Text(postponed ? 'مؤجلة' : _fmtKickoff(f.kickoffAt),
                        style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: postponed ? K.amber : _slate300)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(f.awayName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
                    Text('(${f.awayShort})',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.w500, color: _cyan300)),
                  ],
                ),
              ),
            ],
          ),
          if (f.venue.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.05)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.stadium_outlined, size: 12, color: _cyan400),
                const SizedBox(width: 4),
                Flexible(
                  child: Text('المكان: ${f.venue}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: _slate400)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

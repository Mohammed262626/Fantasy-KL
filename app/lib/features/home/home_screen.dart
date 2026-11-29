import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/kamsa_top_bar.dart' show initials;
import '../../core/models.dart';
import '../../core/paper_theme.dart';
import '../../core/skeleton_pages.dart';
import '../pitch/pitch_providers.dart';
import 'home_providers.dart';

// ═══════════════════════════════════════════════════════════════════════════
// الرئيسية — «ورق كسلا»
// ═══════════════════════════════════════════════════════════════════════════

class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({super.key});

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  Timer? _tick;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    // 1s tick so the minute flip lands exactly on the minute.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  // ------------------------------------------------------------- helpers

  static String _money(double v) =>
      v % 1 == 0 ? '£${v.toInt()}m' : '£${v.toStringAsFixed(1)}m';

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _fmtDay(DateTime utc) {
    final d = utc.toLocal();
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    return days[d.weekday - 1];
  }

  static String _fmtTime(DateTime utc) {
    final d = utc.toLocal();
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h12:${_two(d.minute)} ${d.hour >= 12 ? 'م' : 'ص'}';
  }

  static String _relTime(DateTime? t) {
    if (t == null) return '';
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inHours < 1) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  static String _statusAr(String s) => switch (s) {
        'injured' => 'مصاب',
        'suspended' => 'موقوف',
        'unavailable' => 'مش متاح',
        _ => 'مش جاهز',
      };

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final entryAsync = ref.watch(entryProvider);
    final gwsAsync = ref.watch(gameweeksProvider);

    if ((entryAsync.isLoading && !entryAsync.hasValue) ||
        (gwsAsync.isLoading && !gwsAsync.hasValue)) {
      return const Scaffold(
        backgroundColor: P.paper,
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

    var spent = 0.0;
    for (final p in squad) {
      spent += p.purchasedPrice;
    }
    final squadValue = spent;
    final bank = 100.0 - spent;
    final complete = squad.length == 7;

    final deadline = currentGw?.deadlineAt.toLocal();
    final locked = deadline == null || !deadline.isAfter(_now);
    var days = 0, hours = 0, mins = 0;
    if (!locked) {
      final diff = deadline.difference(_now);
      days = diff.inDays;
      hours = diff.inHours % 24;
      mins = diff.inMinutes % 60;
    }

    String? captainName;
    final captainId = lineup?['captain_player_id'] as String?;
    if (captainId != null) {
      for (final p in players) {
        if (p.id == captainId) captainName = p.name;
      }
    }

    FSquadPlayer? issue;
    for (final s in squad) {
      if (!s.player.isAvailable) {
        issue = s;
        break;
      }
    }

    final displayName =
        (profile?['display_name'] ?? profile?['username'] ?? entry?.name) as String?;

    return Scaffold(
      backgroundColor: P.paper,
      body: PaperBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _header(
                displayName: displayName,
                totalPoints: (entry?.totalPoints ?? 0).toInt(),
                gwNumber: currentGw?.number,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 16, bottom: 28),
                  children: [
                    _countdown(
                      gwNumber: currentGw?.number,
                      totalGws: gws.length,
                      locked: locked,
                      days: days,
                      hours: hours,
                      mins: mins,
                      complete: complete,
                      squadCount: squad.length,
                      freeTransfers: entry?.bank ?? 1,
                    ),
                    const SizedBox(height: 26),
                    _statsStrip(
                      gwPoints: result?.totalPoints,
                      gwNumber: latestPublished?.number,
                      rank: me?.overallRank,
                      totalPlayers: lb.length,
                      squadValue: squadValue,
                      bank: bank,
                    ),
                    const SizedBox(height: 26),
                    _section('دفتر الأخبار', 'كل اللي يخص فريقك'),
                    const SizedBox(height: 10),
                    _notices(
                      result: result,
                      issue: issue,
                      captainName: captainName,
                      gwNumber: currentGw?.number,
                    ),
                    const SizedBox(height: 26),
                    _section(
                      'تذاكر الجولة',
                      currentGw == null ? 'لسه ما في جدول' : 'احتفظ بالتذكرة',
                      action: 'جدول كامل',
                      onAction: () => context.go('/fixtures'),
                    ),
                    const SizedBox(height: 12),
                    if (fixtures.isEmpty)
                      _emptyTickets(currentGw)
                    else
                      for (var i = 0; i < fixtures.length; i++) ...[
                        _ticket(fixtures[i], index: i),
                        if (i != fixtures.length - 1) const SizedBox(height: 14),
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

  // ------------------------------------------------------------- header

  Widget _header({
    required String? displayName,
    required int totalPoints,
    required int? gwNumber,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: P.paper,
        border: const Border(bottom: BorderSide(color: P.ink, width: 2)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // greeting
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(kamsaGreeting(_now),
                        style: pBody(12, color: P.rust, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      displayName?.trim().isNotEmpty == true
                          ? displayName!
                          : 'يا دكتور',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pTitle(22),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const PIcon(PIconType.ball, size: 13, color: P.muted),
                        const SizedBox(width: 4),
                        Text('دوري طلاب طب كسلا',
                            style: pLabel(10.5, color: P.muted)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // points rubber stamp
              Transform.rotate(
                angle: 0.035,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(9, 5, 9, 6),
                  decoration: BoxDecoration(
                    color: P.paperShade,
                    border: kEdge(width: 1.8),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('المجموع',
                          style: pLabel(9, color: P.inkSoft, spacing: 1)),
                      Text(_two(totalPoints),
                          style: pNum(24, color: P.green, spacing: 1)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Pressable(
                onTap: () => context.push('/profile'),
                radius: 4,
                slide: 2,
                child: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: paperCard(fill: P.paper, radius: 4, shadow: false),
                  child: Text(
                    initials(displayName),
                    style: pTitle(12, color: P.green),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- countdown

  Widget _countdown({
    required int? gwNumber,
    required int totalGws,
    required bool locked,
    required int days,
    required int hours,
    required int mins,
    required bool complete,
    required int squadCount,
    required int freeTransfers,
  }) {
    final card = Container(
      decoration: paperCard(fill: P.green, radius: 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // header strip (cream)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: const BoxDecoration(
              color: P.paper,
              border: Border(bottom: BorderSide(color: P.ink, width: 2)),
            ),
            child: Row(
              children: [
                Text(
                  gwNumber == null
                      ? 'قبل ما ينطلق الموسم'
                      : 'الجولة $gwNumber',
                  style: pLabel(11.5, color: P.ink, spacing: 0.3)
                      .copyWith(fontWeight: FontWeight.w900),
                ),
                if (gwNumber != null && totalGws > 0) ...[
                  const SizedBox(width: 6),
                  Text('من $totalGws', style: pLabel(10.5, color: P.muted)),
                ],
                const Spacer(),
                const PIcon(PIconType.clock, size: 13, color: P.inkSoft),
                const SizedBox(width: 4),
                Text('إقفال التشكيلة',
                    style: pLabel(10.5, color: P.inkSoft)),
              ],
            ),
          ),
          // scoreboard
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 34, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      locked ? 'قفلنا التشكيلة' : 'باقي للإقفال',
                      style: pBody(12, color: P.sand, weight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: DashedLine(color: P.paper.withValues(alpha: 0.35))),
                    const SizedBox(width: 8),
                    Text(
                      complete ? 'جاهز' : 'ناقص ${7 - squadCount}',
                      style: pLabel(10.5, color: complete ? P.paper : P.sand),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (locked)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const PIcon(PIconType.whistle, size: 26, color: P.sand),
                        const SizedBox(width: 10),
                        Text('باب الانتقالات مقفول',
                            style: pTitle(22, color: P.paper)),
                      ],
                    ),
                  )
                else
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _unit(_two(days), 'يوم', highlight: false),
                            _colon(),
                            _unit(_two(hours), 'ساعة', highlight: false),
                            _colon(),
                            _unit(_two(mins), 'دقيقة', highlight: true),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 13),
                DashedLine(color: P.paper.withValues(alpha: 0.4), dash: 5, gap: 4),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Pressable(
                        onTap: () => context.go('/transfers'),
                        radius: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: paperCard(fill: P.paper, radius: 4, shadow: false),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                complete ? 'ظبّط الانتقالات' : 'كمّل تشكيلتك',
                                style: pTitle(12.5, color: P.ink),
                              ),
                              const SizedBox(width: 6),
                              const PIcon(PIconType.transfer, size: 15, color: P.ink),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const PIcon(PIconType.whistle, size: 14, color: P.sand),
                            const SizedBox(width: 5),
                            Text('$freeTransfers انتقال مجاني',
                                style: pLabel(11.5, color: P.paper)),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text('بدون خصم نقاط',
                            style: pLabel(9.5, color: P.paper.withValues(alpha: 0.7))),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final stamped = Stack(
      clipBehavior: Clip.none,
      children: [
        card,
        PositionedDirectional(
          top: -11,
          start: 24,
          child: Transform.rotate(
            angle: -0.06,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: complete ? P.paper : P.sand,
                border: kEdge(width: 2),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                complete ? 'التشكيلة مكتملة' : 'التشكيلة ناقصة',
                style: pLabel(9.5, color: P.ink, spacing: 0.4),
              ),
            ),
          ),
        ),
      ],
    );

    // Full-bleed look without an OverflowBox: a ListView gives its children an
    // unbounded height, and OverflowBox would try to be infinitely tall there
    // (which collapses the page in release). A plain transform shifts the
    // card 16px past the end edge and never touches layout.
    return Transform.translate(
      offset: const Offset(-16, 0),
      child: stamped,
    );
  }

  Widget _unit(String value, String label, {required bool highlight}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _FlipDigit(value, size: 62, color: highlight ? P.sand : P.paper),
        const SizedBox(height: 2),
        Text(label, style: pLabel(10.5, color: P.paper.withValues(alpha: 0.75))),
      ],
    );
  }

  Widget _colon() => Padding(
        padding: const EdgeInsets.only(bottom: 20, left: 9, right: 9),
        child: Text(':', style: pNum(38, color: P.sand.withValues(alpha: 0.8))),
      );

  // ------------------------------------------------------------- stats

  Widget _statsStrip({
    required int? gwPoints,
    required int? gwNumber,
    required int? rank,
    required int totalPlayers,
    required double squadValue,
    required double bank,
  }) {
    final cells = <Widget>[
      _stat(
        gwNumber == null ? 'نقاط الجولة' : 'نقاط ج$gwNumber',
        gwPoints?.toString() ?? '—',
      ),
      _stat(
        'ترتيبك',
        rank == null ? '—' : '#$rank',
        caption: totalPlayers > 0 ? 'من $totalPlayers' : null,
      ),
      _stat('قيمة الفريق', _money(squadValue)),
      _stat('في البنك', _money(bank), accent: P.green),
    ];

    return Container(
      margin: const EdgeInsetsDirectional.only(start: 14, end: 14),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: paperCard(radius: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0)
              const SizedBox(
                height: 38,
                child: DashedLine(vertical: true, color: P.hair, dash: 3, gap: 3),
              ),
            Expanded(child: cells[i]),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, String value, {String? caption, Color? accent}) {
    return Column(
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: pLabel(10, color: P.muted)),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: pNum(21, color: accent ?? P.ink)),
        ),
        if (caption != null) ...[
          const SizedBox(height: 1),
          Text(caption, style: pLabel(9, color: P.muted)),
        ],
      ],
    );
  }

  // ---------------------------------------------------------- section head

  Widget _section(String title, String hint, {String? action, VoidCallback? onAction}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(title, style: pTitle(17)),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pLabel(10, color: P.muted)),
            ),
          ),
          if (action != null)
            Pressable(
              onTap: onAction,
              radius: 3,
              slide: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: paperCard(radius: 3, shadow: false),
                child: Text(action, style: pLabel(10, color: P.ink)),
              ),
            ),
        ],
      ),
    );
  }

  // --------------------------------------------------------- notices

  Widget _notices({
    required GwResult? result,
    required FSquadPlayer? issue,
    required String? captainName,
    required int? gwNumber,
  }) {
    final slips = <Widget>[];

    if (result != null) {
      slips.add(_slip(
        icon: PIconType.trophy,
        color: P.green,
        title: 'نتائج الجولة ${result.gameweek.number} طلعت',
        time: _relTime(result.gameweek.publishedAt),
        body: 'جبت ${result.totalPoints} نقطة، واتضافت على مجموعك.',
      ));
    }

    if (issue != null) {
      slips.add(_slip(
        icon: PIconType.alert,
        color: P.rust,
        title: '${issue.player.name} مش جاهز',
        time: '',
        badge: _statusAr(issue.player.status),
        body: 'اللاعب ده في تشكيلتك وحالته ${_statusAr(issue.player.status)} — '
            'شوف بديل قبل الإقفال.',
      ));
    }

    if (gwNumber != null) {
      final hasCaptain = captainName != null;
      slips.add(_slip(
        icon: PIconType.star,
        color: P.sand,
        title: hasCaptain ? 'كابتن الجولة: $captainName' : 'لسه ما اخترت كابتن',
        time: '',
        body: hasCaptain
            ? 'نقاطه بتتضاعف ×٢ في الجولة $gwNumber.'
            : 'افتح تشكيلتي واختار كابتن — نقاطه بتتضاعف ×٢.',
      ));
    }

    if (slips.isEmpty) {
      slips.add(_slip(
        icon: PIconType.bell,
        color: P.muted,
        title: 'ما في جديد',
        time: '',
        body: 'أول ما تنزل نتائج أو نتغير حالة لاعب، الخبر بيجي هنا.',
      ));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          for (var i = 0; i < slips.length; i++) ...[
            slips[i],
            if (i != slips.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _slip({
    required PIconType icon,
    required Color color,
    required String title,
    required String time,
    required String body,
    String? badge,
  }) {
    return Container(
      decoration: paperCard(radius: 4),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // colour spine
            Container(width: 5, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PIcon(icon, size: 15, color: color),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: pTitle(12.5)),
                        ),
                        if (badge != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.14),
                              border: Border.all(color: color, width: 1.2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: Text(badge, style: pLabel(8.5, color: color)),
                          ),
                          const SizedBox(width: 5),
                        ],
                        if (time.isNotEmpty)
                          Text(time, style: pLabel(9, color: P.muted)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(body, style: pBody(11.5, color: P.inkSoft)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------- tickets

  Widget _emptyTickets(FGameweek? gw) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: paperCard(fill: P.paperShade, radius: 4, shadow: false),
        child: Row(
          children: [
            const PIcon(PIconType.calendar, size: 22, color: P.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                gw == null
                    ? 'الجدول بينزل مع انطلاق الموسم — استنى شوية.'
                    : 'ما في مباريات للجولة دي لحد الآن.',
                style: pBody(11.5, color: P.inkSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ticket(FFixture f, {required int index}) {
    final postponed = f.status == 'postponed';
    final played = f.homeGoals != null && f.awayGoals != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        decoration: paperCard(radius: 4, shadow: false).copyWith(
          boxShadow: const [
            BoxShadow(color: P.ink, offset: Offset(0, 4), blurRadius: 0),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // stub
              Container(
                color: P.paperShade,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Text('تذكرة ${_two(index + 1)}',
                        style: pLabel(9, color: P.muted, spacing: 1)),
                    const SizedBox(width: 8),
                    Expanded(child: DashedLine(color: P.hair, dash: 3, gap: 3)),
                    const SizedBox(width: 8),
                    Text(
                      postponed ? 'مؤجلة' : '${_fmtDay(f.kickoffAt)} · ${_fmtTime(f.kickoffAt)}',
                      style: pLabel(9.5,
                          color: postponed ? P.rust : P.inkSoft),
                    ),
                  ],
                ),
              ),
              const DashedLine(color: P.inkSoft, dash: 6, gap: 4),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Row(
                  children: [
                    Expanded(child: _teamSide(f.homeName, f.homeShort, alignEnd: false)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: played
                          ? Text('${f.homeGoals} — ${f.awayGoals}',
                              style: pNum(26, color: P.ink))
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                border: kEdge(width: 1.6),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Text('ضد', style: pLabel(10, color: P.ink)),
                            ),
                    ),
                    Expanded(child: _teamSide(f.awayName, f.awayShort, alignEnd: true)),
                  ],
                ),
              ),
              if (f.venue.isNotEmpty) ...[
                const DashedLine(color: P.hair, dash: 3, gap: 3),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 7, 12, 9),
                  child: Row(
                    children: [
                      const PIcon(PIconType.pin, size: 12, color: P.muted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(f.venue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pLabel(9.5, color: P.muted)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _teamSide(String name, String short, {required bool alignEnd}) {
    final color = batchColor(short);
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(
          name.isEmpty ? 'دفعة' : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.left : TextAlign.right,
          style: pTitle(12.5),
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                short.isEmpty ? '—' : short,
                style: pLabel(8.5, color: P.paper, spacing: 0.6),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              short.isEmpty ? '' : batchLabel(short),
              style: pLabel(9, color: P.muted),
            ),
          ],
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Scoreboard digit — flips on change, nothing else moves.
// ═══════════════════════════════════════════════════════════════════════════

class _FlipDigit extends StatelessWidget {
  const _FlipDigit(this.value, {required this.size, required this.color});

  final String value;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final t = animation.value;
            final angle = (1 - t) * 1.15;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0035)
                ..rotateX(angle),
              child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
            );
          },
          child: child,
        );
      },
      child: Text(
        value,
        key: ValueKey('$value-$size'),
        style: pNum(size, color: color, spacing: 1.5),
      ),
    );
  }
}
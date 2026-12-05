import 'package:flutter/material.dart';
import '../../core/paper_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/kamsa_top_bar.dart';
import '../../core/models.dart';
import '../../core/paper_theme.dart';
import '../../design/ffm_theme.dart';
import '../home/home_providers.dart';
import 'ffm_match_card.dart';

/// المباريات — every gameweek's fixtures as paper tickets.
class FixturesScreen extends ConsumerStatefulWidget {
  const FixturesScreen({super.key});

  @override
  ConsumerState<FixturesScreen> createState() => _FixturesScreenState();
}

class _FixturesScreenState extends ConsumerState<FixturesScreen> {
  String? _gwId; // null = current gameweek

  @override
  Widget build(BuildContext context) {
    final gwsAsync = ref.watch(gameweeksProvider);
    final gws = gwsAsync.value ?? const <FGameweek>[];

    if (gwsAsync.isLoading && !gwsAsync.hasValue) {
      return Scaffold(
        backgroundColor: P.paper,
        body: PaperBackground(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                const KamsaTopBar(subtitle: 'دوري طلاب طب كسلا'),
                Expanded(
                  child: Center(
                    child: Text('نجيب الجدول…', style: TextStyle(color: P.muted)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    FGameweek? current;
    for (final g in gws) {
      current = g;
    }
    final selected = gws.firstWhere(
      (g) => g.id == _gwId,
      orElse: () => current ?? FGameweek(
        id: '',
        number: 0,
        title: '',
        deadlineAt: DateTime.now(),
        isPublished: false,
      ),
    );

    final fixtures = selected.id.isEmpty
        ? const <FFixture>[]
        : (ref.watch(gwFixturesProvider(selected.id)).value ?? const <FFixture>[]);

    return Scaffold(
      backgroundColor: P.paper,
      body: PaperBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              KamsaTopBar(
                gwNumber: selected.number == 0 ? null : selected.number,
                subtitle: 'دوري طلاب طب كسلا',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: P.paperShade,
                    border: Border.all(color: P.ink, width: 1.6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: Text('${fixtures.length} مباريات', style: pLabel(10, color: P.inkSoft)),
                ),
              ),
              Expanded(
                child: PaperRefresh(
                  onRefresh: () => refreshShared(ref),
                  child: ListView(
                    physics: kPaperScrollPhysics,
                    padding: const EdgeInsets.only(top: 14, bottom: 28),
                  children: [
                    if (gws.isNotEmpty) ...[
                      _gwPicker(gws, selected),
                      const SizedBox(height: 16),
                    ],
                    _title(selected),
                    const SizedBox(height: 10),
                    if (fixtures.isEmpty)
                      _empty(selected)
                    else
                      for (var i = 0; i < fixtures.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: FfmMatchCard(fixture: fixtures[i], index: i + 1),
                        ),
                        if (i != fixtures.length - 1) const SizedBox(height: 14),
                      ],
                  ],
                ),
            ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Previous / current / next gameweek switcher.
  Widget _gwPicker(List<FGameweek> gws, FGameweek selected) {
    final idx = gws.indexWhere((g) => g.id == selected.id);
    final hasPrev = idx > 0;
    final hasNext = idx >= 0 && idx < gws.length - 1;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          _arrow(
            icon: PIconType.arrowRight,
            enabled: hasPrev,
            onTap: () => setState(() => _gwId = gws[idx - 1].id),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: Ffm.plateCard(
                color: Ffm.panel,
                radius: BorderRadius.circular(6),
                border: const Color(0x33F6F1E7),
              ),
              child: Column(
                children: [
                  Text('الجولة ${selected.number}', style: Ffm.title(14)),
                  const SizedBox(height: 1),
                  Text(
                    selected.isPublished ? 'النتائج معتمدة' : 'مباريات لم تُلعب بعد',
                    style: Ffm.label(9.5,
                        color: selected.isPublished ? Ffm.green : Ffm.dim),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _arrow(
            icon: PIconType.arrowLeft,
            enabled: hasNext,
            onTap: () => setState(() => _gwId = gws[idx + 1].id),
          ),
        ],
      ),
    );
  }

  Widget _arrow({required PIconType icon, required bool enabled, required VoidCallback onTap}) {
    return Pressable(
      onTap: enabled ? onTap : null,
      radius: 6,
      child: Container(
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: Ffm.plateCard(
          color: Ffm.panel,
          radius: BorderRadius.circular(6),
          border: const Color(0x33F6F1E7),
        ),
        child: PIcon(icon, size: 18, color: enabled ? Ffm.gold : Ffm.faint),
      ),
    );
  }

  Widget _title(FGameweek gw) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          const Icon(Icons.calendar_today_outlined, size: 14, color: Ffm.gold),
          const SizedBox(width: 6),
          Text('تذاكر الجولة ${gw.number}', style: Ffm.title(14, color: P.ink)),
        ],
      ),
    );
  }

  Widget _empty(FGameweek gw) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: paperCard(fill: P.paperShade, radius: 4, shadow: false),
        child: Row(
          children: [
            PIcon(PIconType.calendar, size: 22, color: P.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                gw.number == 0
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
}

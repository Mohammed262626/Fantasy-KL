import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/kamsa_top_bar.dart' show money;
import '../../core/models.dart';
import '../../core/paper_theme.dart';
import '../../core/player_avatar.dart';
import '../home/home_providers.dart';
import 'pitch_providers.dart';

/// «القائمة» — the squad as rows, FPL-style.
///
/// Same team as the board, but readable: position groups, kit badge, name,
/// price, season points, next opponent and availability. Tapping a row opens
/// the same player sheet the board uses.
class SquadListTab extends ConsumerWidget {
  const SquadListTab({
    super.key,
    required this.squad,
    required this.captainId,
    required this.viceId,
    required this.bank,
    required this.freeTransfers,
    required this.starterIds,
    required this.benchIds,
    required this.onOpen,
  });

  final List<FSquadPlayer> squad;
  final String? captainId;
  final String? viceId;
  final double bank;
  final int freeTransfers;

  /// Ids of the XI and the bench, so both views agree on who starts.
  final List<String> starterIds;
  final List<String> benchIds;
  final void Function(FSquadPlayer player) onOpen;

  static const _groups = ['GK', 'DEF', 'MID', 'FWD'];
  static const _groupLabel = {'GK': 'حراسة المرمى', 'DEF': 'الدفاع', 'MID': 'الوسط', 'FWD': 'الهجوم'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(playerSeasonPointsProvider).value ?? const <String, int>{};
    final next = ref.watch(teamNextFixtureProvider).value ?? const <String, ({String opp, bool home})>{};
    final result = ref.watch(latestGwResultProvider).value;

    var spent = 0.0;
    for (final p in squad) {
      spent += p.purchasedPrice;
    }

    final starters = squad.where((p) => starterIds.contains(p.playerId)).toList();
    final bench = squad.where((p) => benchIds.contains(p.playerId)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _summary(context, result?.totalPoints, spent),
        for (final g in _groups)
          ..._group(
            context,
            g,
            starters.where((p) => p.player.position == g).toList(),
            points,
            next,
          ),
        if (bench.isNotEmpty) ...[
          const SizedBox(height: 10),
          _groupHeader('البدلاء', bench.length, color: P.muted),
          for (final p in bench) _row(context, p, points, next, bench: true),
        ],
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _summary(BuildContext context, int? gwPoints, double spent) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: paperCard(radius: 4, shadow: false),
      child: Row(
        children: [
          _cell('نقاط الجولة', gwPoints?.toString() ?? '—'),
          _divider(),
          _cell('قيمة الفريق', money(spent)),
          _divider(),
          _cell('في البنك', money(bank)),
          _divider(),
          _cell('انتقالات', '$freeTransfers'),
        ],
      ),
    );
  }

  Widget _cell(String label, String value) => Expanded(
        child: Column(
          children: [
            Text(label, style: pLabel(9.5, color: P.muted)),
            const SizedBox(height: 3),
            FittedBox(child: Text(value, style: pNum(17, color: P.ink))),
          ],
        ),
      );

  Widget _divider() => SizedBox(
        height: 30,
        child: DashedLine(vertical: true, color: P.hair, dash: 3, gap: 3),
      );

  List<Widget> _group(
    BuildContext context,
    String position,
    List<FSquadPlayer> players,
    Map<String, int> points,
    Map<String, ({String opp, bool home})> next,
  ) {
    if (players.isEmpty) return const [];
    return [
      const SizedBox(height: 10),
      _groupHeader(_groupLabel[position]!, players.length,
          color: switch (position) {
            'GK' => P.sand,
            'DEF' => P.greenInk,
            'MID' => P.green,
            _ => P.rust,
          }),
      for (final p in players) _row(context, p, points, next),
    ];
  }

  Widget _groupHeader(String label, int count, {required Color color}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
        child: Row(
          children: [
            Container(width: 4, height: 14, color: color),
            const SizedBox(width: 8),
            Text(label, style: pLabel(11, color: P.inkSoft, spacing: 0.3)),
            const SizedBox(width: 6),
            Text('$count', style: pLabel(10, color: P.muted)),
          ],
        ),
      );

  Widget _row(
    BuildContext context,
    FSquadPlayer sp,
    Map<String, int> points,
    Map<String, ({String opp, bool home})> next, {
    bool bench = false,
  }) {
    final p = sp.player;
    final kit = batchColor(p.teamShort);
    final fix = next[p.teamName];
    final captain = p.id == captainId;
    final vice = p.id == viceId;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Pressable(
        onTap: () => onOpen(sp),
        radius: 4,
        slide: 0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: paperCard(radius: 4, shadow: false),
          child: Row(
            children: [
              PlayerAvatar(
                name: p.name,
                photoUrl: p.photoUrl,
                batchShort: p.teamShort,
                size: 34,
              ),
              const SizedBox(width: 9),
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
                              style: pTitle(12.5)),
                        ),
                        if (captain) ...[
                          const SizedBox(width: 4),
                          _tag('C', P.ink),
                        ] else if (vice) ...[
                          const SizedBox(width: 4),
                          _tag('V', P.muted),
                        ],
                        if (!p.isAvailable) ...[
                          const SizedBox(width: 4),
                          _tag('!', P.rust),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: kit,
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: Text(p.teamShort,
                              style: pLabel(8, color: P.paper, spacing: 0.4)),
                        ),
                        const SizedBox(width: 5),
                        Text(p.positionAr, style: pLabel(9, color: P.muted)),
                        if (fix != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${fix.home ? 'ضد' : 'خارجياً عند'} ${fix.opp}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: pLabel(9, color: P.inkSoft),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(money(sp.purchasedPrice), style: pNum(14, color: P.ink)),
                  const SizedBox(height: 2),
                  Text('${points[p.id] ?? 0} نقطة', style: pLabel(9, color: P.muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.2),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Text(text,
            style: pLabel(8, color: color).copyWith(fontWeight: FontWeight.w900)),
      );
}
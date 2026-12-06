import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import 'uni_pitch.dart';

/// Home > Points — one gameweek at a time, read-only.
/// Captain points are doubled; bench points are shown muted and not counted.
class PointsTab extends ConsumerStatefulWidget {
  const PointsTab({super.key});

  @override
  ConsumerState<PointsTab> createState() => _PointsTabState();
}

class _PointsTabState extends ConsumerState<PointsTab> {
  String? _gwId;

  int _defaultIndex(List<UniGameweek> gws) {
    for (var i = gws.length - 1; i >= 0; i--) {
      if (gws[i].isFinished) return i;
    }
    for (var i = 0; i < gws.length; i++) {
      if (gws[i].isCurrent) return i;
    }
    return gws.length - 1;
  }

  @override
  Widget build(BuildContext context) {
    final gwsAsync = ref.watch(uniGameweeksProvider);
    final squadAsync = ref.watch(uniSquadProvider);

    return gwsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: Uni.lime),
      ),
      error: (e, _) => _retry(() => ref.invalidate(uniGameweeksProvider)),
      data: (gws) {
        if (gws.isEmpty) {
          return const _Empty(
            icon: Icons.event_busy_rounded,
            text: 'No gameweeks yet.',
          );
        }
        var index = gws.indexWhere((g) => g.id == _gwId);
        if (index < 0) index = _defaultIndex(gws);
        final gw = gws[index];

        return squadAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: Uni.lime),
          ),
          error: (e, _) => _retry(() => ref.invalidate(uniSquadProvider)),
          data: (squad) {
            if (squad == null) {
              return const _Empty(
                icon: Icons.groups_rounded,
                text: 'No squad yet.',
              );
            }
            final finished = gw.isFinished;
            final stats = finished
                ? ref.watch(uniPlayerStatsProvider(gw.id)).value ??
                    const <String, UniPlayerStats>{}
                : const <String, UniPlayerStats>{};
            final summary = finished
                ? ref.watch(uniGwSummaryProvider(gw.id)).value
                : null;
            final transfers =
                ref.watch(uniTransfersProvider(squad.id)).value ??
                    const <UniTransfer>[];
            final gwTransfers =
                transfers.where((t) => t.gameweekId == gw.id).toList();
            final cost = gwTransfers.fold<int>(0, (s, t) => s + t.pointsHit);

            var total = 0;
            for (final p in squad.starters) {
              total += (stats[p.player.id]?.points ?? 0) *
                  (p.isCaptain ? 2 : 1);
            }

            return LayoutBuilder(
              builder: (context, box) {
                final pitchHeight =
                    box.maxHeight - (finished ? 190 : 236);
                return ListView(
              padding: const EdgeInsets.only(top: 2, bottom: 18),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: _selector(gws, index),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: _summary(
                    gw: gw,
                    total: total,
                    average: summary?.avgPoints,
                    highest: summary?.topPoints,
                    transfers: gwTransfers.length,
                    cost: cost,
                  ),
                ),
                if (!finished)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Uni.surface2,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Uni.line),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.hourglass_top_rounded,
                              size: 16, color: Uni.dim),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Points will appear after the matches.',
                              style: Uni.body(11, color: Uni.dim),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                UniPitch(
                  squad: squad,
                  mode: PitchMode.points,
                  stats: stats,
                  availableHeight: pitchHeight,
                  onTap: (sp) => _breakdown(gw, sp, stats[sp.player.id]),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Text(
                    'Read-only · bench points do not count · captain x2',
                    style: Uni.body(9.5, color: Uni.faint),
                  ),
                ),
              ],
            );
              },
            );
          },
        );
      },
    );
  }

  Widget _selector(List<UniGameweek> gws, int index) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: Uni.card(color: Uni.surface2),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous gameweek',
            onPressed:
                index > 0 ? () => setState(() => _gwId = gws[index - 1].id) : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 24),
          ),
          Expanded(
            child: Column(
              children: [
                Text('Gameweek ${gws[index].number}', style: Uni.title(15)),
                Text(
                  gws[index].isFinished
                      ? 'Finished'
                      : gws[index].isCurrent
                          ? 'In progress'
                          : 'Upcoming',
                  style: Uni.body(9.5, color: Uni.faint),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Next gameweek',
            onPressed: index < gws.length - 1
                ? () => setState(() => _gwId = gws[index + 1].id)
                : null,
            icon: const Icon(Icons.chevron_right_rounded, size: 24),
          ),
        ],
      ),
    );
  }

  Widget _summary({
    required UniGameweek gw,
    required int total,
    required double? average,
    required int? highest,
    required int transfers,
    required int cost,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: Uni.card(color: Uni.surface2),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('GW${gw.number} POINTS',
                        style: Uni.num(8, color: Uni.faint)),
                    const SizedBox(height: 2),
                    Text(
                      gw.isFinished ? '$total' : '—',
                      style: Uni.num(30,
                          color: gw.isFinished ? Uni.lime : Uni.dim,
                          weight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Uni.lime.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Uni.lime.withValues(alpha: 0.35)),
                ),
                child: Text('CAPTAIN x2',
                    style: Uni.num(7.5, color: Uni.lime)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _metric('AVERAGE', gw.isFinished ? _num(average) : '—'),
              _metric('HIGHEST', gw.isFinished ? _num(highest) : '—'),
              _metric('TRANSFERS', '$transfers'),
              _metric('COST', cost > 0 ? '-$cost' : '0',
                  color: cost > 0 ? Uni.red : Uni.text),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Uni.num(7, color: Uni.faint)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: Uni.num(12, color: color ?? Uni.text,
                    weight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  static String _num(num? value) => value == null ? '—' : '$value';

  Future<void> _breakdown(
    UniGameweek gw,
    UniSquadPlayer sp,
    UniPlayerStats? s,
  ) async {
    final bench = !sp.isStarter;
    final rows = <(String, String)>[
      ('Minutes', '${s?.minutes ?? 0}'),
      ('Goals', '${s?.goals ?? 0}'),
      ('Assists', '${s?.assists ?? 0}'),
      ('Clean sheet', (s?.cleanSheet ?? false) ? 'Yes' : 'No'),
      ('Yellow cards', '${s?.yellowCards ?? 0}'),
      ('Red cards', '${s?.redCards ?? 0}'),
    ];
    final base = s?.points ?? 0;
    final total = base * (sp.isCaptain ? 2 : 1);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Uni.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(sp.player.name, style: Uni.title(18)),
              const SizedBox(height: 2),
              Text(
                '${sp.player.position} · ${sp.player.club?.name ?? ''}'
                ' · GW${gw.number}${bench ? ' · bench' : ''}',
                style: Uni.body(11, color: Uni.dim),
              ),
              const SizedBox(height: 12),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(row.$1,
                            style: Uni.body(12, color: Uni.dim)),
                      ),
                      Text(row.$2, style: Uni.num(12, weight: FontWeight.w600)),
                    ],
                  ),
                ),
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text('Total',
                        style: Uni.title(13, color: Uni.lime)),
                  ),
                  Text('$total',
                      style: Uni.num(18,
                          color: Uni.lime, weight: FontWeight.w800)),
                ],
              ),
              if (sp.isCaptain) ...[
                const SizedBox(height: 4),
                Text('Captain doubled ($base × 2)',
                    style: Uni.body(10, color: Uni.gold)),
              ],
              if (bench) ...[
                const SizedBox(height: 4),
                Text('Bench points are not counted in the GW total.',
                    style: Uni.body(10, color: Uni.faint)),
              ],
              if (!gw.isFinished) ...[
                const SizedBox(height: 8),
                Text('Points will appear after the matches.',
                    style: Uni.body(10.5, color: Uni.dim)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _retry(VoidCallback onRetry) => Center(
        child: TextButton(onPressed: onRetry, child: const Text('Retry')),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 34, color: Uni.dim),
          const SizedBox(height: 10),
          Text(text, style: Uni.body(12.5)),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';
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
    // The last gameweek that has actually been scored, or the open one when
    // nothing has finished yet.
    var fallback = gws.lastIndexWhere((g) => g.isFinished);
    if (fallback < 0) {
      final current = gws.indexWhere((g) => g.isCurrent);
      fallback = current >= 0 ? current : gws.length - 1;
    }
    // Prefer the newest live gameweek, but only once its matches have actually
    // kicked off. Opening on a live gameweek whose fixtures have not started
    // (or are all postponed) just shows an all-zero pitch, so keep showing the
    // last scored gameweek until there are minutes on the board.
    for (var i = gws.length - 1; i >= 0; i--) {
      if (!gws[i].isLive) continue;
      final stats = ref.watch(uniPlayerStatsProvider(gws[i].id)).value;
      if (stats != null && stats.values.any((s) => s.minutes > 0)) return i;
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final gwsAsync = ref.watch(uniGameweeksProvider);
    final squadAsync = ref.watch(uniSquadProvider);

    return gwsAsync.when(
      loading: () =>
          Center(child: CircularProgressIndicator(color: Uni.accent)),
      error: (e, _) => _retry(() => ref.invalidate(uniGameweeksProvider)),
      data: (gws) {
        if (gws.isEmpty) {
          return UniStub(
            icon: Icons.event_busy_rounded,
            title: s.t('No gameweeks yet'),
            message: s.t(
              'The season schedule appears here once it is published.',
            ),
          );
        }
        var index = gws.indexWhere((g) => g.id == _gwId);
        if (index < 0) index = _defaultIndex(gws);
        final gw = gws[index];

        return squadAsync.when(
          loading: () =>
              Center(child: CircularProgressIndicator(color: Uni.accent)),
          error: (e, _) => _retry(() => ref.invalidate(uniSquadProvider)),
          data: (squad) {
            if (squad == null) {
              return UniStub(
                icon: Icons.groups_rounded,
                title: s.t('No squad yet'),
                message: s.t('Pick your squad to start scoring points.'),
              );
            }
            final finished = gw.isFinished;
            final live = gw.isLive;
            final showPoints = finished || live;
            final stats = showPoints
                ? ref.watch(uniPlayerStatsProvider(gw.id)).value ??
                      const <String, UniPlayerStats>{}
                : const <String, UniPlayerStats>{};
            final summary = finished
                ? ref.watch(uniGwSummaryProvider(gw.id)).value
                : null;
            final transfers =
                ref.watch(uniTransfersProvider(squad.id)).value ??
                const <UniTransfer>[];
            final gwTransfers = transfers
                .where((t) => t.gameweekId == gw.id)
                .toList();
            final cost = gwTransfers.fold<int>(0, (s, t) => s + t.pointsHit);

            // Once every fixture in the gameweek has finished the server owns
            // the lineup: it applies auto-subs, so we show the XI that actually
            // scored — with in/out arrows — and its total. While the gameweek
            // is still being played we keep the local sum (no subs yet).
            final gwServer = showPoints
                ? ref
                      .watch(
                        uniSquadGameweekProvider((
                          squadId: squad.id,
                          gameweekId: gw.id,
                        )),
                      )
                      .value
                : null;
            final gwResult = (gwServer?.subsApplied ?? false) ? gwServer : null;
            final pitchSquad = gwResult?.squad ?? squad;

            var total = gwResult?.basePoints ?? 0;
            if (gwResult == null) {
              for (final p in squad.starters) {
                total +=
                    (stats[p.player.id]?.points ?? 0) * (p.isCaptain ? 2 : 1);
              }
            }

            return LayoutBuilder(
              builder: (context, box) {
                final pitchHeight = box.maxHeight - (finished ? 190 : 236);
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
                        showPoints: showPoints,
                        live: live,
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
                              Icon(
                                live
                                    ? Icons.bolt_rounded
                                    : Icons.hourglass_top_rounded,
                                size: 16,
                                color: live ? Uni.accent : Uni.dim,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  live
                                      ? s.t(
                                          'Points update live while the gameweek is being played.',
                                        )
                                      : s.t(
                                          'Points will appear after the matches.',
                                        ),
                                  style: Uni.body(
                                    11,
                                    color: live ? Uni.text : Uni.dim,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    UniPitch(
                      squad: pitchSquad,
                      mode: PitchMode.points,
                      stats: stats,
                      availableHeight: pitchHeight,
                      onTap: (sp) => _breakdown(gw, sp, stats[sp.player.id]),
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
    final s = AppStrings.of(context);
    final gw = gws[index];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: Uni.card(color: Uni.surface2),
      child: Row(
        children: [
          IconButton(
            tooltip: s.t('Previous gameweek'),
            onPressed: index > 0
                ? () => setState(() => _gwId = gws[index - 1].id)
                : null,
            icon: const Icon(Icons.chevron_left_rounded, size: 24),
          ),
          Expanded(
            // Tap the title to jump straight to any gameweek — including the
            // first — instead of only stepping one at a time with the arrows.
            child: PopupMenuButton<String>(
              tooltip: s.t('Choose gameweek'),
              initialValue: gw.id,
              position: PopupMenuPosition.under,
              color: Uni.surface3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Uni.line),
              ),
              onSelected: (id) => setState(() => _gwId = id),
              itemBuilder: (ctx) => [
                for (final g in gws)
                  PopupMenuItem<String>(
                    value: g.id,
                    height: 40,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${s.t('Gameweek')} ${g.number}',
                            style: Uni.body(
                              13,
                              color: g.id == gw.id ? Uni.accent : Uni.text,
                            ),
                          ),
                        ),
                        if (g.id == gw.id)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Uni.accent,
                          ),
                      ],
                    ),
                  ),
              ],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${s.t('Gameweek')} ${gw.number}',
                          style: Uni.title(15)),
                      const SizedBox(width: 3),
                      Icon(Icons.expand_more_rounded, size: 18, color: Uni.dim),
                    ],
                  ),
                  Text(
                    gw.isFinished
                        ? s.t('Finished')
                        : gw.isLive
                        ? s.t('Live')
                        : gw.isCurrent
                        ? s.t('Open window')
                        : s.t('Upcoming'),
                    style: Uni.body(9.5, color: Uni.faint),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: s.t('Next gameweek'),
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
    required bool showPoints,
    required bool live,
    required double? average,
    required int? highest,
    required int transfers,
    required int cost,
  }) {
    final s = AppStrings.of(context);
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
                    Text(
                      'GW${gw.number} ${s.t('POINTS')}',
                      style: Uni.num(8, color: Uni.faint),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      showPoints ? '$total' : '—',
                      style: Uni.num(
                        30,
                        color: showPoints ? Uni.accent : Uni.dim,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: (live ? Uni.amber : Uni.accent).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: (live ? Uni.amber : Uni.accent).withValues(
                      alpha: 0.35,
                    ),
                  ),
                ),
                child: Text(
                  live ? s.t('Live') : '${s.t('CAPTAIN')} x2',
                  style: Uni.num(7.5, color: live ? Uni.amber : Uni.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _metric(s.t('AVERAGE'), gw.isFinished ? _num(average) : '—'),
              _metric(s.t('HIGHEST'), gw.isFinished ? _num(highest) : '—'),
              _metric(s.t('TRANSFERS'), '$transfers'),
              _metric(
                s.t('COST'),
                cost > 0 ? '-$cost' : '0',
                color: cost > 0 ? Uni.warn : Uni.text,
              ),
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
            child: Text(
              value,
              style: Uni.num(
                12,
                color: color ?? Uni.text,
                weight: FontWeight.w700,
              ),
            ),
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
    final l = AppStrings.of(context);
    final rows = <(String, String)>[
      (l.t('Minutes'), '${s?.minutes ?? 0}'),
      (l.t('Goals'), '${s?.goals ?? 0}'),
      (l.t('Assists'), '${s?.assists ?? 0}'),
      (l.t('Clean sheet'), (s?.cleanSheet ?? false) ? l.t('Yes') : l.t('No')),
      (l.t('Yellow cards'), '${s?.yellowCards ?? 0}'),
      (l.t('Red cards'), '${s?.redCards ?? 0}'),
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
              if (sp.player.hasFlag) ...[
                const SizedBox(height: 6),
                UniAvailabilityLine(
                  status: sp.player.status,
                  reason: sp.player.availabilityReason,
                  returnGameweek: sp.player.returnGameweek,
                  textSize: 11,
                ),
              ],
              const SizedBox(height: 12),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.$1,
                          style: Uni.body(12, color: Uni.dim),
                        ),
                      ),
                      Text(row.$2, style: Uni.num(12, weight: FontWeight.w600)),
                    ],
                  ),
                ),
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l.t('Total'),
                      style: Uni.title(13, color: Uni.accent),
                    ),
                  ),
                  Text(
                    '$total',
                    style: Uni.num(
                      18,
                      color: Uni.accent,
                      weight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              if (sp.isCaptain) ...[
                const SizedBox(height: 4),
                Text(
                  '${l.t('Captain doubled')} ($base × 2)',
                  style: Uni.body(10, color: Uni.gold),
                ),
              ],
              if (bench) ...[
                const SizedBox(height: 4),
                Text(
                  l.t('Bench points are not counted in the GW total.'),
                  style: Uni.body(10, color: Uni.faint),
                ),
              ],
              if (!gw.isFinished) ...[
                const SizedBox(height: 8),
                Text(
                  gw.isLive
                      ? l.t(
                          'Points update live while the gameweek is being played.',
                        )
                      : l.t('Points will appear after the matches.'),
                  style: Uni.body(10.5, color: Uni.dim),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _retry(VoidCallback onRetry) => Center(
    child: TextButton(
      onPressed: onRetry,
      child: Text(AppStrings.of(context).t('Retry')),
    ),
  );
}

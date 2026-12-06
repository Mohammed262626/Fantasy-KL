import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import 'uni_pitch.dart';

/// Home > Points — last finished GW, read-only. Captain points are doubled.
class PointsTab extends ConsumerWidget {
  const PointsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final squadAsync = ref.watch(uniSquadProvider);
    final lastGw = ref.watch(uniLastFinishedGameweekProvider).value;
    final opponents = ref.watch(uniNextOpponentsProvider).value ?? const {};
    final difficulty = ref.watch(uniClubDifficultyProvider).value ?? const {};

    return squadAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: Uni.lime),
      ),
      error: (e, _) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(uniSquadProvider),
          child: const Text('Retry'),
        ),
      ),
      data: (squad) {
        if (squad == null) {
          return const Center(child: Text('No squad yet.'));
        }
        final stats = lastGw == null
            ? const <String, UniPlayerStats>{}
            : ref.watch(uniPlayerStatsProvider(lastGw.id)).value ??
                const <String, UniPlayerStats>{};
        final transfers =
            ref.watch(uniTransfersProvider(squad.id)).value ??
                const <UniTransfer>[];
        final made = lastGw == null
            ? 0
            : transfers.where((t) => t.gameweekId == lastGw.id).length;

        var total = 0;
        for (final p in squad.starters) {
          final s = stats[p.player.id];
          total += (s?.points ?? 0) * (p.isCaptain ? 2 : 1);
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: _bubble(
                      label: lastGw == null
                          ? 'GAMEWEEK POINTS'
                          : 'GW${lastGw.number} POINTS',
                      value: '$total',
                      caption: lastGw == null ? 'No results yet' : 'Double C counted',
                      color: Uni.lime,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _bubble(
                      label: 'TRANSFERS MADE',
                      value: '$made',
                      caption: lastGw == null ? '—' : 'in GW${lastGw.number}',
                      color: Uni.blue,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 18),
                children: [
                  if (lastGw == null)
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
                            const Icon(Icons.info_outline, size: 16, color: Uni.dim),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'No gameweek has finished yet — points appear here after the admin publishes results.',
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
                    opponents: opponents,
                    difficulty: difficulty,
                    stats: stats,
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
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _bubble({
    required String label,
    required String value,
    required String caption,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: Uni.card(color: Uni.surface2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Uni.num(8, color: Uni.faint)),
          const SizedBox(height: 4),
          Text(value,
              style: Uni.num(24, color: color, weight: FontWeight.w800)),
          Text(caption, style: Uni.body(9, color: Uni.dim)),
        ],
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_strings.dart';
import '../home/uni_pitch.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Another manager's squad, FPL-style: a gameweek selector, the pitch frozen at
/// that gameweek's deadline with each player's points, and the gameweek total.
///
/// Lineups are only visible for gameweeks whose deadline has passed, so this
/// shows a rival's *past* teams (plus the live gameweek's provisional points).
class RivalTeamScreen extends ConsumerStatefulWidget {
  const RivalTeamScreen({super.key, required this.squadId, this.teamName, this.rank});

  final String squadId;
  final String? teamName;

  /// The squad's overall rank in the table it was opened from, when known.
  final int? rank;

  @override
  ConsumerState<RivalTeamScreen> createState() => _RivalTeamScreenState();
}

class _RivalTeamScreenState extends ConsumerState<RivalTeamScreen> {
  String? _gwId;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final weeksAsync = ref.watch(uniSquadWeeksProvider(widget.squadId));

    return Scaffold(
      backgroundColor: Uni.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 10, 6),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      size: 21,
                      color: Uni.dim,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      widget.teamName ?? s.t('Team'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Uni.title(18),
                    ),
                  ),
                  IconButton(
                    tooltip: s.t('Refresh'),
                    onPressed: () {
                      ref.invalidate(uniSquadWeeksProvider(widget.squadId));
                      ref.invalidate(uniPlayersProvider);
                    },
                    icon: Icon(Icons.refresh_rounded, size: 20, color: Uni.dim),
                  ),
                ],
              ),
            ),
            Expanded(
              child: weeksAsync.when(
                loading: () =>
                    Center(child: CircularProgressIndicator(color: Uni.accent)),
                error: (e, _) => _message(
                  s.t('Could not load this team.'),
                  onRetry: () =>
                      ref.invalidate(uniSquadWeeksProvider(widget.squadId)),
                ),
                data: (weeks) {
                  if (weeks.isEmpty) return _empty(s);
                  var index = weeks.indexWhere((w) => w.gameweekId == _gwId);
                  if (index < 0) index = weeks.length - 1;
                  return _body(s, weeks, index, weeks[index]);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    AppStrings s,
    List<UniSquadWeek> weeks,
    int index,
    UniSquadWeek week,
  ) {
    final key = (squadId: widget.squadId, gameweekId: week.gameweekId);
    final squadAsync = ref.watch(uniRivalSquadProvider(key));
    final stats =
        ref.watch(uniPlayerStatsProvider(week.gameweekId)).value ??
        const <String, UniPlayerStats>{};
    // Once every fixture has finished the server owns the lineup: it applies
    // auto-subs and the captain→vice switch (`uni_squad_gameweek`). The frozen
    // `uni_squad_picks` do not, so showing them makes the tiles add up to less
    // than the gameweek total in the header. Use the server XI once it exists.
    final gwServer = ref.watch(uniSquadGameweekProvider(key)).value;
    final gwResult = (gwServer?.subsApplied ?? false) ? gwServer : null;

    return LayoutBuilder(
      builder: (context, box) {
        final pitchHeight = box.maxHeight - (weeks.length > 1 ? 158 : 104);
        return ListView(
          padding: const EdgeInsets.only(bottom: 18),
          children: [
            if (weeks.length > 1) _selector(weeks, index),
            _summary(s, week),
            squadAsync.when(
              loading: () => Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(
                  child: CircularProgressIndicator(color: Uni.accent),
                ),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(uniRivalSquadProvider(key)),
                    child: Text(s.t('Retry')),
                  ),
                ),
              ),
              data: (squad) {
                final pitchSquad = gwResult?.squad ?? squad;
                if (pitchSquad == null) {
                  return _message(s.t('No lineup recorded for this gameweek.'));
                }
                return UniPitch(
                  squad: pitchSquad,
                  mode: PitchMode.points,
                  stats: stats,
                  availableHeight: pitchHeight,
                  onTap: (sp) => _breakdown(s, week, sp, stats[sp.player.id]),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _selector(List<UniSquadWeek> weeks, int index) {
    return SizedBox(
      height: 60,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: weeks.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final w = weeks[i];
          final active = i == index;
          return GestureDetector(
            onTap: () => setState(() => _gwId = w.gameweekId),
            child: Container(
              width: 66,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: active
                    ? Uni.accent.withValues(alpha: 0.12)
                    : Uni.surface2,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: active ? Uni.accent : Uni.line),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'GW${w.number}',
                    style: Uni.num(
                      11,
                      color: active ? Uni.accent : Uni.text,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text('${w.totalPoints}', style: Uni.num(10, color: Uni.dim)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _summary(AppStrings s, UniSquadWeek week) {
    final accent = week.isFinal ? Uni.accent : Uni.amber;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: Uni.card(color: Uni.surface2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GW${week.number} ${s.t('POINTS')}',
                  style: Uni.num(8, color: Uni.faint),
                ),
                const SizedBox(height: 2),
                Text(
                  '${week.totalPoints}',
                  style: Uni.num(
                    28,
                    color: Uni.accent,
                    weight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (widget.rank != null) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(s.t('Rank'), style: Uni.num(8, color: Uni.faint)),
                const SizedBox(height: 2),
                Text(
                  '#${widget.rank}',
                  style: Uni.num(16, weight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(width: 12),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Text(
              week.isFinal ? s.t('Final') : s.t('Live'),
              style: Uni.num(7.5, color: accent),
            ),
          ),
        ],
      ),
    );
  }

  /// Read-only breakdown of one player's gameweek: nothing here is editable.
  Future<void> _breakdown(
    AppStrings s,
    UniSquadWeek week,
    UniSquadPlayer sp,
    UniPlayerStats? stats,
  ) async {
    final bench = !sp.isStarter;
    final rows = <(String, String)>[
      (s.t('Minutes'), '${stats?.minutes ?? 0}'),
      (s.t('Goals'), '${stats?.goals ?? 0}'),
      (s.t('Assists'), '${stats?.assists ?? 0}'),
      (
        s.t('Clean sheet'),
        (stats?.cleanSheet ?? false) ? s.t('Yes') : s.t('No'),
      ),
      (s.t('Yellow cards'), '${stats?.yellowCards ?? 0}'),
      (s.t('Red cards'), '${stats?.redCards ?? 0}'),
    ];
    final base = stats?.points ?? 0;
    final total = base * (sp.isCaptain ? 2 : 1);

    await showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: sp.player.name,
        subtitle:
            '${sp.player.position} · ${sp.player.club?.name ?? ''}'
            ' · GW${week.number}${bench ? ' · ${s.t('Bench')}' : ''}',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sp.player.hasFlag) ...[
              UniAvailabilityLine(
                status: sp.player.status,
                reason: sp.player.availabilityReason,
                returnGameweek: sp.player.returnGameweek,
                textSize: 11,
              ),
              const SizedBox(height: 12),
            ],
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(row.$1, style: Uni.body(12, color: Uni.dim)),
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
                    s.t('Total'),
                    style: Uni.title(13, color: Uni.accent),
                  ),
                ),
                Text(
                  '$total',
                  style: Uni.num(18, color: Uni.accent, weight: FontWeight.w800),
                ),
              ],
            ),
            if (sp.isCaptain) ...[
              const SizedBox(height: 4),
              Text(
                '${s.t('Captain doubled')} ($base × 2)',
                style: Uni.body(10, color: Uni.gold),
              ),
            ],
            if (bench) ...[
              const SizedBox(height: 4),
              Text(
                s.t('Bench points are not counted in the GW total.'),
                style: Uni.body(10, color: Uni.faint),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.t('Close')),
          ),
        ],
      ),
    );
  }

  Widget _empty(AppStrings s) {
    return _message(
      s.t('No lineups recorded yet'),
      hint: s.t("A team's lineups appear here after its first deadline."),
    );
  }

  Widget _message(String text, {String? hint, VoidCallback? onRetry}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.groups_rounded, size: 34, color: Uni.dim),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Uni.body(12.5, color: Uni.dim),
            ),
            if (hint != null) ...[
              const SizedBox(height: 6),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: Uni.body(11, color: Uni.faint),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onRetry,
                child: Text(AppStrings.of(context).t('Retry')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

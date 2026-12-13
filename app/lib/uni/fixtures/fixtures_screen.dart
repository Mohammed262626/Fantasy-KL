import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'match_common.dart';
import 'match_sheet.dart';

/// Screen 6 — gameweek arrows + deadline + matches grouped by date.
///
/// Tapping a match opens the points breakdown sheet (goals, assists, cards…),
/// which in turn links to the full Match Details screen.
class FixturesScreen extends ConsumerStatefulWidget {
  const FixturesScreen({super.key});

  @override
  ConsumerState<FixturesScreen> createState() => _FixturesScreenState();
}

class _FixturesScreenState extends ConsumerState<FixturesScreen> {
  String? _gwId; // null = current gameweek

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];
    final current = ref.watch(uniCurrentGameweekProvider).value;

    if (gws.isEmpty) {
      return UniPage(
        title: s.t('Fixtures'),
        subtitle: s.t('Matches by gameweek'),
        child: UniStub(
          icon: Icons.calendar_month_outlined,
          title: s.t('No fixtures yet'),
          message: s.t('The admin has not published a gameweek schedule.'),
        ),
      );
    }

    final selected =
        gws.where((g) => g.id == _gwId).firstOrNull ?? current ?? gws.first;
    final fixturesAsync = ref.watch(uniFixturesProvider(selected.id));
    final fixtures = fixturesAsync.value ?? const <UniFixture>[];

    return UniPage(
      title: s.t('Fixtures'),
      subtitle: '${s.t('Gameweek')} ${selected.number}',
      actions: [
        IconButton(
          tooltip: s.t('Refresh'),
          onPressed: () => ref.invalidate(uniFixturesProvider(selected.id)),
          icon: Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
        ),
      ],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: _picker(gws, selected, fixtures),
          ),
          Expanded(
            child: fixturesAsync.when(
              loading: () => Center(
                child: CircularProgressIndicator(color: Uni.accent),
              ),
              error: (e, _) => Center(
                child: TextButton(
                  onPressed: () =>
                      ref.invalidate(uniFixturesProvider(selected.id)),
                  child: Text(s.t('Retry')),
                ),
              ),
              data: (fixtures) {
                if (fixtures.isEmpty) {
                  return Center(
                    child: Text(
                      '${s.t('No matches for gameweek')} ${selected.number}.',
                      style: Uni.body(12, color: Uni.dim),
                    ),
                  );
                }
                final groups = <DateTime, List<UniFixture>>{};
                for (final f in fixtures) {
                  final d = f.kickoffAt;
                  final key = DateTime(d.year, d.month, d.day);
                  groups.putIfAbsent(key, () => []).add(f);
                }
                final days = groups.keys.toList()..sort();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
                  children: [
                    for (final day in days) ...[
                      _dayGroup(day, groups[day]!),
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayGroup(DateTime day, List<UniFixture> matches) {
    return Container(
      decoration: Uni.card(),
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
      child: Column(
        children: [
          Text(matchDayFull(day), style: Uni.title(15, color: Uni.accent)),
          const SizedBox(height: 6),
          Divider(color: Uni.line, height: 1),
          for (final f in matches)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: _matchRow(f),
            ),
        ],
      ),
    );
  }

  Widget _picker(
    List<UniGameweek> gws,
    UniGameweek selected,
    List<UniFixture> fixtures,
  ) {
    final idx = gws.indexWhere((g) => g.id == selected.id);
    final hasPrev = idx > 0;
    final hasNext = idx >= 0 && idx < gws.length - 1;

    return Row(
      children: [
        _arrow(
          Icons.chevron_left_rounded,
          hasPrev,
          () => setState(() => _gwId = gws[idx - 1].id),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: [
              Text(
                '${_t('Deadline')}: ${matchKickoffLabel(selected.deadline)}',
                style: Uni.title(13.5),
              ),
              if (fixtures.isNotEmpty)
                Text(
                  _rangeLabel(fixtures),
                  style: Uni.body(10.5, color: Uni.dim),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _arrow(
          Icons.chevron_right_rounded,
          hasNext,
          () => setState(() => _gwId = gws[idx + 1].id),
        ),
      ],
    );
  }

  Widget _arrow(IconData icon, bool enabled, VoidCallback onTap) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 42,
        height: 48,
        alignment: Alignment.center,
        decoration: Uni.card(
          color: Uni.surface2,
          radius: BorderRadius.circular(11),
          border: enabled ? Uni.line : Uni.line.withValues(alpha: 0.4),
        ),
        child: Icon(icon, size: 22, color: enabled ? Uni.accent : Uni.faint),
      ),
    );
  }

  Widget _matchRow(UniFixture f) {
    return InkWell(
      onTap: () {
        // The sheet and the details page read a cached timeline; drop it so a
        // result published since the last visit is what the user sees.
        ref.invalidate(uniMatchEventsProvider(f.id));
        ref.invalidate(uniFixtureProvider(f.id));
        showMatchSheet(context, f);
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
        child: Row(
          children: [
            Expanded(
              child: _side(f.homeClub, fallback: f.homeClubId, end: false),
            ),
            const SizedBox(width: 6),
            MatchScorePill(fixture: f),
            const SizedBox(width: 6),
            Expanded(
              child: _side(f.awayClub, fallback: f.awayClubId, end: true),
            ),
          ],
        ),
      ),
    );
  }

  /// One side of a match row: the club name on the outside, the shirt closest
  /// to the centre score pill (matching the reference layout).
  Widget _side(UniClub? club, {required String fallback, required bool end}) {
    final shirt = matchShirt(club);
    return Row(
      mainAxisAlignment: end ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (!end) ...[
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  club?.name ?? fallback,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Uni.title(11),
                ),
                Text(club?.shortName ?? '',
                    style: Uni.num(8, color: Uni.faint)),
              ],
            ),
          ),
          const SizedBox(width: 6),
          shirt,
        ] else ...[
          shirt,
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  club?.name ?? fallback,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: Uni.title(11),
                ),
                Text(club?.shortName ?? '',
                    style: Uni.num(8, color: Uni.faint)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// "Sat 12 Dec – Mon 14 Dec"
  static String _rangeLabel(List<UniFixture> fixtures) {
    final dates = fixtures.map((f) => f.kickoffAt).toList()..sort();
    final a = matchDateLabel(dates.first);
    final b = matchDateLabel(dates.last);
    return a == b ? a : '$a – $b';
  }

  String _t(String key) => AppStrings.of(context).t(key);
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'match_common.dart';

/// Open the points-breakdown sheet for one fixture.
Future<void> showMatchSheet(BuildContext context, UniFixture fixture) {
  return showUniSheet<void>(
    context: context,
    builder: (_) => MatchSheet(fixture: fixture),
  );
}

/// The breakdown shown when a fixture is tapped: the score, then each scoring
/// category split by team with its points badge. Only categories this game
/// records are shown; a category with no entries is hidden.
class MatchSheet extends ConsumerWidget {
  const MatchSheet({super.key, required this.fixture});

  final UniFixture fixture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final eventsAsync = ref.watch(uniMatchEventsProvider(fixture.id));

    return UniSheetFrame(
      title: matchKickoffLabel(fixture.kickoffAt),
      content: eventsAsync.when(
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            s.t('Could not load this match.'),
            textAlign: TextAlign.center,
            style: Uni.body(12, color: Uni.dim),
          ),
        ),
        data: (events) => _body(context, s, events),
      ),
      actions: [
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop();
            context.push('/match/${fixture.id}');
          },
          child: Text(s.t('Match Details')),
        ),
      ],
    );
  }

  Widget _body(BuildContext context, AppStrings s, List<UniMatchEvent> events) {
    final home = fixture.homeClubId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _teamsRow(),
        const SizedBox(height: 14),
        if (events.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text(
              s.t('No events yet.'),
              textAlign: TextAlign.center,
              style: Uni.body(12, color: Uni.dim),
            ),
          )
        else
          for (final cat in _categories(events, home, s)) cat,
      ],
    );
  }

  Widget _teamsRow() {
    return Row(
      children: [
        Expanded(
          child: Text(
            fixture.homeClub?.name ?? '',
            textAlign: TextAlign.center,
            style: Uni.title(13),
          ),
        ),
        matchShirt(fixture.homeClub, width: 30),
        const SizedBox(width: 10),
        MatchScorePill(fixture: fixture),
        const SizedBox(width: 10),
        matchShirt(fixture.awayClub, width: 30),
        Expanded(
          child: Text(
            fixture.awayClub?.name ?? '',
            textAlign: TextAlign.center,
            style: Uni.title(13),
          ),
        ),
      ],
    );
  }

  /// Build the visible categories, in a fixed scoring-first order.
  List<Widget> _categories(
    List<UniMatchEvent> events,
    String home,
    AppStrings s,
  ) {
    final widgets = <Widget>[];

    void addCat(
      String label,
      List<UniMatchEvent> evs,
      (String, int?) Function(UniMatchEvent) row,
    ) {
      final left = <(String, int?)>[];
      final right = <(String, int?)>[];
      for (final e in evs) {
        (e.clubId == home ? left : right).add(row(e));
      }
      if (left.isEmpty && right.isEmpty) return;
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: MatchCategoryBar(label: label),
        ),
      );
      final rows = left.length > right.length ? left.length : right.length;
      for (var i = 0; i < rows; i++) {
        widgets.add(
          _breakdownRow(
            i < left.length ? left[i] : null,
            i < right.length ? right[i] : null,
          ),
        );
      }
    }

    // Goals (+6 GK/DEF, +5 MID, +4 FWD)
    addCat(
      s.t('Goals'),
      events.where((e) => e.isGoal).toList(),
      (e) => (e.player?.name ?? '', _goalPoints(e)),
    );

    // Assists (+3)
    addCat(
      s.t('Assists'),
      events.where((e) => e.assistPlayerId != null).toList(),
      (e) => (e.assist?.name ?? '', 3),
    );

    // Own goals (team score only, no player points)
    addCat(
      s.t('Own goals'),
      events.where((e) => e.isOwnGoal).toList(),
      (e) => (e.player?.name ?? '', null),
    );

    // Yellow cards (−1)
    addCat(
      s.t('Yellow cards'),
      events.where((e) => e.kind == 'yellow').toList(),
      (e) => (e.player?.name ?? '', -1),
    );

    // Red cards, including a second yellow (−3)
    addCat(
      s.t('Red cards'),
      events.where((e) => e.isSentOff).toList(),
      (e) => (e.player?.name ?? '', -3),
    );

    // Facts: penalties and saves carry no points in this game
    addCat(
      s.t('Penalties'),
      events.where((e) => e.kind == 'penmiss' || e.kind == 'pensave').toList(),
      (e) => (e.player?.name ?? '', null),
    );

    addCat(
      s.t('Man of the match'),
      events.where((e) => e.kind == 'mom').toList(),
      (e) => (e.player?.name ?? '', null),
    );

    return widgets;
  }

  int _goalPoints(UniMatchEvent e) => switch (e.player?.position) {
    'GK' || 'DEF' => 6,
    'MID' => 5,
    _ => 4,
  };

  Widget _breakdownRow((String, int?)? left, (String, int?)? right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: left == null
                ? const SizedBox.shrink()
                : _entry(left.$1, left.$2, false),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: right == null
                ? const SizedBox.shrink()
                : _entry(right.$1, right.$2, true),
          ),
        ],
      ),
    );
  }

  Widget _entry(String name, int? points, bool end) {
    return Row(
      mainAxisAlignment: end ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        MatchPointsBadge(points: points),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: end ? TextAlign.right : TextAlign.left,
            style: Uni.body(12.5),
          ),
        ),
      ],
    );
  }
}

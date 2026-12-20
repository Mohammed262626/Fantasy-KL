import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import 'match_common.dart';
import 'match_pitch.dart';
import 'match_prediction_card.dart';

/// Match Details — the full match page reached from the fixtures list.
///
/// A fixed header carries the score (with the half-time line and the scorers),
/// then three tabs: [Facts] (the event timeline + date, venue, referee),
/// [Line-ups] (both XIs on a pitch plus the benches) and [Stats] (a team
/// comparison built from the recorded events).
class MatchDetailsScreen extends ConsumerWidget {
  const MatchDetailsScreen({super.key, required this.fixtureId});

  final String fixtureId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final fixtureAsync = ref.watch(uniFixtureProvider(fixtureId));

    return Scaffold(
      backgroundColor: Uni.bg,
      appBar: AppBar(
        backgroundColor: Uni.bg,
        foregroundColor: Uni.text,
        elevation: 0,
        title: Text(s.t('Match Details'), style: Uni.title(17)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
            tooltip: s.t('Refresh'),
            onPressed: () {
              ref.invalidate(uniFixtureProvider(fixtureId));
              ref.invalidate(uniMatchStateProvider(fixtureId));
              ref.invalidate(uniMatchLineupsProvider(fixtureId));
              ref.invalidate(uniMatchEventsProvider(fixtureId));
              ref.invalidate(uniMatchPredictionProvider(fixtureId));
            },
          ),
        ],
      ),
      body: fixtureAsync.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: Uni.accent)),
        error: (e, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(uniFixtureProvider(fixtureId)),
            child: Text(s.t('Retry')),
          ),
        ),
        data: (fixture) => fixture == null
            ? Center(
                child: Text(
                  s.t('Could not load this match.'),
                  style: Uni.body(12, color: Uni.dim),
                ),
              )
            : _Loaded(fixture: fixture),
      ),
    );
  }
}

class _Loaded extends ConsumerWidget {
  const _Loaded({required this.fixture});

  final UniFixture fixture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final events =
        ref.watch(uniMatchEventsProvider(fixture.id)).value ??
        const <UniMatchEvent>[];
    final lineups =
        ref.watch(uniMatchLineupsProvider(fixture.id)).value ??
        const <UniMatchLineup>[];
    final state = ref.watch(uniMatchStateProvider(fixture.id)).value;

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          _Header(fixture: fixture, events: events, state: state),
          TabBar(
            labelColor: Uni.accent,
            unselectedLabelColor: Uni.dim,
            indicatorColor: Uni.accent,
            labelStyle: Uni.title(13),
            unselectedLabelStyle: Uni.body(13),
            tabs: [
              Tab(text: s.t('Facts')),
              Tab(text: s.t('Line-ups')),
              Tab(text: s.t('Stats')),
            ],
          ),
          Divider(color: Uni.line, height: 1),
          Expanded(
            child: TabBarView(
              children: [
                _FactsTab(fixture: fixture, events: events),
                _LineupsTab(fixture: fixture, lineups: lineups, events: events),
                _StatsTab(fixture: fixture, events: events),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- header

class _Header extends StatelessWidget {
  const _Header({required this.fixture, required this.events, this.state});

  final UniFixture fixture;
  final List<UniMatchEvent> events;
  final UniMatchState? state;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final goals = _goals(events);
    final htHome = _credit(events.where((e) => e.period == 1).toList(), 'home');
    final htAway = _credit(events.where((e) => e.period == 1).toList(), 'away');
    final showHt =
        fixture.status == 'played' ||
        state?.phase == 'half' ||
        state?.phase == 'second' ||
        state?.phase == 'full' ||
        events.any((e) => e.period == 2);

    final statusLabel = (state?.finished ?? false) || fixture.status == 'played'
        ? s.t('Full Time')
        : fixture.status == 'live'
        ? s.t('Live')
        : state?.started == true
        ? '${state!.clock}′'
        : s.t('Kick-off');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _club(fixture.homeClub, fixture.homeClubId)),
              Column(
                children: [
                  if (showHt)
                    Text(
                      '${s.t('HT')}: $htHome-$htAway',
                      style: Uni.body(11.5, color: Uni.dim),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    '${fixture.homeGoals ?? 0} — ${fixture.awayGoals ?? 0}',
                    style: Uni.num(34, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(statusLabel, style: Uni.body(11.5, color: Uni.dim)),
                ],
              ),
              Expanded(child: _club(fixture.awayClub, fixture.awayClubId)),
            ],
          ),
          if (goals.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final g in goals)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.sports_soccer_rounded, size: 13, color: Uni.dim),
                    const SizedBox(width: 6),
                    Text('${g.$1} ${g.$2}′', style: Uni.body(12)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _club(UniClub? club, String fallback) => Column(
    children: [
      matchShirt(club, width: 46),
      const SizedBox(height: 6),
      Text(
        club?.name ?? fallback,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: Uni.title(12),
      ),
    ],
  );

  /// Every goal, in order, as (scorer, minute).
  List<(String, int)> _goals(List<UniMatchEvent> events) => events
      .where((e) => e.isGoal)
      .map((e) => (e.player?.name ?? '', e.minute))
      .toList();

  int _credit(List<UniMatchEvent> events, String side) {
    final home = fixture.homeClubId;
    var n = 0;
    for (final e in events) {
      if (e.kind == 'goal') {
        if ((side == 'home') == (e.clubId == home)) n++;
      } else if (e.kind == 'owngoal') {
        // own goal credits the other team
        if ((side == 'home') != (e.clubId == home)) n++;
      }
    }
    return n;
  }
}

// -------------------------------------------------------------------- facts

class _FactsTab extends StatelessWidget {
  const _FactsTab({required this.fixture, required this.events});

  final UniFixture fixture;
  final List<UniMatchEvent> events;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final home = fixture.homeClubId;
    final sorted = [...events]..sort((a, b) => a.minute.compareTo(b.minute));

    // running score for goal tags
    var h = 0;
    var a = 0;
    final tags = <String, String>{};
    for (final e in sorted) {
      if (e.kind == 'goal') {
        if (e.clubId == home) {
          h++;
        } else {
          a++;
        }
        tags[e.id] = '($h - $a)';
      } else if (e.kind == 'owngoal') {
        if (e.clubId == home) {
          a++;
        } else {
          h++;
        }
        tags[e.id] = '($h - $a)';
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
      children: [
        const SizedBox(height: 10),
        MatchPredictionCard(fixture: fixture),
        const SizedBox(height: 8),
        MatchSectionTitle(label: s.t('Events')),
        if (sorted.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              s.t('No events yet.'),
              textAlign: TextAlign.center,
              style: Uni.body(12, color: Uni.dim),
            ),
          )
        else
          for (final e in sorted)
            _TimelineRow(event: e, home: e.clubId == home, tag: tags[e.id]),
        const SizedBox(height: 8),
        Container(
          decoration: Uni.card(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          child: Column(
            children: [
              MatchSectionTitle(label: s.t('Match Details')),
              _infoRow(s.t('Match date'), matchKickoffLabel(fixture.kickoffAt)),
              _infoRow(
                s.t('Stadium'),
                fixture.venue.isEmpty ? '—' : fixture.venue,
              ),
              _infoRow(
                s.t('Referee'),
                (fixture.referee ?? '').isEmpty ? '—' : fixture.referee!,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: Uni.body(12.5, color: Uni.dim)),
        ),
        Expanded(child: Text(value, style: Uni.body(12.5))),
      ],
    ),
  );
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.event, required this.home, this.tag});

  final UniMatchEvent event;
  final bool home;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final minute = Text(event.clockLabel, style: Uni.num(12, color: Uni.dim));
    final content = _content(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: home
                ? Row(children: [minute, const SizedBox(width: 10), content])
                : const SizedBox.shrink(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: home
                ? const SizedBox.shrink()
                : Row(
                    children: [
                      const Spacer(),
                      content,
                      const SizedBox(width: 10),
                      minute,
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    if (event.isSub) {
      final inName = event.subIn?.name ?? '';
      final outName = event.player?.name ?? '';
      final inRow = Row(
        mainAxisSize: MainAxisSize.min,
        children: home
            ? [
                _subChip(true),
                const SizedBox(width: 5),
                _name(inName, Uni.green),
              ]
            : [
                _name(inName, Uni.green),
                const SizedBox(width: 5),
                _subChip(true),
              ],
      );
      final outRow = Row(
        mainAxisSize: MainAxisSize.min,
        children: home
            ? [
                _subChip(false),
                const SizedBox(width: 5),
                _name(outName, Uni.red),
              ]
            : [
                _name(outName, Uni.red),
                const SizedBox(width: 5),
                _subChip(false),
              ],
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: home
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [inRow, const SizedBox(height: 2), outRow],
      );
    }

    final name = _name(event.player?.name ?? '', Uni.text);
    final icon = MatchEventIcon(kind: event.kind);
    final tagWidget = tag == null
        ? null
        : Text(tag!, style: Uni.body(11.5, color: Uni.dim));

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: home
          ? [
              icon,
              const SizedBox(width: 6),
              name,
              if (tagWidget != null) ...[const SizedBox(width: 5), tagWidget],
            ]
          : [
              name,
              if (tagWidget != null) ...[const SizedBox(width: 5), tagWidget],
              const SizedBox(width: 6),
              icon,
            ],
    );
  }

  Widget _name(String name, Color color) => Text(
    name,
    style: Uni.body(12.5, color: color, weight: FontWeight.w600),
  );

  Widget _subChip(bool on) => Container(
    width: 17,
    height: 17,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? Uni.green : Uni.red,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Icon(
      on ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded,
      size: 11,
      color: Colors.white,
    ),
  );
}

// ----------------------------------------------------------------- line-ups

class _LineupsTab extends StatelessWidget {
  const _LineupsTab({
    required this.fixture,
    required this.lineups,
    required this.events,
  });

  final UniFixture fixture;
  final List<UniMatchLineup> lineups;
  final List<UniMatchEvent> events;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (lineups.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            s.t('No line-ups published yet.'),
            textAlign: TextAlign.center,
            style: Uni.body(12.5, color: Uni.dim),
          ),
        ),
      );
    }

    final home = lineups
        .where((l) => l.clubId == fixture.homeClubId && l.isStarter)
        .toList();
    final away = lineups
        .where((l) => l.clubId == fixture.awayClubId && l.isStarter)
        .toList();
    final homeBench = _bench(fixture.homeClubId);
    final awayBench = _bench(fixture.awayClubId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 22),
      children: [
        UniMatchHomePitch(
          homeName: fixture.homeClub?.name ?? '',
          awayName: fixture.awayClub?.name ?? '',
          homeShort: fixture.homeClub?.shortName ?? '',
          awayShort: fixture.awayClub?.shortName ?? '',
          homeStarters: home,
          awayStarters: away,
          events: events,
        ),
        const SizedBox(height: 12),
        if (homeBench.isNotEmpty || awayBench.isNotEmpty) ...[
          Container(
            decoration: Uni.card(),
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Column(
              children: [
                MatchSectionTitle(label: s.t('Substitutes')),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _benchList(homeBench)),
                    const SizedBox(width: 10),
                    Expanded(child: _benchList(awayBench)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<UniMatchLineup> _bench(String clubId) {
    final list = lineups
        .where((l) => l.clubId == clubId && !l.isStarter)
        .toList();
    list.sort((a, b) => (a.benchOrder ?? 0).compareTo(b.benchOrder ?? 0));
    return list;
  }

  Widget _benchList(List<UniMatchLineup> bench) =>
      Column(children: [for (final l in bench) _benchRow(l)]);

  Widget _benchRow(UniMatchLineup l) {
    final played = events.where((e) => e.playerId == l.playerId);
    final cameOn = events.any((e) => e.isSub && e.subInPlayerId == l.playerId);
    final goals = played.where((e) => e.isGoal).length;
    final yellow = played.where((e) => e.kind == 'yellow').length;
    final red = played.where((e) => e.isSentOff).length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          if (cameOn)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 12,
                color: Uni.green,
              ),
            ),
          if (goals > 0)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Icon(
                Icons.sports_soccer_rounded,
                size: 12,
                color: Uni.text,
              ),
            ),
          if (yellow > 0)
            const Padding(
              padding: EdgeInsetsDirectional.only(end: 4),
              child: MatchCardIcon(kind: 'yellow', size: 11),
            ),
          if (red > 0)
            const Padding(
              padding: EdgeInsetsDirectional.only(end: 4),
              child: MatchCardIcon(kind: 'red', size: 11),
            ),
          Flexible(
            child: Text(
              l.player?.name ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Uni.body(12),
            ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- stats

class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.fixture, required this.events});

  final UniFixture fixture;
  final List<UniMatchEvent> events;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final home = _counts(fixture.homeClubId, fixture.awayClubId);
    final away = _counts(fixture.awayClubId, fixture.homeClubId);

    final rows = <Widget>[];
    for (final label in home.keys) {
      final hv = home[label]!;
      final av = away[label]!;
      if (hv == 0 && av == 0) continue;
      rows.add(_bar(s.t(label), hv, av));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
      children: [
        MatchSectionTitle(label: s.t('Team comparison')),
        Row(
          children: [
            Expanded(
              child: Text(
                fixture.homeClub?.shortName ?? '',
                style: Uni.title(12, color: Uni.accent),
              ),
            ),
            Expanded(
              child: Text(
                fixture.awayClub?.shortName ?? '',
                textAlign: TextAlign.right,
                style: Uni.title(12, color: Uni.blue),
              ),
            ),
          ],
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              s.t('No stats recorded yet.'),
              textAlign: TextAlign.center,
              style: Uni.body(12, color: Uni.dim),
            ),
          )
        else
          ...rows,
      ],
    );
  }

  Map<String, int> _counts(String club, String other) {
    int kind(String k) =>
        events.where((e) => e.kind == k && e.clubId == club).length;
    final goals = events
        .where(
          (e) =>
              (e.kind == 'goal' && e.clubId == club) ||
              (e.kind == 'owngoal' && e.clubId == other),
        )
        .length;
    return {
      'Goals': goals,
      'Own goals': kind('owngoal'),
      'Assists': events
          .where((e) => e.assistPlayerId != null && e.clubId == club)
          .length,
      'Yellow cards': kind('yellow'),
      'Red cards': kind('red') + kind('yellow2'),
      'Substitutions': kind('sub'),
      'Saves': kind('save'),
      'Penalties': kind('penmiss') + kind('pensave'),
      'Man of the match': kind('mom'),
    };
  }

  Widget _bar(String label, int h, int a) {
    final total = h + a;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        children: [
          Row(
            children: [
              Text('$h', style: Uni.num(12.5, color: Uni.accent)),
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Uni.body(11.5, color: Uni.dim),
                ),
              ),
              Text('$a', style: Uni.num(12.5, color: Uni.blue)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 6,
              child: Row(
                children: [
                  Expanded(
                    flex: total == 0 ? 1 : h,
                    child: Container(color: Uni.accent),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    flex: total == 0 ? 1 : a,
                    child: Container(color: Uni.blue.withValues(alpha: 0.85)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

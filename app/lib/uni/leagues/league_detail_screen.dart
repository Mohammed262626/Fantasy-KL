import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../../l10n/app_strings.dart';

/// League standings: rank, team, GW points, total points.
class LeagueDetailScreen extends ConsumerWidget {
  const LeagueDetailScreen({super.key, required this.leagueId});

  final String leagueId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final leagues = ref.watch(uniLeaguesProvider).value ?? const <UniLeague>[];
    final league = leagues.where((l) => l.id == leagueId).firstOrNull;
    final standingsAsync = ref.watch(uniLeagueStandingsProvider(leagueId));
    final squad = ref.watch(uniSquadProvider).value;
    final memberships = ref.watch(uniMembershipsProvider).value ?? const [];
    final member = memberships.any((m) => m.leagueId == leagueId);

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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          league?.name ?? s.t('League'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.title(18),
                        ),
                        Text(
                          league == null
                              ? ''
                              : '${league.isPrivate ? s.t('Private') : s.t('Public')} · ${s.t('code')} ${league.code}',
                          style: Uni.body(10, color: Uni.dim),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: s.t('Refresh'),
                    onPressed: () {
                      ref.invalidate(uniLeagueStandingsProvider(leagueId));
                      ref.invalidate(uniLeaguesProvider);
                      ref.invalidate(uniMembershipsProvider);
                    },
                    icon: Icon(Icons.refresh_rounded, size: 20, color: Uni.dim),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: Uni.accent,
                backgroundColor: Uni.surface,
                onRefresh: () async {
                  ref.invalidate(uniLeagueStandingsProvider(leagueId));
                  await ref.read(uniLeagueStandingsProvider(leagueId).future);
                },
                child: standingsAsync.when(
                  loading: () => ListView(
                    children: [
                      SizedBox(height: 180),
                      Center(
                        child: CircularProgressIndicator(color: Uni.accent),
                      ),
                    ],
                  ),
                  error: (e, _) => ListView(
                    children: [
                      const SizedBox(height: 140),
                      Center(
                        child: TextButton(
                          onPressed: () => ref.invalidate(
                            uniLeagueStandingsProvider(leagueId),
                          ),
                          child: Text(s.t('Retry')),
                        ),
                      ),
                    ],
                  ),
                  data: (rows) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    children: [
                      if (!member)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Uni.amber.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Uni.amber.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 15,
                                color: Uni.amber,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  s.t('You are not in this league.'),
                                  style: Uni.body(11, color: Uni.amber),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (rows.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: Uni.card(),
                          child: Text(
                            s.t('No teams in this league yet.'),
                            style: Uni.body(12, color: Uni.dim),
                          ),
                        )
                      else
                        Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: Uni.card(),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Uni.surface2,
                                  border: Border(
                                    bottom: BorderSide(color: Uni.line),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 34,
                                      child: Text(
                                        s.t('Rank'),
                                        style: Uni.body(9.5, color: Uni.dim),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        s.t('Team'),
                                        style: Uni.body(9.5, color: Uni.dim),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 38,
                                      child: Text(
                                        s.t('GW'),
                                        textAlign: TextAlign.center,
                                        style: Uni.body(9.5, color: Uni.dim),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 54,
                                      child: Text(
                                        s.t('Total'),
                                        textAlign: TextAlign.center,
                                        style: Uni.body(9.5, color: Uni.accent),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              for (var i = 0; i < rows.length; i++)
                                _row(context, rows[i], rows[i].squadId == squad?.id),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, UniStanding r, bool me) {
    final top = r.rank <= 3;
    return GestureDetector(
      onTap: () => context.pushNamed(
        'rival-team',
        pathParameters: {'squadId': r.squadId},
        queryParameters: {'name': r.teamName, 'rank': '${r.rank}'},
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: me ? Uni.accent.withValues(alpha: 0.14) : Uni.surface,
          border: BorderDirectional(
            bottom: BorderSide(color: Uni.line),
            start: me
                ? BorderSide(color: Uni.accent, width: 3)
                : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                '${r.rank}',
                style: Uni.num(
                  12.5,
                  color: top ? Uni.accent : (me ? Uni.accent : Uni.text),
                  weight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              child: Text(
                r.teamName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Uni.title(12, color: me ? Uni.accent : Uni.text),
              ),
            ),
            SizedBox(
              width: 38,
              child: Text(
                '${r.gwPoints}',
                textAlign: TextAlign.center,
                style: Uni.num(11, color: Uni.dim),
              ),
            ),
            SizedBox(
              width: 54,
              child: Text(
                '${r.totalPoints}',
                textAlign: TextAlign.center,
                style: Uni.num(
                  12.5,
                  color: me ? Uni.accent : Uni.text,
                  weight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

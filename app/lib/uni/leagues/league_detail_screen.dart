import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

/// League standings: rank, team, GW points, total points.
class LeagueDetailScreen extends ConsumerWidget {
  const LeagueDetailScreen({super.key, required this.leagueId});

  final String leagueId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                    icon: const Icon(Icons.arrow_back_rounded,
                        size: 21, color: Uni.dim),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(league?.name ?? 'League',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Uni.title(18)),
                        Text(
                          league == null
                              ? ''
                              : '${league.isPrivate ? 'Private' : 'Public'} · code ${league.code}',
                          style: Uni.body(10, color: Uni.dim),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: () {
                      ref.invalidate(uniLeagueStandingsProvider(leagueId));
                      ref.invalidate(uniLeaguesProvider);
                      ref.invalidate(uniMembershipsProvider);
                    },
                    icon: const Icon(Icons.refresh_rounded,
                        size: 20, color: Uni.dim),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: Uni.lime,
                backgroundColor: Uni.surface,
                onRefresh: () async {
                  ref.invalidate(uniLeagueStandingsProvider(leagueId));
                  await ref.read(uniLeagueStandingsProvider(leagueId).future);
                },
                child: standingsAsync.when(
                  loading: () => ListView(
                    children: const [
                      SizedBox(height: 180),
                      Center(
                          child: CircularProgressIndicator(color: Uni.lime)),
                    ],
                  ),
                  error: (e, _) => ListView(
                    children: [
                      const SizedBox(height: 140),
                      Center(
                        child: TextButton(
                          onPressed: () => ref.invalidate(
                              uniLeagueStandingsProvider(leagueId)),
                          child: const Text('Retry'),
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
                            border:
                                Border.all(color: Uni.amber.withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline,
                                  size: 15, color: Uni.amber),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text('You are not in this league.',
                                    style: Uni.body(11, color: Uni.amber)),
                              ),
                            ],
                          ),
                        ),
                      if (rows.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: Uni.card(),
                          child: Text('No teams in this league yet.',
                              style: Uni.body(12, color: Uni.dim)),
                        )
                      else
                        Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: Uni.card(),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: const BoxDecoration(
                                  color: Uni.surface2,
                                  border:
                                      Border(bottom: BorderSide(color: Uni.line)),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 34,
                                      child: Text('Rank',
                                          style: Uni.body(9.5,
                                              color: Uni.dim)),
                                    ),
                                    Expanded(
                                      child: Text('Team',
                                          style: Uni.body(9.5,
                                              color: Uni.dim)),
                                    ),
                                    SizedBox(
                                      width: 38,
                                      child: Text('GW',
                                          textAlign: TextAlign.center,
                                          style: Uni.body(9.5,
                                              color: Uni.dim)),
                                    ),
                                    SizedBox(
                                      width: 54,
                                      child: Text('Total',
                                          textAlign: TextAlign.center,
                                          style: Uni.body(9.5,
                                              color: Uni.lime)),
                                    ),
                                  ],
                                ),
                              ),
                              for (var i = 0; i < rows.length; i++)
                                _row(rows[i], rows[i].squadId == squad?.id),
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

  Widget _row(UniStanding r, bool me) {
    final top = r.rank <= 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: me ? const Color(0xFF242019) : Uni.surface,
        border: Border(
          bottom: const BorderSide(color: Color(0x22F6F1E7)),
          left: me
              ? const BorderSide(color: Uni.lime, width: 3)
              : BorderSide.none,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('${r.rank}',
                style: Uni.num(12.5,
                    color: top ? Uni.gold : (me ? Uni.lime : Uni.text),
                    weight: FontWeight.w800)),
          ),
          Expanded(
            child: Text(r.teamName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Uni.title(12,
                    color: me ? Uni.lime : Uni.text)),
          ),
          SizedBox(
            width: 38,
            child: Text('${r.gwPoints}',
                textAlign: TextAlign.center,
                style: Uni.num(11, color: Uni.dim)),
          ),
          SizedBox(
            width: 54,
            child: Text('${r.totalPoints}',
                textAlign: TextAlign.center,
                style: Uni.num(12.5,
                    color: me ? Uni.lime : Uni.text,
                    weight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
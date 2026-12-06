import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Screen 5 — two automatic leagues: General and my batch.
/// Standings only: rank, movement, team, GW points, total points.
class LeaguesScreen extends ConsumerStatefulWidget {
  const LeaguesScreen({super.key});

  @override
  ConsumerState<LeaguesScreen> createState() => _LeaguesScreenState();
}

class _LeaguesScreenState extends ConsumerState<LeaguesScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(uniProfileProvider).value;
    final batch = (profile?.batch ?? '').trim();
    final mySquad = ref.watch(uniSquadProvider).value?.id;

    return UniPage(
      title: 'Leagues',
      subtitle: 'General & batch standings',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
        ),
      ],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: _tabs(batch),
          ),
          Expanded(
            child: RefreshIndicator(
              color: Uni.lime,
              backgroundColor: Uni.surface2,
              onRefresh: _refresh,
              child: _tab == 0
                  ? _standings(
                      ref.watch(uniGeneralStandingsProvider),
                      mySquad,
                      empty: 'No results yet — standings appear after the first '
                          'gameweek is scored.',
                    )
                  : batch.isEmpty
                      ? _message('Your batch is not set in your profile.')
                      : _standings(
                          ref.watch(uniBatchStandingsProvider(batch)),
                          mySquad,
                          empty: 'No results in Batch $batch yet.',
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs(String batch) {
    Widget tab(String label, int index) => Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _tab = index),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: _tab == index ? Uni.lime : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Text(
                index == 1 && batch.isNotEmpty ? '$label · $batch' : label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Uni.title(12,
                    color: _tab == index
                        ? const Color(0xFF10170D)
                        : Uni.dim),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Uni.surface2,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Uni.line),
      ),
      child: Row(
        children: [
          tab('General', 0),
          tab('My Batch', 1),
        ],
      ),
    );
  }

  Widget _standings(
    AsyncValue<List<UniStanding>> async,
    String? mySquadId, {
    required String empty,
  }) {
    return async.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: Uni.lime),
      ),
      error: (e, _) => _message(
        'Could not load the standings.',
        onRetry: () {
          ref.invalidate(uniGeneralStandingsProvider);
          final batch = (ref.read(uniProfileProvider).value?.batch ?? '').trim();
          if (batch.isNotEmpty) {
            ref.invalidate(uniBatchStandingsProvider(batch));
          }
        },
      ),
      data: (rows) {
        if (rows.isEmpty) return _message(empty);
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
          children: [
            _header(),
            const SizedBox(height: 4),
            for (var i = 0; i < rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: _row(rows[i], rows[i].squadId == mySquadId),
              ),
          ],
        );
      },
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
      child: Row(
        children: [
          const SizedBox(width: 34, child: Text('#')),
          const SizedBox(width: 22),
          Expanded(
            child: Text('TEAM',
                style: Uni.num(8, color: Uni.faint)),
          ),
          SizedBox(
            width: 40,
            child: Text('GW',
                textAlign: TextAlign.right,
                style: Uni.num(8, color: Uni.faint)),
          ),
          SizedBox(
            width: 52,
            child: Text('TOTAL',
                textAlign: TextAlign.right,
                style: Uni.num(8, color: Uni.faint)),
          ),
        ],
      ),
    );
  }

  Widget _row(UniStanding s, bool mine) {
    final change = s.rankChange;
    final arrow = change > 0
        ? Icons.arrow_upward_rounded
        : change < 0
            ? Icons.arrow_downward_rounded
            : Icons.remove_rounded;
    final arrowColor = change > 0
        ? Uni.green
        : change < 0
            ? Uni.red
            : Uni.faint;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: mine ? Uni.lime.withValues(alpha: 0.08) : Uni.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: mine ? Uni.lime.withValues(alpha: 0.45) : Uni.line),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('${s.rank}',
                style: Uni.num(12,
                    color: mine ? Uni.lime : Uni.text,
                    weight: FontWeight.w800)),
          ),
          SizedBox(
            width: 22,
            child: Icon(arrow, size: 14, color: arrowColor),
          ),
          Expanded(
            child: Text(
              s.teamName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Uni.body(12,
                  color: mine ? Uni.lime : Uni.text,
                  weight: mine ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text('${s.gwPoints}',
                textAlign: TextAlign.right,
                style: Uni.num(11, color: Uni.dim)),
          ),
          SizedBox(
            width: 52,
            child: Text('${s.totalPoints}',
                textAlign: TextAlign.right,
                style: Uni.num(12,
                    color: mine ? Uni.lime : Uni.text,
                    weight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _message(String text, {VoidCallback? onRetry}) {
    // A scrollable so pull-to-refresh also works on the empty state.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 60, 28, 20),
          child: Column(
            children: [
              const Icon(Icons.emoji_events_outlined, size: 34, color: Uni.dim),
              const SizedBox(height: 10),
              Text(text, textAlign: TextAlign.center,
                  style: Uni.body(12, color: Uni.dim)),
              if (onRetry != null) ...[
                const SizedBox(height: 8),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(uniProfileProvider);
    ref.invalidate(uniGeneralStandingsProvider);
    final batch = (ref.read(uniProfileProvider).value?.batch ?? '').trim();
    if (batch.isNotEmpty) {
      ref.invalidate(uniBatchStandingsProvider(batch));
    }
    try {
      await ref.read(uniGeneralStandingsProvider.future);
    } catch (_) {
      // The table shows its own error state.
    }
  }
}
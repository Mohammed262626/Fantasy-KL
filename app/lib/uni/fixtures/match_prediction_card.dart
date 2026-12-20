import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// "Predict the winner" card shown on the Match Details > Facts tab.
///
/// One pick per manager (home / draw / away), changeable until kick-off.
/// The feature is for fun only and does not award points.
class MatchPredictionCard extends ConsumerStatefulWidget {
  const MatchPredictionCard({super.key, required this.fixture});

  final UniFixture fixture;

  @override
  ConsumerState<MatchPredictionCard> createState() =>
      _MatchPredictionCardState();
}

class _MatchPredictionCardState extends ConsumerState<MatchPredictionCard> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final async = ref.watch(uniMatchPredictionProvider(widget.fixture.id));
    final prediction = async.value;
    final total = prediction?.total ?? 0;
    final closed =
        (prediction?.locked ?? false) ||
        widget.fixture.status != 'scheduled' ||
        !widget.fixture.kickoffAt.isAfter(DateTime.now());

    return Container(
      decoration: Uni.card(),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, size: 20, color: Uni.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.t('Predict the winner'), style: Uni.title(14)),
                    const SizedBox(height: 2),
                    Text(
                      closed
                          ? s.t('Predictions are closed.')
                          : s.t('For fun only — no points.'),
                      style: Uni.body(11, color: Uni.dim),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _option(
                  s,
                  key: 'home',
                  label: widget.fixture.homeClub?.shortName ?? s.t('Home'),
                  selected: prediction?.pick == 'home',
                  votes: prediction?.homeVotes ?? 0,
                  total: total,
                  closed: closed,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _option(
                  s,
                  key: 'draw',
                  label: s.t('Draw'),
                  selected: prediction?.pick == 'draw',
                  votes: prediction?.drawVotes ?? 0,
                  total: total,
                  closed: closed,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _option(
                  s,
                  key: 'away',
                  label: widget.fixture.awayClub?.shortName ?? s.t('Away'),
                  selected: prediction?.pick == 'away',
                  votes: prediction?.awayVotes ?? 0,
                  total: total,
                  closed: closed,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _option(
    AppStrings s, {
    required String key,
    required String label,
    required bool selected,
    required int votes,
    required int total,
    required bool closed,
  }) {
    final pct = total > 0 ? '${((votes / total) * 100).round()}%' : '';
    return InkWell(
      onTap: closed || _saving ? null : () => _save(key),
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? Uni.accent.withValues(alpha: 0.15) : Uni.surface2,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: selected ? Uni.accent : Uni.line,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Uni.title(12, color: selected ? Uni.accent : Uni.text),
            ),
            if (pct.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                pct,
                style: Uni.num(10, color: selected ? Uni.accent : Uni.dim),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _save(String pick) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(uniDbProvider)
          .rpc(
            'uni_set_match_prediction',
            params: {'p_fixture': widget.fixture.id, 'p_pick': pick},
          );
      ref.invalidate(uniMatchPredictionProvider(widget.fixture.id));
      if (mounted) {
        showUniToast(context, AppStrings.of(context).t('Prediction saved.'));
      }
    } catch (e) {
      if (mounted) {
        final s = AppStrings.of(context);
        final closed = e.toString().contains('predictions_closed');
        showUniToast(
          context,
          closed
              ? s.t('Predictions are closed.')
              : s.t('Could not save your prediction. Check your connection.'),
          error: true,
        );
        if (closed) {
          ref.invalidate(uniMatchPredictionProvider(widget.fixture.id));
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

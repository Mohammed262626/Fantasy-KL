import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import 'uni_pitch.dart';

/// Home > My Team — next opponent + difficulty, swaps, C/V.
/// Deliberately never shows points or prices.
class MyTeamTab extends ConsumerWidget {
  const MyTeamTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final squadAsync = ref.watch(uniSquadProvider);
    final gw = ref.watch(uniCurrentGameweekProvider).value;
    final opponents = ref.watch(uniNextOpponentsProvider).value ?? const {};
    final difficulty = ref.watch(uniClubDifficultyProvider).value ?? const {};

    return squadAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: Uni.lime),
      ),
      error: (e, _) => _Message(
        icon: Icons.cloud_off_rounded,
        text: 'Could not load your squad.',
        onRetry: () => ref.invalidate(uniSquadProvider),
      ),
      data: (squad) {
        if (squad == null) {
          return const _Message(
            icon: Icons.groups_rounded,
            text: 'No squad yet.',
          );
        }
        final locked = gw?.isLocked ?? false;
        final star = squad.players.isEmpty
            ? null
            : (squad.players.toList()
                  ..sort((a, b) => b.player.price.compareTo(a.player.price)))
                .first
                .player
                .id;

        return ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 18),
          children: [
            if (locked)
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: _LockedBanner(),
              ),
            UniPitch(
              squad: squad,
              mode: PitchMode.opponent,
              opponents: opponents,
              difficulty: difficulty,
              starId: star,
              onTap: locked
                  ? null
                  : (sp) => _openActions(context, ref, squad, sp, opponents),
            ),
            const SizedBox(height: 10),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: _Legend(),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openActions(
    BuildContext context,
    WidgetRef ref,
    UniSquad squad,
    UniSquadPlayer sp,
    Map<String, UniOpponent> opponents,
  ) async {
    final counterpart = sp.isStarter
        ? squad.bench.where((p) => p.player.position == sp.player.position).firstOrNull
        : squad.starters
            .where((p) => p.player.position == sp.player.position)
            .firstOrNull;
    final isCaptain = sp.isCaptain;
    final isVice = sp.isVice;
    final opp = opponents[sp.player.clubId];

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Uni.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 9, bottom: 6),
              decoration: BoxDecoration(
                color: Uni.faint,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 38,
                    decoration: BoxDecoration(
                      color: sp.player.club?.color ?? Uni.green,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sp.player.name, style: Uni.title(16)),
                        const SizedBox(height: 2),
                        Text(
                          '${sp.player.position} · ${sp.player.club?.name ?? ''}'
                          '${opp == null ? '' : ' · vs ${opp.shortName} (${opp.home ? 'H' : 'A'})'}',
                          style: Uni.body(11, color: Uni.dim),
                        ),
                      ],
                    ),
                  ),
                  if (isCaptain)
                    _badge('C', Uni.gold)
                  else if (isVice)
                    _badge('V', Uni.surface3),
                ],
              ),
            ),
            const Divider(),
            if (counterpart != null)
              _action(
                ctx,
                Icons.swap_vert_rounded,
                'Swap with ${counterpart.player.name}',
                'swap',
              ),
            _action(
              ctx,
              isCaptain ? Icons.star_outline_rounded : Icons.star_rounded,
              isCaptain ? 'Remove captain' : 'Make captain',
              'captain',
            ),
            _action(
              ctx,
              Icons.workspace_premium_outlined,
              isVice ? 'Remove vice-captain' : 'Make vice-captain',
              'vice',
              enabled: !isCaptain,
            ),
            _action(ctx, Icons.info_outline_rounded, 'Player info', 'info'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (action == null || !context.mounted) return;

    switch (action) {
      case 'swap':
        if (counterpart != null) {
          await _swap(context, ref, squad, sp, counterpart);
        }
      case 'captain':
        await _setCaptain(
          context,
          ref,
          squad,
          captain: isCaptain ? null : sp.player.id,
          vice: squad.vice?.player.id,
        );
      case 'vice':
        await _setCaptain(
          context,
          ref,
          squad,
          captain: squad.captain?.player.id,
          vice: isVice ? null : sp.player.id,
        );
      case 'info':
        await _info(context, sp);
    }
  }

  Widget _badge(String letter, Color bg) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: Uni.line),
        ),
        child: Text(letter,
            style: Uni.num(10,
                color: bg == Uni.gold ? const Color(0xFF141414) : Colors.white,
                weight: FontWeight.w800)),
      );

  Widget _action(BuildContext ctx, IconData icon, String label, String value,
      {bool enabled = true}) {
    return ListTile(
      enabled: enabled,
      dense: true,
      leading: Icon(icon, size: 20, color: enabled ? Uni.lime : Uni.faint),
      title: Text(label,
          style: Uni.body(13, color: enabled ? Uni.text : Uni.faint)),
      onTap: enabled ? () => Navigator.of(ctx).pop(value) : null,
    );
  }

  Future<void> _swap(
    BuildContext context,
    WidgetRef ref,
    UniSquad squad,
    UniSquadPlayer a,
    UniSquadPlayer b,
  ) async {
    final starters = squad.starters.map((p) => p.player.id).toList();
    final bench = squad.bench.map((p) => p.player.id).toList();

    final aStarter = starters.contains(a.player.id);
    if (aStarter) {
      starters[starters.indexOf(a.player.id)] = b.player.id;
      bench[bench.indexOf(b.player.id)] = a.player.id;
    } else {
      bench[bench.indexOf(a.player.id)] = b.player.id;
      starters[starters.indexOf(b.player.id)] = a.player.id;
    }

    await _save(
      context,
      ref,
      'uni_set_lineup',
      {'p_starters': starters, 'p_bench': bench},
      'Lineup updated.',
    );
  }

  Future<void> _setCaptain(
    BuildContext context,
    WidgetRef ref,
    UniSquad squad, {
    required String? captain,
    required String? vice,
  }) async {
    await _save(
      context,
      ref,
      'uni_set_captain',
      {'p_captain': captain, 'p_vice': vice == captain ? null : vice},
      'Captain updated.',
    );
  }

  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    String rpc,
    Map<String, dynamic> params,
    String success,
  ) async {
    try {
      await Supabase.instance.client.rpc(rpc, params: params);
      ref.invalidate(uniSquadProvider);
      await ref.read(uniSquadProvider.future);
      if (context.mounted) _snack(context, success);
    } on PostgrestException catch (e) {
      if (context.mounted) _snack(context, _friendly(e.message));
    } catch (_) {
      if (context.mounted) _snack(context, 'Could not update the squad.');
    }
  }

  static String _friendly(String raw) => switch (raw) {
        'deadline_passed' => 'The deadline has passed — your squad is locked.',
        'captain_not_starting' => 'The captain must be in the starting XI.',
        'vice_not_starting' => 'The vice-captain must be in the starting XI.',
        'same_player' => 'Captain and vice must be different players.',
        'invalid_formation' => 'That swap would break the formation.',
        _ => 'Could not update the squad ($raw).',
      };

  void _snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _info(BuildContext context, UniSquadPlayer sp) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Uni.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(sp.player.name, style: Uni.title(18)),
              const SizedBox(height: 6),
              _infoRow('Position', sp.player.position),
              _infoRow('Club', sp.player.club?.name ?? '—'),
              _infoRow('Status', sp.player.isActive ? 'Available' : 'Unavailable'),
              _infoRow('Role', sp.isStarter ? 'Starting XI' : 'Substitute'),
              if (sp.subOrder != null) _infoRow('Bench order', '${sp.subOrder}'),
              const SizedBox(height: 10),
              Text('Points and prices live in the Points and Transfers tabs.',
                  style: Uni.body(10.5, color: Uni.faint)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 100,
              child: Text(label, style: Uni.body(11.5, color: Uni.dim)),
            ),
            Expanded(child: Text(value, style: Uni.body(12))),
          ],
        ),
      );
}

class _LockedBanner extends StatelessWidget {
  const _LockedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Uni.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Uni.amber.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_clock, size: 16, color: Uni.amber),
          const SizedBox(width: 7),
          Expanded(
            child: Text('Deadline passed — swaps and captain changes are locked.',
                style: Uni.body(11, color: Uni.amber)),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget seg(Color c) => Container(
          width: 12,
          height: 3,
          margin: const EdgeInsets.only(right: 3),
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(1),
          ),
        );
    Widget item(String label, Color c) => Row(
          children: [
            seg(c),
            Text(label, style: Uni.body(9, color: Uni.faint)),
          ],
        );
    return Row(
      children: [
        item('Easy', Uni.green),
        const SizedBox(width: 10),
        item('Medium', Uni.amber),
        const SizedBox(width: 10),
        item('Hard', Uni.red),
        const Spacer(),
        const Icon(Icons.star_rounded, size: 12, color: Uni.gold),
        const SizedBox(width: 2),
        Flexible(
          child: Text('Star = best value',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Uni.body(9, color: Uni.faint)),
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: Uni.dim),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: Uni.body(12.5)),
            if (onRetry != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}
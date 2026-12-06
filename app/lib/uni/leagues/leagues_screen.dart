import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Screen 5 — Private / Public leagues, create / join, my rank.
class LeaguesScreen extends ConsumerStatefulWidget {
  const LeaguesScreen({super.key});

  @override
  ConsumerState<LeaguesScreen> createState() => _LeaguesScreenState();
}

class _LeaguesScreenState extends ConsumerState<LeaguesScreen> {
  bool _private = true;

  @override
  Widget build(BuildContext context) {
    final leagues = ref.watch(uniLeaguesProvider);
    final memberships = ref.watch(uniMembershipsProvider).value ?? const [];
    final squad = ref.watch(uniSquadProvider).value;
    final joined = memberships.map((m) => m.leagueId).toSet();

    return UniPage(
      title: 'Leagues',
      subtitle: 'Private & public competitions',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () {
            ref.invalidate(uniLeaguesProvider);
            ref.invalidate(uniMembershipsProvider);
            ref.invalidate(uniLeagueStandingsProvider);
          },
          icon: const Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
        ),
      ],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: _tabs(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: squad == null ? null : _createLeague,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Create league'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: squad == null ? null : _joinLeague,
                    icon: const Icon(Icons.login_rounded, size: 17),
                    label: const Text('Join by code'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Uni.text,
                      side: const BorderSide(color: Uni.line),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      textStyle: Uni.title(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: leagues.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: Uni.lime),
              ),
              error: (e, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(uniLeaguesProvider),
                  child: const Text('Retry'),
                ),
              ),
              data: (all) {
                final visible = _private
                    ? all.where((l) => l.isPrivate && joined.contains(l.id)).toList()
                    : all.where((l) => !l.isPrivate).toList();
                final me = squad?.id;

                if (visible.isEmpty) {
                  return _empty();
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final league = visible[i];
                    final isMember = joined.contains(league.id);
                    return _LeagueCard(
                      league: league,
                      isMember: isMember,
                      mySquadId: me,
                      onTap: () => _open(league, isMember),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs() {
    Widget tab(String label, bool active, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 170),
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: active ? Uni.lime : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Text(label,
                  style: Uni.title(12,
                      color: active ? const Color(0xFF10170D) : Uni.dim)),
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
          tab('Private', _private, () => setState(() => _private = true)),
          tab('Public', !_private, () => setState(() => _private = false)),
        ],
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _private ? Icons.lock_outline_rounded : Icons.public_rounded,
              size: 34,
              color: Uni.dim,
            ),
            const SizedBox(height: 10),
            Text(
              _private
                  ? 'No private leagues yet.\nCreate one or join with a code.'
                  : 'No public leagues yet.',
              textAlign: TextAlign.center,
              style: Uni.body(12, color: Uni.dim),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(UniLeague league, bool member) async {
    if (!member) {
      final ok = await _join(league.code);
      if (!ok || !mounted) return;
    }
    if (mounted) context.push('/leagues/${league.id}');
  }

  Future<void> _createLeague() async {
    final result = await showDialog<({String name, bool private})>(
      context: context,
      builder: (_) => const _CreateLeagueDialog(),
    );
    if (result == null || !mounted) return;

    final code = _generateCode();
    try {
      await Supabase.instance.client.rpc('uni_create_league', params: {
        'p_name': result.name,
        'p_code': code,
        'p_private': result.private,
      });
      ref.invalidate(uniLeaguesProvider);
      ref.invalidate(uniMembershipsProvider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Uni.surface,
          title: Text('League created', style: Uni.title(17)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Share this code so friends can join:',
                  style: Uni.body(12, color: Uni.dim)),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Uni.surface2,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Uni.lime.withValues(alpha: 0.4)),
                ),
                child: Text(code,
                    style: Uni.num(18, color: Uni.lime, weight: FontWeight.w800)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } on PostgrestException catch (e) {
      _snack(switch (e.message) {
        'league_code_taken' => 'That code is already taken. Try again.',
        'no_squad' => 'Build your squad first.',
        _ => 'Could not create the league.',
      });
    }
  }

  Future<void> _joinLeague() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _JoinLeagueDialog(),
    );
    if (code == null || !mounted) return;
    final ok = await _join(code);
    if (ok && mounted) {
      setState(() => _private = false);
    }
  }

  Future<bool> _join(String code) async {
    try {
      await Supabase.instance.client
          .rpc('uni_join_league', params: {'p_code': code});
      ref.invalidate(uniMembershipsProvider);
      ref.invalidate(uniLeaguesProvider);
      return true;
    } on PostgrestException catch (e) {
      _snack(switch (e.message) {
        'league_not_found' => 'No league with that code.',
        'no_squad' => 'Build your squad first.',
        _ => 'Could not join the league.',
      });
      return false;
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }

  static String _generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = math.Random.secure();
    return List.generate(6, (_) => chars[rng.nextInt(chars.length)]).join();
  }
}

class _LeagueCard extends ConsumerWidget {
  const _LeagueCard({
    required this.league,
    required this.isMember,
    required this.mySquadId,
    required this.onTap,
  });

  final UniLeague league;
  final bool isMember;
  final String? mySquadId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final standings =
        isMember ? ref.watch(uniLeagueStandingsProvider(league.id)).value : null;
    final mine = standings
        ?.where((s) => s.squadId == mySquadId)
        .firstOrNull;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          decoration: Uni.card(color: Uni.surface),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Uni.lime.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Uni.lime.withValues(alpha: 0.35)),
                ),
                child: Icon(
                  league.isPrivate ? Icons.lock_rounded : Icons.public_rounded,
                  size: 18,
                  color: Uni.lime,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(league.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.title(13.5)),
                    const SizedBox(height: 2),
                    Text(
                      isMember
                          ? (mine == null
                              ? 'Joined · calculating rank'
                              : 'Rank #${mine.rank} · ${mine.totalPoints} pts')
                          : 'Public league · tap to join',
                      style: Uni.body(10.5,
                          color: isMember ? Uni.dim : Uni.green),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              if (isMember && mine != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Uni.surface2,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Uni.line),
                  ),
                  child: Column(
                    children: [
                      Text('#${mine.rank}',
                          style: Uni.num(13,
                              color: Uni.lime, weight: FontWeight.w800)),
                      Text('${mine.gwPoints} GW',
                          style: Uni.num(7, color: Uni.faint)),
                    ],
                  ),
                )
              else
                const Icon(Icons.chevron_right, size: 18, color: Uni.faint),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateLeagueDialog extends StatefulWidget {
  const _CreateLeagueDialog();

  @override
  State<_CreateLeagueDialog> createState() => _CreateLeagueDialogState();
}

class _CreateLeagueDialogState extends State<_CreateLeagueDialog> {
  final _name = TextEditingController();
  bool _private = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text('Create league', style: Uni.title(17)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 30,
            style: Uni.body(13.5),
            decoration: const InputDecoration(
              labelText: 'League name',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _private,
            onChanged: (v) => setState(() => _private = v),
            activeTrackColor: Uni.lime.withValues(alpha: 0.35),
            activeThumbColor: Uni.lime,
            title: Text('Private league', style: Uni.body(12.5)),
            subtitle: Text('Join with a code', style: Uni.body(10, color: Uni.dim)),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.length < 3) return;
            Navigator.of(context).pop((name: name, private: _private));
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _JoinLeagueDialog extends StatefulWidget {
  const _JoinLeagueDialog();

  @override
  State<_JoinLeagueDialog> createState() => _JoinLeagueDialogState();
}

class _JoinLeagueDialogState extends State<_JoinLeagueDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text('Join a league', style: Uni.title(17)),
      content: TextField(
        controller: _code,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        maxLength: 10,
        style: Uni.num(15, weight: FontWeight.w700),
        decoration: const InputDecoration(
          labelText: 'League code',
          hintText: 'e.g. UNI-2026',
          counterText: '',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final code = _code.text.trim();
            if (code.isEmpty) return;
            Navigator.of(context).pop(code);
          },
          child: const Text('Join'),
        ),
      ],
    );
  }
}
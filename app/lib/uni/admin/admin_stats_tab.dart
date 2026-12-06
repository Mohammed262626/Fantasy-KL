import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

class AdminStatsTab extends ConsumerStatefulWidget {
  const AdminStatsTab({super.key});

  @override
  ConsumerState<AdminStatsTab> createState() => _AdminStatsTabState();
}

class _AdminStatsTabState extends ConsumerState<AdminStatsTab> {
  final _search = TextEditingController();
  String _query = '';
  String? _gwId;
  bool _calculating = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];
    final current = ref.watch(uniCurrentGameweekProvider).value;
    final players = ref.watch(uniPlayersProvider).value ?? const <UniPlayer>[];
    final selected = gws.where((g) => g.id == _gwId).firstOrNull ??
        current ??
        gws.firstOrNull;

    if (selected == null) {
      return Center(
        child: Text('Create a gameweek first.',
            style: Uni.body(12, color: Uni.dim)),
      );
    }

    final statsAsync = ref.watch(uniPlayerStatsProvider(selected.id));
    final stats = statsAsync.value ?? const <String, UniPlayerStats>{};
    final q = _query.trim().toLowerCase();
    final list = players.where((p) {
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          (p.club?.name.toLowerCase().contains(q) ?? false);
    }).toList()
      ..sort((a, b) {
        final ac = stats[a.id] == null ? 1 : 0;
        final bc = stats[b.id] == null ? 1 : 0;
        if (ac != bc) return ac.compareTo(bc);
        return a.name.compareTo(b.name);
      });

    return Column(
      children: [
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              for (final g in gws)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: GestureDetector(
                    onTap: () => setState(() => _gwId = g.id),
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: g.id == selected.id
                            ? Uni.lime.withValues(alpha: 0.14)
                            : Uni.surface2,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color: g.id == selected.id
                                ? Uni.lime.withValues(alpha: 0.55)
                                : Uni.line),
                      ),
                      child: Text(
                        'GW${g.number}${g.isFinished ? ' ✓' : ''}',
                        style: Uni.num(10,
                            color: g.id == selected.id ? Uni.lime : Uni.dim),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  style: Uni.body(12.5),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Search players…',
                    prefixIcon: Icon(Icons.search, size: 18),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text('${stats.length}/${players.length}',
                  style: Uni.num(10, color: Uni.faint)),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 5),
            itemBuilder: (context, i) {
              final p = list[i];
              final s = stats[p.id];
              return GestureDetector(
                onTap: () => _edit(selected, p, s),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
                  decoration: Uni.card(
                    color: s == null ? Uni.surface : Uni.surface2,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 32,
                        child: Text(p.position,
                            style: Uni.num(8, color: Uni.dim)),
                      ),
                      Expanded(
                        child: Text(p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Uni.title(11)),
                      ),
                      if (s == null)
                        Text('no stats', style: Uni.body(9.5, color: Uni.faint))
                      else ...[
                        _mini('${s.minutes}\'', Uni.text),
                        _mini('G${s.goals}', Uni.lime),
                        _mini('A${s.assists}', Uni.blue),
                        _mini(s.cleanSheet ? 'CS' : '—',
                            s.cleanSheet ? Uni.green : Uni.faint),
                        _mini('Y${s.yellowCards}', Uni.amber),
                        _mini('R${s.redCards}', Uni.red),
                        const SizedBox(width: 4),
                        Text('${s.points}',
                            style: Uni.num(11,
                                color: s.points > 0 ? Uni.lime : Uni.dim,
                                weight: FontWeight.w800)),
                      ],
                      const Icon(Icons.edit_outlined,
                          size: 16, color: Uni.faint),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: Uni.surface,
            border: Border(top: BorderSide(color: Uni.line)),
          ),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: selected.isFinished || _calculating
                    ? null
                    : () => _calculate(selected),
                icon: _calculating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF10170D),
                        ),
                      )
                    : const Icon(Icons.calculate_rounded, size: 18),
                label: Text(
                  selected.isFinished
                      ? 'GW${selected.number} already calculated'
                      : 'Calculate GW${selected.number} points',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _mini(String label, Color color) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Text(label, style: Uni.num(8, color: color)),
      );

  Future<void> _edit(UniGameweek gw, UniPlayer p, UniPlayerStats? s) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _StatsDialog(player: p, stats: s),
    );
    if (result == null || !mounted) return;
    try {
      await Supabase.instance.client.from('uni_player_stats').upsert({
        'gameweek_id': gw.id,
        'player_id': p.id,
        ...result,
      }, onConflict: 'gameweek_id,player_id');
      ref.invalidate(uniPlayerStatsProvider);
      _snack('${p.name} stats saved.');
    } on PostgrestException {
      _snack('Could not save those stats.');
    }
  }

  Future<void> _calculate(UniGameweek gw) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Uni.surface,
        title: Text('Calculate GW${gw.number}?', style: Uni.title(17)),
        content: Text(
          'This scores every stat line, applies captain x2 and auto-subs, '
          'stores squad results, then opens the next gameweek. You cannot '
          'recalculate this gameweek afterwards.',
          style: Uni.body(11.5, color: Uni.dim),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Calculate'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _calculating = true);
    try {
      final count = await Supabase.instance.client
          .rpc('uni_calculate_gameweek', params: {'p_gw': gw.id});
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      ref.invalidate(uniPlayerStatsProvider);
      ref.invalidate(uniLeagueStandingsProvider);
      ref.invalidate(uniSquadProvider);
      if (!mounted) return;
      setState(() => _calculating = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Uni.surface,
          title: Text('GW${gw.number} calculated', style: Uni.title(17)),
          content: Text('Results stored for ${count ?? 0} squad(s).',
              style: Uni.body(12, color: Uni.dim)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(() => _calculating = false);
        _snack(switch (e.message) {
          'not_admin' => 'Admins only.',
          'already_finished' => 'This gameweek is already calculated.',
          _ => 'Could not calculate the gameweek.',
        });
      }
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }
}

class _StatsDialog extends StatefulWidget {
  const _StatsDialog({required this.player, this.stats});

  final UniPlayer player;
  final UniPlayerStats? stats;

  @override
  State<_StatsDialog> createState() => _StatsDialogState();
}

class _StatsDialogState extends State<_StatsDialog> {
  late final TextEditingController _minutes;
  late final TextEditingController _goals;
  late final TextEditingController _assists;
  late final TextEditingController _yellow;
  late final TextEditingController _red;
  late bool _cleanSheet;

  @override
  void initState() {
    super.initState();
    final s = widget.stats;
    _minutes = TextEditingController(text: '${s?.minutes ?? 0}');
    _goals = TextEditingController(text: '${s?.goals ?? 0}');
    _assists = TextEditingController(text: '${s?.assists ?? 0}');
    _yellow = TextEditingController(text: '${s?.yellowCards ?? 0}');
    _red = TextEditingController(text: '${s?.redCards ?? 0}');
    _cleanSheet = s?.cleanSheet ?? false;
  }

  @override
  void dispose() {
    _minutes.dispose();
    _goals.dispose();
    _assists.dispose();
    _yellow.dispose();
    _red.dispose();
    super.dispose();
  }

  Widget _numField(TextEditingController c, String label) {
    return Expanded(
      child: TextField(
        controller: c,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: Uni.num(13),
        decoration: InputDecoration(labelText: label, isDense: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text(widget.player.name, style: Uni.title(16)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.player.position} · ${widget.player.club?.name ?? ''}',
              style: Uni.body(10.5, color: Uni.dim),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _numField(_minutes, 'Min'),
                const SizedBox(width: 6),
                _numField(_goals, 'G'),
                const SizedBox(width: 6),
                _numField(_assists, 'A'),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _numField(_yellow, 'Yellow'),
                const SizedBox(width: 6),
                _numField(_red, 'Red'),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _cleanSheet,
              onChanged: (v) => setState(() => _cleanSheet = v),
              activeTrackColor: Uni.lime.withValues(alpha: 0.35),
              activeThumbColor: Uni.lime,
              title: Text('Clean sheet', style: Uni.body(12.5)),
            ),
            Text(
              'Points are calculated by the gameweek button, not here.',
              style: Uni.body(9.5, color: Uni.faint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            int read(TextEditingController c) =>
                int.tryParse(c.text.trim()) ?? 0;
            Navigator.of(context).pop({
              'minutes': read(_minutes).clamp(0, 120),
              'goals': read(_goals).clamp(0, 20),
              'assists': read(_assists).clamp(0, 20),
              'clean_sheet': _cleanSheet,
              'yellow_cards': read(_yellow).clamp(0, 2),
              'red_cards': read(_red).clamp(0, 1),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
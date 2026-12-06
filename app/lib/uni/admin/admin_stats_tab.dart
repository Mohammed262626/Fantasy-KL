import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

enum _StatsFilter { all, entered, missing }

/// Admin > Stats: filter the market, enter stats, calculate the GW.
class AdminStatsTab extends ConsumerStatefulWidget {
  const AdminStatsTab({super.key});

  @override
  ConsumerState<AdminStatsTab> createState() => _AdminStatsTabState();
}

class _AdminStatsTabState extends ConsumerState<AdminStatsTab> {
  final _search = TextEditingController();
  String _query = '';
  String? _gwId;
  String? _fixtureId;
  String? _clubId;
  final Set<String> _positions = {};
  _StatsFilter _filter = _StatsFilter.all;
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
    final clubs = ref.watch(uniClubsProvider).value ?? const <UniClub>[];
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
    final fixtures =
        ref.watch(uniFixturesProvider(selected.id)).value ?? const <UniFixture>[];
    final fixture = fixtures.where((f) => f.id == _fixtureId).firstOrNull;
    final fixtureClubs = fixture == null
        ? null
        : {fixture.homeClubId, fixture.awayClubId};

    final q = _query.trim().toLowerCase();
    final list = players.where((p) {
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) return false;
      if (_positions.isNotEmpty && !_positions.contains(p.position)) {
        return false;
      }
      if (fixtureClubs != null && !fixtureClubs.contains(p.clubId)) {
        return false;
      }
      if (_clubId != null && p.clubId != _clubId) return false;
      final has = stats.containsKey(p.id);
      if (_filter == _StatsFilter.entered && !has) return false;
      if (_filter == _StatsFilter.missing && has) return false;
      return true;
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
                  child: _chip(
                    'GW${g.number}${g.isFinished ? ' ✓' : ''}',
                    g.id == selected.id,
                    () => setState(() {
                      _gwId = g.id;
                      _fixtureId = null;
                    }),
                  ),
                ),
            ],
          ),
        ),
        if (fixtures.isNotEmpty)
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                _chip('All matches', _fixtureId == null, () {
                  setState(() => _fixtureId = null);
                }),
                for (final f in fixtures)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: _chip(
                      '${f.homeClub?.shortName ?? 'H'} v '
                      '${f.awayClub?.shortName ?? 'A'}',
                      f.id == _fixtureId,
                      () => setState(
                          () => _fixtureId = _fixtureId == f.id ? null : f.id),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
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
              Text('${stats.length}/${players.length} entered',
                  style: Uni.num(9, color: Uni.faint)),
            ],
          ),
        ),
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              _chip('All batches', _clubId == null, () {
                setState(() => _clubId = null);
              }),
              for (final c in clubs)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: _chip(
                    'B${_batchOf(c)}',
                    _clubId == c.id,
                    () => setState(
                        () => _clubId = _clubId == c.id ? null : c.id),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 32,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              for (final pos in ['All', 'GK', 'DEF', 'MID', 'FWD'])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: _chip(
                    pos == 'All' ? 'All positions' : pos,
                    pos == 'All'
                        ? _positions.isEmpty
                        : _positions.contains(pos),
                    () => setState(() {
                      if (pos == 'All') {
                        _positions.clear();
                      } else if (!_positions.remove(pos)) {
                        _positions.add(pos);
                      }
                    }),
                  ),
                ),
              for (final f in _StatsFilter.values)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: _chip(
                    f == _StatsFilter.all
                        ? 'All'
                        : f == _StatsFilter.entered
                            ? 'With stats'
                            : 'Without stats',
                    _filter == f,
                    () => setState(() => _filter = f),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = MediaQuery.sizeOf(context).width > 700;
              if (!wide) {
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 5),
                  itemBuilder: (context, i) =>
                      _row(selected, list[i], stats[list[i].id]),
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 54,
                  mainAxisSpacing: 5,
                  crossAxisSpacing: 8,
                ),
                itemCount: list.length,
                itemBuilder: (context, i) =>
                    _row(selected, list[i], stats[list[i].id]),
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
                onPressed: _calculating ? null : () => _calculate(selected),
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
                      ? 'Recalculate GW${selected.number} points'
                      : 'Calculate GW${selected.number} points',
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(UniGameweek gw, UniPlayer p, UniPlayerStats? s) {
    return GestureDetector(
      onTap: () => _edit(gw, p, s),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
        decoration: Uni.card(
          color: s == null ? Uni.surface : Uni.surface2,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: Text(p.position, style: Uni.num(8, color: Uni.dim)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Uni.title(11)),
                  Text('B${p.batch}',
                      style: Uni.body(8.5, color: Uni.faint)),
                ],
              ),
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
            const Icon(Icons.edit_outlined, size: 16, color: Uni.faint),
          ],
        ),
      ),
    );
  }

  static String _batchOf(UniClub c) =>
      RegExp(r'\d+').firstMatch(c.name)?.group(0) ?? c.shortName;

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Uni.lime.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: active ? Uni.lime.withValues(alpha: 0.6) : Uni.line),
          ),
          child: Text(label,
              style: Uni.num(9.5,
                  color: active ? Uni.lime : Uni.dim)),
        ),
      ),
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
    final recalc = gw.isFinished;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Uni.surface,
        title: Text(
            recalc ? 'Recalculate GW${gw.number}?' : 'Calculate GW${gw.number}?',
            style: Uni.title(17)),
        content: Text(
          'Make sure every fixture is marked Played and every player has a stat '
          'line — missing rows are scored as 0 minutes.\n\n'
          '${recalc ? 'Results already exist. Recalculation overwrites them with the latest stats; the calendar and free transfers are untouched.' : 'This scores every stat line, applies captain x2 and auto-subs, stores squad results, then opens the next gameweek.'}',
          style: Uni.body(11.5, color: Uni.dim),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(recalc ? 'Recalculate' : 'Calculate'),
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
      ref.invalidate(uniSquadProvider);
      ref.invalidate(uniGeneralStandingsProvider);
      ref.invalidate(uniBatchStandingsProvider);
      ref.invalidate(uniGwSummaryProvider);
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
          'gw_not_found' => 'That gameweek no longer exists.',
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
  String? _error;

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

  int? _read(TextEditingController c) {
    final text = c.text.trim();
    if (text.isEmpty) return 0;
    final value = int.tryParse(text);
    if (value == null || value < 0) return null;
    return value;
  }

  void _save() {
    final minutes = _read(_minutes);
    final goals = _read(_goals);
    final assists = _read(_assists);
    final yellow = _read(_yellow);
    final red = _read(_red);
    String? error;
    if (minutes == null ||
        goals == null ||
        assists == null ||
        yellow == null ||
        red == null) {
      error = 'Use whole numbers only (0 or more).';
    } else if (minutes > 120) {
      error = 'Minutes cannot exceed 120.';
    } else if (goals > 10 || assists > 10) {
      error = 'Goals and assists cannot exceed 10 each.';
    } else if (yellow > 2 || red > 1) {
      error = 'A player can get at most 2 yellows or 1 red.';
    } else if (minutes == 0 && (goals > 0 || assists > 0 || _cleanSheet)) {
      error = 'A player with 0 minutes cannot score, assist or keep a clean sheet.';
    } else if (_cleanSheet && minutes < 60) {
      error = 'A clean sheet needs at least 60 minutes.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop({
      'minutes': minutes!.clamp(0, 120),
      'goals': goals!.clamp(0, 10),
      'assists': assists!.clamp(0, 10),
      'clean_sheet': _cleanSheet,
      'yellow_cards': yellow!.clamp(0, 2),
      'red_cards': red!.clamp(0, 1),
    });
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
              '${widget.player.position} · B${widget.player.batch} · '
              '${widget.player.club?.name ?? ''}',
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
            if (_error != null) ...[
              const SizedBox(height: 9),
              Text(_error!, style: Uni.body(10.5, color: Uni.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
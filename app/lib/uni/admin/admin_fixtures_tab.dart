import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';

/// Admin > Fixtures: create, edit, delete, enter final score.
class AdminFixturesTab extends ConsumerStatefulWidget {
  const AdminFixturesTab({super.key});

  @override
  ConsumerState<AdminFixturesTab> createState() => _AdminFixturesTabState();
}

class _AdminFixturesTabState extends ConsumerState<AdminFixturesTab> {
  String? _gwId;
  String? _clubId;

  String _t(String key) => AppStrings.of(context).t(key);

  @override
  Widget build(BuildContext context) {
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];
    final current = ref.watch(uniCurrentGameweekProvider).value;
    final clubs = ref.watch(uniClubsProvider).value ?? const <UniClub>[];
    final selected = gws.where((g) => g.id == _gwId).firstOrNull ??
        current ??
        gws.firstOrNull;

    if (selected == null) {
      return Center(
        child: Text(_t('Create a gameweek first.'),
            style: Uni.body(12, color: Uni.dim)),
      );
    }

    final fixturesAsync = ref.watch(uniFixturesProvider(selected.id));
    final stages =
        ref.watch(uniMatchStagesProvider(selected.id)).value ??
        const <String, String>{};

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
                    'GW${g.number}',
                    g.id == selected.id,
                    () => setState(() => _gwId = g.id),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              _chip(_t('All batches'), _clubId == null,
                  () => setState(() => _clubId = null)),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: Text('${_t('Fixtures')} · GW${selected.number}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.title(12)),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: clubs.length < 2
                    ? null
                    : () => _edit(clubs, gws, null, selected.id),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(_t('Add fixture')),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  textStyle: Uni.title(10.5),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: fixturesAsync.when(
            loading: () => Center(
              child: CircularProgressIndicator(color: Uni.accent),
            ),
            error: (e, _) => Center(
              child: TextButton(
                onPressed: () =>
                    ref.invalidate(uniFixturesProvider(selected.id)),
                child: Text(_t('Retry')),
              ),
            ),
            data: (fixtures) {
              final list = _clubId == null
                  ? fixtures
                  : fixtures
                      .where((f) =>
                          f.homeClubId == _clubId || f.awayClubId == _clubId)
                      .toList();
              if (list.isEmpty) {
                return Center(
                  child: Text(_t('No fixtures for this filter.'),
                      style: Uni.body(12, color: Uni.dim)),
                );
              }
              return _grouped(list, stages);
            },
          ),
        ),
      ],
    );
  }

  Widget _grouped(List<UniFixture> fixtures, Map<String, String> stages) {
    final sorted = [...fixtures]
      ..sort((a, b) => a.kickoffAt.compareTo(b.kickoffAt));
    final groups = <String, List<UniFixture>>{};
    for (final f in sorted) {
      groups.putIfAbsent(_date(f.kickoffAt), () => []).add(f);
    }
    final wide = MediaQuery.sizeOf(context).width > 700;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
            child: Text(entry.key,
                style: Uni.num(9, color: Uni.faint)),
          ),
          if (wide)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final f in entry.value)
                  SizedBox(
                    width: (MediaQuery.sizeOf(context).width - 44) / 2,
                    child: _card(f, stages[f.id]),
                  ),
              ],
            )
          else
            for (final f in entry.value)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _card(f, stages[f.id]),
              ),
        ],
      ],
    );
  }

  Widget _card(UniFixture f, String? stage) {
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 3, 9),
      decoration: Uni.card(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${f.homeClub?.shortName ?? _t('Home team')} vs '
                        '${f.awayClub?.shortName ?? _t('Away team')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.title(11.5),
                      ),
                    ),
                    const SizedBox(width: 5),
                    _statusBadge(f),
                    if (stage != null) ...[
                      const SizedBox(width: 4),
                      _stageBadge(stage),
                    ],
                  ],
                ),
                Text(
                  '${_date(f.kickoffAt)} · ${_time(f.kickoffAt)}'
                  '${f.venue.isEmpty ? '' : ' · ${f.venue}'}'
                  '${f.played ? ' · ${f.homeGoals}–${f.awayGoals}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Uni.body(9.5, color: Uni.dim),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: _t('Match editor'),
            visualDensity: VisualDensity.compact,
            onPressed: () => context.push('/match/${f.id}/edit'),
            icon: Icon(Icons.timeline_rounded, size: 18, color: Uni.accent),
          ),
          IconButton(
            tooltip: _t('Enter final score'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _score(f),
            icon: Icon(Icons.scoreboard_outlined,
                size: 17, color: Uni.green),
          ),
          IconButton(
            tooltip: _t('Edit fixture'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _edit(
              ref.read(uniClubsProvider).value ?? const [],
              ref.read(uniGameweeksProvider).value ?? const [],
              f,
              f.gameweekId,
            ),
            icon: Icon(Icons.edit_outlined, size: 17, color: Uni.dim),
          ),
          IconButton(
            tooltip: _t('Delete fixture'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _delete(f),
            icon: Icon(Icons.delete_outline, size: 17, color: Uni.warn),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(UniFixture f) {
    final color = switch (f.status) {
      'played' => Uni.green,
      'postponed' => Uni.amber,
      'cancelled' => Uni.warn,
      _ => Uni.dim,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(_t(f.status.toUpperCase()),
          style: Uni.num(6.5, color: color)),
    );
  }

  Widget _stageBadge(String stage) {
    final (label, color) = switch (stage) {
      'lineups' => ('LINEUPS', Uni.amber),
      'live' => ('LIVE', Uni.green),
      'review' => ('REVIEW', Uni.amber),
      'published' => ('PUBLISHED', Uni.accent),
      _ => ('SCHEDULED', Uni.dim),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(label, style: Uni.num(6.5, color: color)),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: active ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: active ? Uni.accent.withValues(alpha: 0.55) : Uni.line),
          ),
          child: Text(label,
              style: Uni.num(10,
                  color: active ? Uni.accent : Uni.dim)),
        ),
      ),
    );
  }

  static String _batchOf(UniClub c) =>
      RegExp(r'\d+').firstMatch(c.name)?.group(0) ?? c.shortName;

  static String _date(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }

  static String _time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  Future<void> _edit(List<UniClub> clubs, List<UniGameweek> gws,
      UniFixture? fixture, String gwId) async {
    if (clubs.length < 2) return;
    final result = await showUniSheet<Map<String, dynamic>>(
      context: context,
      builder: (_) => _FixtureDialog(
        clubs: clubs,
        gws: gws,
        gwId: gwId,
        fixture: fixture,
      ),
    );
    if (result == null || !mounted) return;
    try {
      final db = Supabase.instance.client;
      if (fixture == null) {
        await db.from('uni_fixtures').insert(result);
      } else {
        await db.from('uni_fixtures').update(result).eq('id', fixture.id);
      }
      ref.invalidate(uniFixturesProvider);
      _snack(fixture == null ? _t('Fixture added.') : _t('Fixture updated.'));
    } on PostgrestException {
      _snack(_t('Could not save the fixture.'));
    }
  }

  Future<void> _score(UniFixture f) async {
    final home = TextEditingController(text: '${f.homeGoals ?? 0}');
    final away = TextEditingController(text: '${f.awayGoals ?? 0}');
    final ok = await showUniSheet<bool>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: '${f.homeClub?.shortName ?? _t('Home team')} vs '
            '${f.awayClub?.shortName ?? _t('Away team')}',
        subtitle: _t('Enter the final score.'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: home,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: Uni.num(18),
                decoration: InputDecoration(labelText: _t('Home team')),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('–'),
            ),
            Expanded(
              child: TextField(
                controller: away,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: Uni.num(18),
                decoration: InputDecoration(labelText: _t('Away team')),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t('Save score')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      home.dispose();
      away.dispose();
      return;
    }
    final homeGoals = int.tryParse(home.text.trim()) ?? 0;
    final awayGoals = int.tryParse(away.text.trim()) ?? 0;
    home.dispose();
    away.dispose();

    try {
      await Supabase.instance.client.from('uni_fixtures').update({
        'home_goals': homeGoals,
        'away_goals': awayGoals,
        'status': 'played',
      }).eq('id', f.id);
      ref.invalidate(uniFixturesProvider);
      _snack(_t('Final score saved.'));
    } on PostgrestException {
      _snack(_t('Could not save the score.'));
    }
  }

  Future<void> _delete(UniFixture f) async {
    final ok = await showUniConfirm(
      context,
      title: _t('Delete fixture?'),
      message: '${f.homeClub?.shortName ?? _t('Home team')} vs '
          '${f.awayClub?.shortName ?? _t('Away team')} ${_t('will be removed.')}',
      confirmLabel: _t('Delete'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await Supabase.instance.client
          .from('uni_fixtures')
          .delete()
          .eq('id', f.id);
      ref.invalidate(uniFixturesProvider);
      _snack(_t('Fixture deleted.'));
    } on PostgrestException {
      _snack(_t('Could not delete the fixture.'));
    }
  }

  void _snack(String text) {
    showUniToast(context, text);
  }
}

class _FixtureDialog extends StatefulWidget {
  const _FixtureDialog({
    required this.clubs,
    required this.gws,
    required this.gwId,
    this.fixture,
  });

  final List<UniClub> clubs;
  final List<UniGameweek> gws;
  final String gwId;
  final UniFixture? fixture;

  @override
  State<_FixtureDialog> createState() => _FixtureDialogState();
}

class _FixtureDialogState extends State<_FixtureDialog> {
  late String _gwId;
  late String _home;
  late String _away;
  late DateTime _kickoff;
  late String _status;
  late bool _played;
  final _venue = TextEditingController();
  final _homeGoals = TextEditingController();
  final _awayGoals = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final f = widget.fixture;
    _gwId = f?.gameweekId ?? widget.gwId;
    _home = f?.homeClubId ?? widget.clubs.first.id;
    _away = f?.awayClubId ??
        (widget.clubs.length > 1 ? widget.clubs[1].id : widget.clubs.first.id);
    _kickoff = f?.kickoffAt ?? _defaultKickoff();
    _status = f?.status ?? 'scheduled';
    _played = _status == 'played';
    _venue.text = f?.venue ?? 'University Stadium';
    _homeGoals.text = '${f?.homeGoals ?? 0}';
    _awayGoals.text = '${f?.awayGoals ?? 0}';
  }

  static DateTime _defaultKickoff() {
    final d = DateTime.now().add(const Duration(days: 7));
    return DateTime(d.year, d.month, d.day, 20, 0);
  }

  @override
  void dispose() {
    _venue.dispose();
    _homeGoals.dispose();
    _awayGoals.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _kickoff,
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_kickoff),
    );
    if (!mounted || time == null) return;
    setState(() => _kickoff =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editing = widget.fixture != null;
    return UniSheetFrame(
      title: editing ? s.t('Edit fixture') : s.t('Add fixture'),
      subtitle: editing
          ? s.t('Update the details or the result.')
          : s.t('Schedule a match in a gameweek.'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _gwId,
            decoration: InputDecoration(labelText: s.t('Gameweek')),
            dropdownColor: Uni.surface2,
            items: [
              for (final g in widget.gws)
                DropdownMenuItem(
                    value: g.id, child: Text('GW${g.number}')),
            ],
            onChanged: (v) => setState(() => _gwId = v ?? _gwId),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _home,
            decoration: InputDecoration(labelText: s.t('Home batch')),
            dropdownColor: Uni.surface2,
            items: [
              for (final c in widget.clubs)
                DropdownMenuItem(
                    value: c.id,
                    child: Text(
                        'B${RegExp(r'\d+').firstMatch(c.name)?.group(0) ?? c.name}')),
            ],
            onChanged: (v) => setState(() => _home = v ?? _home),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _away,
            decoration: InputDecoration(labelText: s.t('Away batch')),
            dropdownColor: Uni.surface2,
            items: [
              for (final c in widget.clubs)
                DropdownMenuItem(
                    value: c.id,
                    child: Text(
                        'B${RegExp(r'\d+').firstMatch(c.name)?.group(0) ?? c.name}')),
            ],
            onChanged: (v) => setState(() => _away = v ?? _away),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _venue,
            style: Uni.body(12.5),
            decoration: InputDecoration(labelText: s.t('Venue')),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: InputDecoration(labelText: s.t('Status')),
            dropdownColor: Uni.surface2,
            items: [
              DropdownMenuItem(
                  value: 'scheduled', child: Text(s.t('Scheduled'))),
              DropdownMenuItem(value: 'played', child: Text(s.t('Played'))),
              DropdownMenuItem(
                  value: 'postponed', child: Text(s.t('Postponed'))),
              DropdownMenuItem(
                  value: 'cancelled', child: Text(s.t('Cancelled'))),
            ],
            onChanged: (v) => setState(() {
              _status = v ?? _status;
              _played = _status == 'played';
            }),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.schedule, size: 16),
              label: Text(
                '${_kickoff.day}/${_kickoff.month}/${_kickoff.year} · '
                '${TimeOfDay.fromDateTime(_kickoff).format(context)}',
                style: Uni.body(11),
              ),
            ),
          ),
          if (_played)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _homeGoals,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: Uni.num(15),
                      decoration:
                          InputDecoration(labelText: s.t('Home goals')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _awayGoals,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      style: Uni.num(15),
                      decoration:
                          InputDecoration(labelText: s.t('Away goals')),
                    ),
                  ),
                ],
              ),
            ),
          if (_home == _away || _error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(_home == _away
                    ? s.t('Home and away must differ.')
                    : _error!,
                    style: Uni.body(10.5, color: Uni.warn)),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: _home == _away
              ? null
              : () {
                  if (widget.fixture == null) {
                    UniGameweek? gw;
                    for (final g in widget.gws) {
                      if (g.id == _gwId) {
                        gw = g;
                        break;
                      }
                    }
                    if (gw != null && _kickoff.isBefore(gw.deadline)) {
                      setState(() => _error =
                          '${s.t('Kickoff must be after the GW')}${gw!.number} ${s.t('deadline.')}');
                      return;
                    }
                  }
                  final home = int.tryParse(_homeGoals.text.trim());
                  final away = int.tryParse(_awayGoals.text.trim());
                  if (_played &&
                      (home == null ||
                          away == null ||
                          home < 0 ||
                          away < 0 ||
                          home > 99 ||
                          away > 99)) {
                    setState(() => _error = s.t(
                        'Enter both scores as whole numbers between 0 and 99.'));
                    return;
                  }
                  Navigator.of(context).pop({
                    'gameweek_id': _gwId,
                    'home_club_id': _home,
                    'away_club_id': _away,
                    'kickoff_at': _kickoff.toUtc().toIso8601String(),
                    'venue': _venue.text.trim(),
                    'status': _status,
                    'home_goals': _played ? home : null,
                    'away_goals': _played ? away : null,
                  });
                },
          child: Text(editing ? s.t('Save') : s.t('Add')),
        ),
      ],
    );
  }
}
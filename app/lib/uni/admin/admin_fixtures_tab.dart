import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

class AdminFixturesTab extends ConsumerStatefulWidget {
  const AdminFixturesTab({super.key});

  @override
  ConsumerState<AdminFixturesTab> createState() => _AdminFixturesTabState();
}

class _AdminFixturesTabState extends ConsumerState<AdminFixturesTab> {
  String? _gwId;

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
        child: Text('Create a gameweek first.', style: Uni.body(12, color: Uni.dim)),
      );
    }

    final fixturesAsync = ref.watch(uniFixturesProvider(selected.id));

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
                      child: Text('GW${g.number}',
                          style: Uni.num(10,
                              color: g.id == selected.id ? Uni.lime : Uni.dim)),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: Row(
            children: [
              Text('Fixtures · GW${selected.number}',
                  style: Uni.title(12)),
              const Spacer(),
              FilledButton.icon(
                onPressed: clubs.length < 2
                    ? null
                    : () => _add(selected, clubs),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add fixture'),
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
            loading: () => const Center(
              child: CircularProgressIndicator(color: Uni.lime),
            ),
            error: (e, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(uniFixturesProvider(selected.id)),
                child: const Text('Retry'),
              ),
            ),
            data: (fixtures) {
              if (fixtures.isEmpty) {
                return Center(
                  child: Text('No fixtures for this gameweek.',
                      style: Uni.body(12, color: Uni.dim)),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                itemCount: fixtures.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, i) {
                  final f = fixtures[i];
                  return Container(
                    padding: const EdgeInsets.fromLTRB(11, 9, 4, 9),
                    decoration: Uni.card(),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${f.homeClub?.name ?? 'Home'} vs ${f.awayClub?.name ?? 'Away'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Uni.title(11.5),
                              ),
                              Text(
                                '${_date(f.kickoffAt)} · ${_time(f.kickoffAt)}'
                                '${f.played ? ' · ${f.homeGoals}–${f.awayGoals}' : ''}',
                                style: Uni.body(9.5, color: Uni.dim),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete fixture',
                          onPressed: () => _delete(f),
                          icon: const Icon(Icons.delete_outline,
                              size: 18, color: Uni.red),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  static String _date(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]}';
  }

  static String _time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  Future<void> _add(UniGameweek gw, List<UniClub> clubs) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _FixtureDialog(gw: gw, clubs: clubs),
    );
    if (result == null || !mounted) return;
    try {
      await Supabase.instance.client.from('uni_fixtures').insert(result);
      ref.invalidate(uniFixturesProvider(gw.id));
      _snack('Fixture added.');
    } on PostgrestException {
      _snack('Could not add the fixture.');
    }
  }

  Future<void> _delete(UniFixture f) async {
    try {
      await Supabase.instance.client.from('uni_fixtures').delete().eq('id', f.id);
      ref.invalidate(uniFixturesProvider(f.gameweekId));
      _snack('Fixture deleted.');
    } on PostgrestException {
      _snack('Could not delete the fixture.');
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }
}

class _FixtureDialog extends StatefulWidget {
  const _FixtureDialog({required this.gw, required this.clubs});

  final UniGameweek gw;
  final List<UniClub> clubs;

  @override
  State<_FixtureDialog> createState() => _FixtureDialogState();
}

class _FixtureDialogState extends State<_FixtureDialog> {
  late String _home;
  late String _away;
  late DateTime _kickoff;
  final _venue = TextEditingController(text: 'University Stadium');

  @override
  void initState() {
    super.initState();
    _home = widget.clubs.first.id;
    _away = widget.clubs.length > 1 ? widget.clubs[1].id : widget.clubs.first.id;
    final d = DateTime.now().add(const Duration(days: 7));
    _kickoff = DateTime(d.year, d.month, d.day, 20, 0);
  }

  @override
  void dispose() {
    _venue.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _kickoff,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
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
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text('Add fixture · GW${widget.gw.number}',
          style: Uni.title(16)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _home,
              decoration: const InputDecoration(labelText: 'Home club'),
              dropdownColor: Uni.surface2,
              items: [
                for (final c in widget.clubs)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _home = v ?? _home),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _away,
              decoration: const InputDecoration(labelText: 'Away club'),
              dropdownColor: Uni.surface2,
              items: [
                for (final c in widget.clubs)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _away = v ?? _away),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _venue,
              style: Uni.body(12.5),
              decoration: const InputDecoration(labelText: 'Venue'),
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
            if (_home == _away)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Home and away must differ.',
                    style: Uni.body(10.5, color: Uni.red)),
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
          onPressed: _home == _away
              ? null
              : () => Navigator.of(context).pop({
                    'gameweek_id': widget.gw.id,
                    'home_club_id': _home,
                    'away_club_id': _away,
                    'kickoff_at': _kickoff.toUtc().toIso8601String(),
                    'venue': _venue.text.trim(),
                    'status': 'scheduled',
                  }),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
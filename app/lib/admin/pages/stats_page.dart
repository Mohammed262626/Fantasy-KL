import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  String? _fixtureId;
  String? _loadedFor;
  Map<String, Map<String, dynamic>> _rows = {};
  bool _busy = false;

  int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  bool _b(dynamic v) => v == true;

  Future<void> _save() async {
    if (_fixtureId == null || _rows.isEmpty || _busy) return;
    setState(() => _busy = true);
    final payload = _rows.values
        .map((r) => {
              'player_id': r['player_id'],
              'played': _b(r['played']),
              'was_starter': _b(r['was_starter']),
              'goals': _i(r['goals']),
              'own_goals': _i(r['own_goals']),
              'assists': _i(r['assists']),
              'saves': _i(r['saves']),
              'conceded': _i(r['conceded']),
              'yellow_cards': _i(r['yellow_cards']).clamp(0, 1),
              'red_cards': _i(r['red_cards']).clamp(0, 1),
              'motm': _b(r['motm']),
            })
        .toList();
    try {
      await Supabase.instance.client.rpc('admin_save_stats', params: {
        'p_fixture_id': _fixtureId,
        'p_stats': payload,
      });
      if (!mounted) return;
      adminSnack(context, 'تم حفظ إحصائيات ${payload.length} لاعب');
      ref.invalidate(adminFixtureStatsProvider(_fixtureId!));
      setState(() => _loadedFor = null);
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحفظ: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gws = ref.watch(adminGameweeksProvider).value ??
        const <Map<String, dynamic>>[];
    final gw = resolveGw(gws, ref.watch(selectedGwProvider));
    if (gw == null) {
      return const Center(
          child: Text('أضف جولة أولاً', style: TextStyle(color: K.textDim)));
    }

    final fixtures =
        ref.watch(adminFixturesProvider(gw['id'] as String)).value ??
            const <Map<String, dynamic>>[];
    final teams = ref.watch(adminTeamsProvider).value ?? const [];
    final teamName = <String, String>{
      for (final t in teams) t['id'] as String: t['name'] as String,
    };
    final names = {
      for (final f in fixtures)
        f['id'] as String:
            '${teamName[f['home_team_id']] ?? '؟'} × ${teamName[f['away_team_id']] ?? '؟'}',
    };

    final selectedFixture = _fixtureId != null && names.containsKey(_fixtureId)
        ? _fixtureId
        : (fixtures.isEmpty ? null : fixtures.first['id'] as String);
    if (selectedFixture != null && selectedFixture != _fixtureId) {
      _fixtureId = selectedFixture;
      _loadedFor = null;
    }

    final statsAsync = _fixtureId == null
        ? null
        : ref.watch(adminFixtureStatsProvider(_fixtureId!));
    final data = statsAsync?.value;
    if (data != null && _loadedFor != _fixtureId) {
      _loadedFor = _fixtureId;
      _rows = {
        for (final row in data)
          row['player_id'] as String: Map<String, dynamic>.from(row),
      };
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('إحصائيات GW${gw['number']}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            FilledButton.icon(
              onPressed: _busy || _rows.isEmpty ? null : _save,
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined, size: 18),
              label: const Text('حفظ الإحصائيات'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (fixtures.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('لا مباريات لهذه الجولة — أضف مباراة أولاً.',
                style: TextStyle(color: K.textDim), textAlign: TextAlign.center),
          )
        else
          DropdownButtonFormField<String>(
            initialValue: _fixtureId,
            decoration: adminField('المباراة'),
            items: [
              for (final f in fixtures)
                DropdownMenuItem(
                    value: f['id'] as String,
                    child: Text(names[f['id']] ?? '')),
            ],
            onChanged: (v) => setState(() {
              _fixtureId = v;
              _loadedFor = null;
              _rows = {};
            }),
          ),
        const SizedBox(height: 12),
        if (_fixtureId != null && statsAsync != null && statsAsync.isLoading && !statsAsync.hasValue)
          const Center(
              child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(color: K.cyan),
          )),
        if (_rows.isNotEmpty)
          AdminCard(
            title: 'اللاعبون (${_rows.length})',
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingTextStyle: const TextStyle(
                    fontSize: 10.5,
                    color: K.textDim,
                    fontWeight: FontWeight.w700),
                dataTextStyle: const TextStyle(fontSize: 11.5),
                columns: const [
                  DataColumn(label: Text('اللاعب')),
                  DataColumn(label: Text('لعب')),
                  DataColumn(label: Text('أساسي')),
                  DataColumn(label: Text('أهداف')),
                  DataColumn(label: Text('صناعة')),
                  DataColumn(label: Text('تصديات')),
                  DataColumn(label: Text('استقبل')),
                  DataColumn(label: Text('أصفر')),
                  DataColumn(label: Text('أحمر')),
                  DataColumn(label: Text('MOTM')),
                ],
                rows: [
                  for (final row in _rows.values)
                    DataRow(cells: [
                      DataCell(SizedBox(
                        width: 150,
                        child: Text(
                            '${row['name']} · ${teamName[row['team_id']] ?? ''}',
                            overflow: TextOverflow.ellipsis),
                      )),
                      _check(row, 'played'),
                      _check(row, 'was_starter'),
                      _num(row, 'goals'),
                      _num(row, 'assists'),
                      _num(row, 'saves'),
                      _num(row, 'conceded'),
                      _num(row, 'yellow_cards', max: 1),
                      _num(row, 'red_cards', max: 1),
                      _check(row, 'motm'),
                    ]),
                ],
              ),
            ),
          ),
        if (_fixtureId != null && _rows.isEmpty && statsAsync != null && statsAsync.hasValue)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('لا لاعبين لهذه المباراة.',
                style: TextStyle(color: K.textDim), textAlign: TextAlign.center),
          ),
      ],
    );
  }

  DataCell _check(Map<String, dynamic> row, String field) {
    return DataCell(
      Checkbox(
        value: _b(row[field]),
        visualDensity: VisualDensity.compact,
        onChanged: (v) => setState(() => row[field] = v ?? false),
      ),
    );
  }

  DataCell _num(Map<String, dynamic> row, String field, {int? max}) {
    return DataCell(
      SizedBox(
        width: 46,
        child: TextFormField(
          initialValue: _i(row[field]) == 0 ? '' : '${_i(row[field])}',
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12),
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
            contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          ),
          onChanged: (v) {
            var n = int.tryParse(v.trim()) ?? 0;
            if (max != null && n > max) n = max;
            row[field] = n;
          },
        ),
      ),
    );
  }
}
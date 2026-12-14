import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

/// Admin > Stats: enter per-player stats for the selected gameweek, then
/// calculate the gameweek. Stats are keyed by (gameweek, player) — not by
/// fixture.
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  String? _gwId;
  String? _loadedFor;
  Map<String, Map<String, dynamic>> _existing = {};
  final Map<String, Map<String, dynamic>> _edits = {};
  final Set<String> _dirty = {};
  String _search = '';
  String? _clubFilter;
  final Set<String> _positions = {};
  bool _busy = false;

  int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
  bool _b(dynamic v) => v == true;

  int _v(String id, String field) {
    final edit = _edits[id];
    if (edit != null && edit.containsKey(field)) return _i(edit[field]);
    final existing = _existing[id];
    if (existing != null) return _i(existing[field]);
    return 0;
  }

  bool _vb(String id, String field) {
    final edit = _edits[id];
    if (edit != null && edit.containsKey(field)) return _b(edit[field]);
    final existing = _existing[id];
    if (existing != null) return _b(existing[field]);
    return false;
  }

  void _set(String id, String field, Object value) {
    (_edits[id] ??= <String, dynamic>{})[field] = value;
    _dirty.add(id);
  }

  Future<void> _save(String gwId) async {
    if (_dirty.isEmpty || _busy) return;
    setState(() => _busy = true);
    final payload = _dirty
        .map((id) => {
              'gameweek_id': gwId,
              'player_id': id,
              'minutes': _v(id, 'minutes'),
              'goals': _v(id, 'goals'),
              'assists': _v(id, 'assists'),
              'clean_sheet': _vb(id, 'clean_sheet'),
              'yellow_cards': _v(id, 'yellow_cards'),
              'red_cards': _v(id, 'red_cards'),
            })
        .toList();
    try {
      await Supabase.instance.client
          .from('uni_player_stats')
          .upsert(payload, onConflict: 'gameweek_id,player_id');
      ref.invalidate(adminPlayerStatsProvider(gwId));
      if (!mounted) return;
      adminSnack(context, 'تم حفظ إحصائيات ${payload.length} لاعب');
      setState(() {
        _dirty.clear();
        _edits.clear();
        _loadedFor = null;
      });
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحفظ: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _calculate(Map<String, dynamic> gw) async {
    final recalc = gw['is_finished'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text(recalc
            ? 'إعادة احتساب GW${gw['number']}؟'
            : 'احتساب GW${gw['number']}؟'),
        content: Text(
            'تُحتسب نقاط كل لاعب من إدخالات الإحصائيات، ويُطبَّق مضاعف الكابتن والتبديل التلقائي.',
            style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(recalc ? 'إعادة الاحتساب' : 'احتساب')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final count = await Supabase.instance.client
          .rpc('uni_calculate_gameweek', params: {'p_gw': gw['id']});
      ref.invalidate(adminGameweeksProvider);
      ref.invalidate(adminPlayerStatsProvider(gw['id'] as String));
      if (!mounted) return;
      adminSnack(context,
          'تم احتساب GW${gw['number']} — ${count ?? 0} تشكيلة');
    } on PostgrestException catch (e) {
      if (mounted) {
        adminSnack(
            context,
            switch (e.message) {
              'not_admin' => 'صلاحية الأدمن مطلوبة',
              'gw_not_found' => 'هذه الجولة غير موجودة',
              _ => 'تعذر الاحتساب: ${e.message}',
            },
            error: true);
      }
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الاحتساب: $e', error: true);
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
      return Center(
          child: Text('أضف جولة أولاً', style: TextStyle(color: K.textDim)));
    }
    _gwId = gw['id'] as String;

    final clubs = ref.watch(adminClubsProvider).value ??
        const <Map<String, dynamic>>[];
    final players = ref.watch(adminPlayersProvider).value ??
        const <Map<String, dynamic>>[];
    final clubName = <String, String>{
      for (final c in clubs)
        c['id'] as String: (c['short_name'] ?? c['name'] ?? '') as String,
    };

    final statsAsync = ref.watch(adminPlayerStatsProvider(_gwId!));
    final data = statsAsync.value;
    if (data != null && _loadedFor != _gwId) {
      _loadedFor = _gwId;
      _existing = {
        for (final e in data.entries)
          e.key: Map<String, dynamic>.from(e.value),
      };
      _edits.clear();
      _dirty.clear();
    }

    final q = _search.trim().toLowerCase();
    final list = players.where((p) {
      if (q.isNotEmpty &&
          !(p['name'] ?? '').toString().toLowerCase().contains(q)) {
        return false;
      }
      if (_clubFilter != null && p['club_id'] != _clubFilter) return false;
      if (_positions.isNotEmpty && !_positions.contains(p['position'])) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final ac = _existing.containsKey(a['id']) ? 0 : 1;
        final bc = _existing.containsKey(b['id']) ? 0 : 1;
        if (ac != bc) return ac.compareTo(bc);
        return (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString());
      });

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
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _calculate(gw),
              icon: const Icon(Icons.calculate_outlined, size: 18),
              label: const Text('احتساب الجولة'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _busy || _dirty.isEmpty ? null : () => _save(_gwId!),
              icon: _busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(_dirty.isEmpty
                  ? 'حفظ الإحصائيات'
                  : 'حفظ (${_dirty.length})'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String?>(
                initialValue: _clubFilter,
                decoration: adminField('الفريق'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('كل الفرق')),
                  for (final c in clubs)
                    DropdownMenuItem(
                        value: c['id'] as String,
                        child: Text(c['name'] as String)),
                ],
                onChanged: (v) => setState(() => _clubFilter = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                decoration: adminField('بحث بالاسم'),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
            const SizedBox(width: 10),
            Text('${_existing.length} / ${players.length} مُدخَل',
                style: TextStyle(color: K.textDim, fontSize: 11.5)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('كل المراكز'),
              selected: _positions.isEmpty,
              onSelected: (_) => setState(() => _positions.clear()),
            ),
            for (final pos in const ['GK', 'DEF', 'MID', 'FWD'])
              ChoiceChip(
                label: Text(pos),
                selected: _positions.contains(pos),
                onSelected: (_) => setState(() {
                  if (!_positions.remove(pos)) _positions.add(pos);
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (statsAsync.isLoading && !statsAsync.hasValue)
          Center(
              child: Padding(
            padding: const EdgeInsets.all(24),
            child: CircularProgressIndicator(color: K.cyan),
          ))
        else
          AdminCard(
            title: 'اللاعبون (${list.length})',
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingTextStyle: TextStyle(
                    fontSize: 10.5,
                    color: K.textDim,
                    fontWeight: FontWeight.w700),
                dataTextStyle: const TextStyle(fontSize: 11.5),
                columns: const [
                  DataColumn(label: Text('اللاعب')),
                  DataColumn(label: Text('دقائق')),
                  DataColumn(label: Text('أهداف')),
                  DataColumn(label: Text('صناعة')),
                  DataColumn(label: Text('شباك نظيفة')),
                  DataColumn(label: Text('أصفر')),
                  DataColumn(label: Text('أحمر')),
                  DataColumn(label: Text('النقاط')),
                ],
                rows: [
                  for (final p in list)
                    DataRow(cells: [
                      DataCell(SizedBox(
                        width: 170,
                        child: Text(
                            '${p['name']} · ${clubName[p['club_id']] ?? ''}'
                            '${_dirty.contains(p['id']) ? ' *' : ''}',
                            overflow: TextOverflow.ellipsis),
                      )),
                      _num(p['id'] as String, 'minutes', max: 120),
                      _num(p['id'] as String, 'goals', max: 10),
                      _num(p['id'] as String, 'assists', max: 10),
                      _check(p['id'] as String, 'clean_sheet'),
                      _num(p['id'] as String, 'yellow_cards', max: 2),
                      _num(p['id'] as String, 'red_cards', max: 1),
                      DataCell(Text(
                        _existing.containsKey(p['id'])
                            ? '${_i(_existing[p['id']]!['points'])}'
                            : '—',
                        style: TextStyle(
                            color: K.primary,
                            fontWeight: FontWeight.w700),
                      )),
                    ]),
                ],
              ),
            ),
          ),
      ],
    );
  }

  DataCell _check(String id, String field) {
    return DataCell(
      Checkbox(
        value: _vb(id, field),
        visualDensity: VisualDensity.compact,
        onChanged: (v) => setState(() => _set(id, field, v ?? false)),
      ),
    );
  }

  DataCell _num(String id, String field, {int? max}) {
    return DataCell(
      SizedBox(
        width: 46,
        child: TextFormField(
          key: ValueKey(
              '$_gwId-$id-$field-${_existing[id]?['id'] ?? 'new'}'),
          initialValue: _v(id, field) == 0 ? '' : '${_v(id, field)}',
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
            setState(() => _set(id, field, n));
          },
        ),
      ),
    );
  }
}

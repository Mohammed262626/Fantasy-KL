import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/player_avatar.dart';
import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

class PlayersPage extends ConsumerStatefulWidget {
  const PlayersPage({super.key});

  @override
  ConsumerState<PlayersPage> createState() => _PlayersPageState();
}

class _PlayersPageState extends ConsumerState<PlayersPage> {
  String? _teamFilter;
  String _search = '';

  Future<void> _save(String table, Map<String, dynamic> data) async {
    final client = Supabase.instance.client;
    try {
      if (data['id'] == null) {
        final row = Map<String, dynamic>.from(data)..remove('id');
        await client.from(table).insert(row);
      } else {
        final id = data['id'];
        final row = Map<String, dynamic>.from(data)..remove('id');
        await client.from(table).update(row).eq('id', id);
      }
      ref.invalidate(adminTeamsProvider);
      ref.invalidate(adminPlayersProvider);
      if (!mounted) return;
      adminSnack(context, 'تم الحفظ');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحفظ: $e', error: true);
    }
  }

  Future<void> _teamDialog({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: existing?['name']?.toString());
    final code = TextEditingController(text: existing?['short_code']?.toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text(existing == null ? 'فريق جديد' : 'تعديل الفريق'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: name, decoration: adminField('الاسم')),
            const SizedBox(height: 10),
            TextField(
                controller: code, decoration: adminField('الرمز (3 أحرف)')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await _save('real_teams', {
        'id': existing?['id'],
        'name': name.text.trim(),
        'short_code': code.text.trim().toUpperCase(),
      });
    }
  }

  Future<void> _playerDialog(List<Map<String, dynamic>> teams,
      {Map<String, dynamic>? existing}) async {
    if (teams.isEmpty) {
      adminSnack(context, 'أضف فريقاً أولاً', error: true);
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PlayerDialog(existing: existing, teams: teams),
    );
    if (result != null) await _save('players', result);
  }

  @override
  Widget build(BuildContext context) {
    final teamsAsync = ref.watch(adminTeamsProvider);
    final playersAsync = ref.watch(adminPlayersProvider);
    if (teamsAsync.isLoading && !teamsAsync.hasValue) {
      return Center(child: CircularProgressIndicator(color: K.cyan));
    }
    final teams = teamsAsync.value ?? const <Map<String, dynamic>>[];
    final players = playersAsync.value ?? const <Map<String, dynamic>>[];
    final teamName = <String, String>{
      for (final t in teams) t['id'] as String: t['name'] as String,
    };

    final filtered = players.where((p) {
      if (_teamFilter != null && p['team_id'] != _teamFilter) return false;
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final name = (p['name'] ?? '').toString().toLowerCase();
        final team = (teamName[p['team_id']] ?? '').toLowerCase();
        if (!name.contains(q) && !team.contains(q)) return false;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('اللاعبون والفرق',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            OutlinedButton.icon(
              onPressed: () => _teamDialog(),
              icon: const Icon(Icons.shield_outlined, size: 18),
              label: const Text('فريق جديد'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => _playerDialog(teams),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('لاعب جديد'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AdminCard(
          title: 'الفرق (${teams.length})',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in teams)
                InputChip(
                  label: Text(
                      '${t['name']} (${t['short_code'] ?? ''})',
                      style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => _teamDialog(existing: t),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String?>(
                initialValue: _teamFilter,
                decoration: adminField('الفريق'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('كل الفرق')),
                  for (final t in teams)
                    DropdownMenuItem(
                        value: t['id'] as String,
                        child: Text(t['name'] as String)),
                ],
                onChanged: (v) => setState(() => _teamFilter = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                decoration: adminField('بحث بالاسم'),
                onChanged: (v) => setState(() => _search = v.trim()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AdminCard(
          title: 'اللاعبون (${filtered.length})',
          child: Column(
            children: [
              for (final p in filtered)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 42,
                        child: Text((p['position'] ?? '').toString(),
                            style: TextStyle(
                                color: K.cyan,
                                fontSize: 11,
                                fontWeight: FontWeight.w800)),
                      ),
                      Expanded(
                        child: Text(
                          '${p['name']} · ${teamName[p['team_id']] ?? '؟'}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      Text('£${(p['price'] as num?)?.toStringAsFixed(1) ?? '—'}',
                          style: TextStyle(
                              color: K.primary, fontSize: 12)),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 80,
                        child: Text((p['status'] ?? '').toString(),
                            style: TextStyle(
                                color: K.textDim, fontSize: 10.5)),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _playerDialog(teams, existing: p),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlayerDialog extends StatefulWidget {
  const _PlayerDialog({required this.teams, this.existing});

  final List<Map<String, dynamic>> teams;
  final Map<String, dynamic>? existing;

  @override
  State<_PlayerDialog> createState() => _PlayerDialogState();
}

class _PlayerDialogState extends State<_PlayerDialog> {
  final _form = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.existing?['name']?.toString());
  late final _price = TextEditingController(
      text: widget.existing?['price']?.toString() ?? '6.0');
  late String _team = (widget.existing?['team_id'] ?? widget.teams.first['id'])
      .toString();
  late String _position =
      (widget.existing?['position'] ?? 'MID').toString();
  late String _status =
      (widget.existing?['status'] ?? 'available').toString();
  late final _photo =
      TextEditingController(text: widget.existing?['photo_url']?.toString());

  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _statuses = [
    ('available', 'متاح'),
    ('injured', 'مصاب'),
    ('suspended', 'موقوف'),
    ('unavailable', 'غير متاح'),
  ];

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _photo.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      'id': widget.existing?['id'],
      'team_id': _team,
      'name': _name.text.trim(),
      'position': _position,
      'price': double.tryParse(_price.text.trim()) ?? 6.0,
      'status': _status,
      'photo_url': _photo.text.trim().isEmpty ? null : _photo.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(widget.existing == null ? 'لاعب جديد' : 'تعديل اللاعب'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: adminField('اسم اللاعب'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                ),
                const SizedBox(height: 10),
                // losing this field would wipe photos on every edit
                TextFormField(
                  controller: _photo,
                  onChanged: (_) => setState(() {}),
                  decoration: adminField('رابط الصورة (اتركه فارغاً للصورة الافتراضية)'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    PlayerAvatar(
                      name: _name.text.trim().isEmpty ? 'لاعب' : _name.text.trim(),
                      photoUrl: _photo.text.trim(),
                      batchShort: () {
                        for (final t in widget.teams) {
                          if (t['id'] == _team) {
                            return t['short_code']?.toString();
                          }
                        }
                        return null;
                      }(),
                      size: 54,
                      showJersey: true,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _photo.text.trim().isEmpty
                            ? 'بدون رابط — ستظهر الصورة الافتراضية بلون الدفعة'
                            : 'معاينة الصورة (تُخزَّن مؤقتاً على الجهاز)',
                        style: TextStyle(fontSize: 11.5, color: K.textDim),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _team,
                        decoration: adminField('الفريق'),
                        items: [
                          for (final t in widget.teams)
                            DropdownMenuItem(
                                value: t['id'] as String,
                                child: Text(t['name'] as String)),
                        ],
                        onChanged: (v) => setState(() => _team = v!),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _position,
                        decoration: adminField('المركز'),
                        items: [
                          for (final p in _positions)
                            DropdownMenuItem(value: p, child: Text(p)),
                        ],
                        onChanged: (v) => setState(() => _position = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: adminField('السعر (مليون)'),
                        validator: (v) {
                          final d = double.tryParse(v?.trim() ?? '');
                          if (d == null || d < 4 || d > 15) {
                            return 'من 4.0 إلى 15.0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _status,
                        decoration: adminField('الحالة'),
                        items: [
                          for (final (key, label) in _statuses)
                            DropdownMenuItem(
                                value: key, child: Text(label)),
                        ],
                        onChanged: (v) => setState(() => _status = v!),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }
}
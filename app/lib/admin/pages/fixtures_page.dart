import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';
import 'match_editor_page.dart';

class FixturesPage extends ConsumerStatefulWidget {
  const FixturesPage({super.key});

  @override
  ConsumerState<FixturesPage> createState() => _FixturesPageState();
}

class _FixturesPageState extends ConsumerState<FixturesPage> {
  Future<void> _edit(Map<String, dynamic>? existing,
      {required String gameweekId}) async {
    final clubs = ref.read(adminClubsProvider).value ?? const [];
    if (clubs.length < 2) {
      adminSnack(context, 'أضف فريقين على الأقل من صفحة اللاعبين', error: true);
      return;
    }
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _FixtureDialog(
        existing: existing,
        clubs: clubs,
        gameweekId: gameweekId,
      ),
    );
    if (result == null) return;
    final client = Supabase.instance.client;
    try {
      if (existing == null) {
        await client.from('uni_fixtures').insert(result);
      } else {
        await client
            .from('uni_fixtures')
            .update(result)
            .eq('id', existing['id']);
      }
      ref.invalidate(adminFixturesProvider(gameweekId));
      ref.invalidate(adminMatchStagesProvider(gameweekId));
      if (!mounted) return;
      adminSnack(context, 'تم حفظ المباراة');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحفظ: $e', error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> fx, String gameweekId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('حذف المباراة؟'),
        content: Text('سيتم حذف المباراة وأحداثها المرتبطة بها.',
            style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: K.red),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client
          .from('uni_fixtures')
          .delete()
          .eq('id', fx['id']);
      ref.invalidate(adminFixturesProvider(gameweekId));
      ref.invalidate(adminMatchStagesProvider(gameweekId));
      if (!mounted) return;
      adminSnack(context, 'تم حذف المباراة');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحذف: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gwsAsync = ref.watch(adminGameweeksProvider);
    final gws = gwsAsync.value ?? const <Map<String, dynamic>>[];
    final gw = resolveGw(gws, ref.watch(selectedGwProvider));
    final clubs = ref.watch(adminClubsProvider).value ?? const [];
    final clubName = <String, String>{
      for (final c in clubs) c['id'] as String: (c['name'] ?? '؟') as String,
    };

    if (gwsAsync.isLoading && !gwsAsync.hasValue) {
      return Center(child: CircularProgressIndicator(color: K.cyan));
    }
    if (gw == null) {
      return Center(
          child: Text('أضف جولة أولاً', style: TextStyle(color: K.textDim)));
    }

    final fixturesAsync = ref.watch(adminFixturesProvider(gw['id'] as String));
    final fixtures = fixturesAsync.value ?? const <Map<String, dynamic>>[];
    final stages =
        ref.watch(adminMatchStagesProvider(gw['id'] as String)).value ?? const {};

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('مباريات GW${gw['number']}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            FilledButton.icon(
              onPressed: () => _edit(null, gameweekId: gw['id'] as String),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('إضافة مباراة'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (fixtures.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('لا مباريات لهذه الجولة.',
                style: TextStyle(color: K.textDim), textAlign: TextAlign.center),
          ),
        for (final fx in fixtures)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: kCard(radius: KRadius.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${clubName[fx['home_club_id']] ?? '؟'} × '
                      '${clubName[fx['away_club_id']] ?? '؟'}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                  AdminBadge(adminStage(stages[fx['id']]).$1,
                      adminStage(stages[fx['id']]).$2),
                  const SizedBox(width: 8),
                  Text(
                    '${fx['status']} · ${adminDate(fx['kickoff_at'])}'
                    '${fx['home_goals'] != null ? ' · ${fx['home_goals']}-${fx['away_goals']}' : ''}',
                    style: TextStyle(color: K.textDim, fontSize: 11.5),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'محرر المباراة',
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => MatchEditorPage(
                          fixtureId: fx['id'] as String,
                          label: '${clubName[fx['home_club_id']] ?? '؟'} × '
                              '${clubName[fx['away_club_id']] ?? '؟'}',
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.timeline, size: 20),
                  ),
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: () => _edit(fx,
                        gameweekId: gw['id'] as String),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: () => _delete(fx, gw['id'] as String),
                    icon: const Icon(Icons.delete_outline, size: 20),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _FixtureDialog extends StatefulWidget {
  const _FixtureDialog(
      {this.existing, required this.clubs, required this.gameweekId});

  final Map<String, dynamic>? existing;
  final List<Map<String, dynamic>> clubs;
  final String gameweekId;

  @override
  State<_FixtureDialog> createState() => _FixtureDialogState();
}

class _FixtureDialogState extends State<_FixtureDialog> {
  final _form = GlobalKey<FormState>();
  late String _home =
      (widget.existing?['home_club_id'] ?? widget.clubs.first['id']).toString();
  late String _away =
      (widget.existing?['away_club_id'] ?? widget.clubs[1]['id']).toString();
  late String _status =
      (widget.existing?['status'] ?? 'scheduled').toString();
  late final _venue =
      TextEditingController(text: widget.existing?['venue']?.toString() ?? '');
  late final _referee =
      TextEditingController(text: widget.existing?['referee']?.toString() ?? '');
  late final _homeGoals = TextEditingController(
      text: widget.existing?['home_goals']?.toString() ?? '');
  late final _awayGoals = TextEditingController(
      text: widget.existing?['away_goals']?.toString() ?? '');
  late DateTime _kickoff =
      DateTime.tryParse(widget.existing?['kickoff_at']?.toString() ?? '')
              ?.toLocal() ??
          DateTime.now().add(const Duration(days: 1));

  static const _statuses = [
    ('scheduled', 'مجدولة'),
    ('live', 'مباشرة'),
    ('played', 'منتهية'),
    ('postponed', 'مؤجلة'),
    ('cancelled', 'ملغاة'),
  ];

  @override
  void dispose() {
    _venue.dispose();
    _referee.dispose();
    _homeGoals.dispose();
    _awayGoals.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _kickoff,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_kickoff));
    if (time == null) return;
    setState(() => _kickoff = DateTime(
        date.year, date.month, date.day, time.hour, time.minute));
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    if (_home == _away) {
      adminSnack(context, 'لا يمكن أن يتقابل فريق مع نفسه', error: true);
      return;
    }
    Navigator.pop(context, {
      'gameweek_id': widget.gameweekId,
      'home_club_id': _home,
      'away_club_id': _away,
      'kickoff_at': _kickoff.toUtc().toIso8601String(),
      'venue': _venue.text.trim().isEmpty ? null : _venue.text.trim(),
      'referee': _referee.text.trim().isEmpty ? null : _referee.text.trim(),
      'status': _status,
      'home_goals': int.tryParse(_homeGoals.text.trim()),
      'away_goals': int.tryParse(_awayGoals.text.trim()),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(
          widget.existing == null ? 'مباراة جديدة' : 'تعديل المباراة'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _home,
                        decoration: adminField('الفريق المضيف'),
                        items: [
                          for (final t in widget.clubs)
                            DropdownMenuItem(
                                value: t['id'] as String,
                                child: Text(t['name'] as String)),
                        ],
                        onChanged: (v) => setState(() => _home = v!),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _away,
                        decoration: adminField('الفريق الضيف'),
                        items: [
                          for (final t in widget.clubs)
                            DropdownMenuItem(
                                value: t['id'] as String,
                                child: Text(t['name'] as String)),
                        ],
                        onChanged: (v) => setState(() => _away = v!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: adminField('الحالة'),
                  items: [
                    for (final (key, label) in _statuses)
                      DropdownMenuItem(value: key, child: Text(label)),
                  ],
                  onChanged: (v) => setState(() => _status = v!),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: _pick,
                  child: InputDecorator(
                    decoration: adminField('وقت الانطلاق'),
                    child: Row(
                      children: [
                        Expanded(child: Text(adminDate(_kickoff))),
                        Icon(Icons.edit_calendar_outlined,
                            size: 18, color: K.textDim),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                        child: TextFormField(
                            controller: _venue, decoration: adminField('الملعب'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: TextFormField(
                            controller: _referee,
                            decoration: adminField('الحكم'))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                        child: TextFormField(
                            controller: _homeGoals,
                            keyboardType: TextInputType.number,
                            decoration: adminField('أهداف المضيف'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: TextFormField(
                            controller: _awayGoals,
                            keyboardType: TextInputType.number,
                            decoration: adminField('أهداف الضيف'))),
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

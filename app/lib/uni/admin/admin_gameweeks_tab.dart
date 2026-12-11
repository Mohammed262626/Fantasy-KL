import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';

/// Admin > GWs: create, edit, delete, set current, finish, lock.
class AdminGameweeksTab extends ConsumerWidget {
  const AdminGameweeksTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Row(
            children: [
              Text('${gws.length} ${s.t('gameweeks')}',
                  style: Uni.num(9, color: Uni.faint)),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => _create(context, ref, gws),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(s.t('New GW')),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = MediaQuery.sizeOf(context).width > 700 ? 2 : 1;
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: 104,
                  mainAxisSpacing: 7,
                  crossAxisSpacing: 8,
                ),
                itemCount: gws.length,
                itemBuilder: (context, i) => _card(context, ref, gws[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, UniGameweek gw) {
    final s = AppStrings.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: Uni.card(
        color: gw.isCurrent ? Uni.accent.withValues(alpha: 0.06) : Uni.surface,
        border: gw.isCurrent ? Uni.accent.withValues(alpha: 0.4) : Uni.line,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Uni.surface2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Uni.line),
            ),
            child: Text('${gw.number}',
                style: Uni.num(15, color: Uni.accent)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('${s.t('Gameweek')} ${gw.number}', style: Uni.title(12.5)),
                Text(_deadline(gw.deadline),
                    style: Uni.body(9.5, color: Uni.dim)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (gw.isCurrent) _badge(s.t('CURRENT'), Uni.accent),
                    if (gw.isFinished) _badge(s.t('FINISHED'), Uni.green),
                    if (!gw.isCurrent && !gw.isFinished)
                      _badge(s.t('UPCOMING'), Uni.dim),
                    if (gw.transfersLocked) ...[
                      const SizedBox(width: 5),
                      _badge(s.t('LOCKED'), Uni.amber),
                    ],
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: s.t('Gameweek actions'),
            color: Uni.surface2,
            icon: Icon(Icons.more_vert, size: 19, color: Uni.dim),
            onSelected: (v) => _action(context, ref, gw, v),
            itemBuilder: (context) => [
              _item('edit', Icons.edit_outlined, s.t('Edit')),
              if (!gw.isCurrent && !gw.isFinished)
                _item('current', Icons.play_circle_outline, s.t('Set current')),
              _item(
                'finished',
                gw.isFinished ? Icons.replay : Icons.flag_outlined,
                gw.isFinished ? s.t('Reopen') : s.t('Mark finished'),
              ),
              _item(
                'lock',
                gw.transfersLocked ? Icons.lock_open : Icons.lock_outline,
                gw.transfersLocked
                    ? s.t('Unlock transfers')
                    : s.t('Lock transfers'),
              ),
              _item('delete', Icons.delete_outline, s.t('Delete'),
                  color: Uni.warn),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _item(String value, IconData icon, String label,
      {Color? color}) {
    return PopupMenuItem(
      value: value,
      height: 42,
      child: Row(
        children: [
          Icon(icon, size: 17, color: color ?? Uni.dim),
          const SizedBox(width: 8),
          Text(label,
              style: Uni.body(12, color: color ?? Uni.text)),
        ],
      ),
    );
  }

  Widget _badge(String label, Color color) => Container(
        margin: const EdgeInsetsDirectional.only(end: 4),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(label, style: Uni.num(7, color: color)),
      );

  static String _deadline(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year} · $h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  Future<void> _action(BuildContext context, WidgetRef ref, UniGameweek gw,
      String action) async {
    switch (action) {
      case 'edit':
        await _edit(context, ref, gw);
      case 'current':
        await _makeCurrent(context, ref, gw);
      case 'finished':
        await _setFinished(context, ref, gw, !gw.isFinished);
      case 'lock':
        await _setLocked(context, ref, gw, !gw.transfersLocked);
      case 'delete':
        await _delete(context, ref, gw);
    }
  }

  Future<void> _create(
      BuildContext context, WidgetRef ref, List<UniGameweek> gws) async {
    final next = gws.isEmpty ? 1 : (gws.last.number + 1);
    await _openDialog(context, ref, next: next);
  }

  Future<void> _edit(
      BuildContext context, WidgetRef ref, UniGameweek gw) async {
    await _openDialog(context, ref, next: gw.number, existing: gw);
  }

  Future<void> _openDialog(
    BuildContext context,
    WidgetRef ref, {
    required int next,
    UniGameweek? existing,
  }) async {
    final result = await showUniSheet<({int number, DateTime deadline})>(
      context: context,
      builder: (_) => _GwDialog(next: next, existing: existing),
    );
    if (result == null || !context.mounted) return;

    final noCurrent = existing == null &&
        (ref.read(uniGameweeksProvider).value ?? const <UniGameweek>[])
            .every((g) => !g.isCurrent);
    try {
      final payload = {
        'number': result.number,
        'deadline': result.deadline.toUtc().toIso8601String(),
      };
      if (existing == null) {
        await Supabase.instance.client
            .from('uni_gameweeks')
            .insert({...payload, 'is_current': noCurrent, 'is_finished': false});
      } else {
        await Supabase.instance.client
            .from('uni_gameweeks')
            .update(payload)
            .eq('id', existing.id);
      }
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      if (context.mounted) {
        _snack(
            context,
            existing == null
                ? AppStrings.of(context).t('Gameweek created.')
                : AppStrings.of(context).t('Gameweek updated.'));
      }
    } on PostgrestException catch (e) {
      if (context.mounted) {
        _snack(
            context,
            e.message.contains('duplicate') || e.code == '23505'
                ? AppStrings.of(context).t('That gameweek number already exists.')
                : AppStrings.of(context).t('Could not save the gameweek.'));
      }
    }
  }

  Future<void> _makeCurrent(
      BuildContext context, WidgetRef ref, UniGameweek gw) async {
    final db = Supabase.instance.client;
    try {
      await db
          .from('uni_gameweeks')
          .update({'is_current': false}).eq('is_current', true);
      await db
          .from('uni_gameweeks')
          .update({'is_current': true}).eq('id', gw.id);
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      if (context.mounted) {
        _snack(context,
            '${AppStrings.of(context).t('Gameweek')} ${gw.number} ${AppStrings.of(context).t('is now current.')}');
      }
    } on PostgrestException {
      if (context.mounted) {
        _snack(context, AppStrings.of(context).t('Could not open that gameweek.'));
      }
    }
  }

  Future<void> _setFinished(
      BuildContext context, WidgetRef ref, UniGameweek gw, bool value) async {
    try {
      await Supabase.instance.client.from('uni_gameweeks').update({
        'is_finished': value,
        if (value) 'is_current': false,
      }).eq('id', gw.id);
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      if (context.mounted) {
        _snack(context,
            value
                ? AppStrings.of(context).t('Gameweek marked finished.')
                : AppStrings.of(context).t('Gameweek reopened.'));
      }
    } on PostgrestException {
      if (context.mounted) {
        _snack(context, AppStrings.of(context).t('Could not update the gameweek.'));
      }
    }
  }

  Future<void> _setLocked(
      BuildContext context, WidgetRef ref, UniGameweek gw, bool value) async {
    try {
      await Supabase.instance.client
          .from('uni_gameweeks')
          .update({'transfers_locked': value}).eq('id', gw.id);
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      if (context.mounted) {
        _snack(context,
            value
                ? AppStrings.of(context).t('Transfers locked.')
                : AppStrings.of(context).t('Transfers unlocked.'));
      }
    } on PostgrestException {
      if (context.mounted) {
        _snack(context, AppStrings.of(context).t('Could not update the lock.'));
      }
    }
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, UniGameweek gw) async {
    final db = Supabase.instance.client;
    var fixtures = 0;
    var stats = 0;
    try {
      final f = await db
          .from('uni_fixtures')
          .select('id')
          .eq('gameweek_id', gw.id);
      final s = await db
          .from('uni_player_stats')
          .select('id')
          .eq('gameweek_id', gw.id);
      fixtures = f.length;
      stats = s.length;
    } catch (_) {
      // Counts are a convenience; deletion still requires confirmation.
    }
    if (!context.mounted) return;

    final hasData = fixtures > 0 || stats > 0;
    final s = AppStrings.of(context);
    final ok = await showUniConfirm(
      context,
      title: '${s.t('Delete Gameweek')} ${gw.number}?',
      message: hasData
          ? '${s.t('This gameweek has')} $fixtures ${s.t('fixture(s) and')} $stats ${s.t('stat line(s). Deleting removes all of that data too.')}'
          : s.t('This gameweek has no fixtures or stats yet.'),
      confirmLabel:
          hasData ? s.t('Delete with all data') : s.t('Delete'),
      danger: true,
    );
    if (!ok || !context.mounted) return;

    try {
      await db.from('uni_gameweeks').delete().eq('id', gw.id);
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      ref.invalidate(uniFixturesProvider);
      ref.invalidate(uniPlayerStatsProvider);
      if (context.mounted) {
        _snack(context, AppStrings.of(context).t('Gameweek deleted.'));
      }
    } on PostgrestException {
      if (context.mounted) {
        _snack(context, AppStrings.of(context).t('Could not delete the gameweek.'));
      }
    }
  }

  void _snack(BuildContext context, String text) {
    showUniToast(context, text);
  }
}

class _GwDialog extends StatefulWidget {
  const _GwDialog({required this.next, this.existing});

  final int next;
  final UniGameweek? existing;

  @override
  State<_GwDialog> createState() => _GwDialogState();
}

class _GwDialogState extends State<_GwDialog> {
  late final TextEditingController _number;
  late DateTime _deadline;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _number = TextEditingController(text: '${existing?.number ?? widget.next}');
    if (existing != null) {
      _deadline = existing.deadline;
    } else {
      final d = DateTime.now().add(const Duration(days: 7));
      _deadline = DateTime(d.year, d.month, d.day, 20, 0);
    }
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() => _deadline = DateTime(
        picked.year, picked.month, picked.day, _deadline.hour, _deadline.minute));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deadline),
    );
    if (picked == null) return;
    setState(() => _deadline = DateTime(_deadline.year, _deadline.month,
        _deadline.day, picked.hour, picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editing = widget.existing != null;
    return UniSheetFrame(
      title: editing ? s.t('Edit gameweek') : s.t('Create gameweek'),
      subtitle: editing
          ? s.t('Change the number or the deadline.')
          : s.t('A new gameweek opens for the squad market.'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _number,
            keyboardType: TextInputType.number,
            style: Uni.num(14),
            decoration: InputDecoration(
              labelText: s.t('Number'),
              errorText: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event, size: 16),
                  label: Text('${_deadline.day}/${_deadline.month}/${_deadline.year}',
                      style: Uni.body(11)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule, size: 16),
                  label: Text(TimeOfDay.fromDateTime(_deadline).format(context),
                      style: Uni.body(11)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(s.t('All times are local; stored as UTC.'),
                style: Uni.body(9.5, color: Uni.faint)),
          ),
          if (_deadline.isBefore(DateTime.now())) ...[
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                s.t('This deadline is in the past — the gameweek will start locked.'),
                style: Uni.body(9.5, color: Uni.amber),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(_number.text.trim());
            if (n == null || n < 1) {
              setState(
                  () => _error = s.t('Enter a whole number of 1 or more.'));
              return;
            }
            Navigator.of(context).pop((number: n, deadline: _deadline));
          },
          child: Text(editing ? s.t('Save') : s.t('Create')),
        ),
      ],
    );
  }
}
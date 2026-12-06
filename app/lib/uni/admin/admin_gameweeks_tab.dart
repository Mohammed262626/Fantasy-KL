import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

class AdminGameweeksTab extends ConsumerWidget {
  const AdminGameweeksTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gws = ref.watch(uniGameweeksProvider).value ?? const <UniGameweek>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Row(
            children: [
              Text('${gws.length} gameweeks', style: Uni.num(9, color: Uni.faint)),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => _create(context, ref, gws),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New GW'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
            itemCount: gws.length,
            separatorBuilder: (_, _) => const SizedBox(height: 7),
            itemBuilder: (context, i) {
              final gw = gws[i];
              return Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: Uni.card(
                  color: gw.isCurrent
                      ? Uni.lime.withValues(alpha: 0.06)
                      : Uni.surface,
                  border: gw.isCurrent ? Uni.lime.withValues(alpha: 0.4) : Uni.line,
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
                          style: Uni.num(15, color: Uni.lime)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gameweek ${gw.number}', style: Uni.title(12.5)),
                          Text(_deadline(gw.deadline),
                              style: Uni.body(9.5, color: Uni.dim)),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (gw.isCurrent) _badge('CURRENT', Uni.lime),
                              if (gw.isFinished) ...[
                                const SizedBox(width: 5),
                                _badge('FINISHED', Uni.green),
                              ],
                              if (!gw.isCurrent && !gw.isFinished) ...[
                                const SizedBox(width: 5),
                                _badge('UPCOMING', Uni.dim),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (!gw.isCurrent && !gw.isFinished)
                      TextButton(
                        onPressed: () => _makeCurrent(context, ref, gw),
                        child: const Text('Set current'),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _badge(String label, Color color) => Container(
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

  Future<void> _create(
      BuildContext context, WidgetRef ref, List<UniGameweek> gws) async {
    final next = gws.isEmpty ? 1 : (gws.last.number + 1);
    final result = await showDialog<({int number, DateTime deadline})>(
      context: context,
      builder: (_) => _GwDialog(next: next),
    );
    if (result == null || !context.mounted) return;

    final noCurrent = gws.every((g) => !g.isCurrent);
    try {
      await Supabase.instance.client.from('uni_gameweeks').insert({
        'number': result.number,
        'deadline': result.deadline.toUtc().toIso8601String(),
        'is_current': noCurrent,
        'is_finished': false,
      });
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      if (context.mounted) _snack(context, 'Gameweek ${result.number} created.');
    } on PostgrestException catch (e) {
      if (context.mounted) {
        _snack(
            context,
            e.message.contains('duplicate') || e.code == '23505'
                ? 'That gameweek number already exists.'
                : 'Could not create the gameweek.');
      }
    }
  }

  Future<void> _makeCurrent(
      BuildContext context, WidgetRef ref, UniGameweek gw) async {
    final db = Supabase.instance.client;
    try {
      await db.from('uni_gameweeks').update({'is_current': false}).eq('is_current', true);
      await db.from('uni_gameweeks').update({'is_current': true}).eq('id', gw.id);
      ref.invalidate(uniGameweeksProvider);
      ref.invalidate(uniCurrentGameweekProvider);
      if (context.mounted) _snack(context, 'Gameweek ${gw.number} is now current.');
    } on PostgrestException {
      if (context.mounted) _snack(context, 'Could not open that gameweek.');
    }
  }

  void _snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }
}

class _GwDialog extends StatefulWidget {
  const _GwDialog({required this.next});

  final int next;

  @override
  State<_GwDialog> createState() => _GwDialogState();
}

class _GwDialogState extends State<_GwDialog> {
  late final TextEditingController _number;
  late DateTime _deadline;

  @override
  void initState() {
    super.initState();
    _number = TextEditingController(text: '${widget.next}');
    final d = DateTime.now().add(const Duration(days: 7));
    _deadline = DateTime(d.year, d.month, d.day, 20, 0);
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
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text('Create gameweek', style: Uni.title(17)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _number,
            keyboardType: TextInputType.number,
            style: Uni.num(14),
            decoration: const InputDecoration(labelText: 'Number'),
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
          Text('All times are local; stored as UTC.',
              style: Uni.body(9.5, color: Uni.faint)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(_number.text.trim());
            if (n == null || n < 1) return;
            Navigator.of(context).pop((number: n, deadline: _deadline));
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
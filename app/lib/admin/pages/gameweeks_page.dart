import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

class GameweeksPage extends ConsumerWidget {
  const GameweeksPage({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref,
      {Map<String, dynamic>? existing}) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GwFormDialog(existing: existing),
    );
    if (result == null) return;
    final client = Supabase.instance.client;
    try {
      if (existing == null) {
        await client.from('gameweeks').insert(result);
      } else {
        await client
            .from('gameweeks')
            .update(result)
            .eq('id', existing['id']);
      }
      ref.invalidate(adminGameweeksProvider);
      if (!context.mounted) return;
      adminSnack(context, 'تم حفظ الجولة');
    } catch (e) {
      if (context.mounted) adminSnack(context, 'تعذر الحفظ: $e', error: true);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref,
      Map<String, dynamic> gw) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text('حذف GW${gw['number']}؟'),
        content: const Text('سيتم حذف الجولة ومبارياتها ونتائجها.',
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
          .from('gameweeks')
          .delete()
          .eq('id', gw['id']);
      ref.invalidate(adminGameweeksProvider);
      if (!context.mounted) return;
      adminSnack(context, 'تم حذف الجولة');
    } catch (e) {
      if (context.mounted) adminSnack(context, 'تعذر الحذف: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gwsAsync = ref.watch(adminGameweeksProvider);
    if (gwsAsync.isLoading && !gwsAsync.hasValue) {
      return const Center(child: CircularProgressIndicator(color: K.cyan));
    }
    final gws = gwsAsync.value ?? const <Map<String, dynamic>>[];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('إدارة الجولات',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            FilledButton.icon(
              onPressed: () => _edit(context, ref),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('إضافة جولة'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        for (final gw in gws)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: kCard(radius: KRadius.lg),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: K.badgeBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${gw['number']}',
                        style: const TextStyle(
                            color: K.primary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${gw['title']}'
                            '${gw['is_published'] == true ? ' · منشورة' : ''}',
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(
                          'البداية ${adminDate(gw['starts_at'])} · '
                          'الديدلاين ${adminDate(gw['deadline_at'])} · '
                          'انتقالات مجانية ${gw['lock_free_transfers'] ?? 1}',
                          style: const TextStyle(
                              color: K.textDim, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: () => _edit(context, ref, existing: gw),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: gw['is_published'] == true
                        ? null
                        : () => _delete(context, ref, gw),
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

class _GwFormDialog extends StatefulWidget {
  const _GwFormDialog({this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<_GwFormDialog> createState() => _GwFormDialogState();
}

class _GwFormDialogState extends State<_GwFormDialog> {
  late final _number = TextEditingController(
      text: widget.existing?['number']?.toString() ?? '');
  late final _title = TextEditingController(
      text: widget.existing?['title']?.toString() ?? 'جولة جديدة');
  late final _free = TextEditingController(
      text: widget.existing?['lock_free_transfers']?.toString() ?? '1');
  late DateTime _starts = _parse(widget.existing?['starts_at']) ??
      DateTime.now().add(const Duration(days: 1));
  late DateTime _deadline = _parse(widget.existing?['deadline_at']) ??
      DateTime.now().add(const Duration(days: 2));
  final _form = GlobalKey<FormState>();

  static DateTime? _parse(dynamic v) =>
      v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

  @override
  void dispose() {
    _number.dispose();
    _title.dispose();
    _free.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      'number': int.parse(_number.text.trim()),
      'title': _title.text.trim(),
      'starts_at': _starts.toUtc().toIso8601String(),
      'deadline_at': _deadline.toUtc().toIso8601String(),
      'lock_free_transfers': int.tryParse(_free.text.trim()) ?? 1,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(widget.existing == null ? 'جولة جديدة' : 'تعديل الجولة'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _number,
                        keyboardType: TextInputType.number,
                        decoration: adminField('رقم الجولة'),
                        validator: (v) =>
                            int.tryParse(v?.trim() ?? '') == null
                                ? 'رقم صحيح مطلوب'
                                : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _free,
                        keyboardType: TextInputType.number,
                        decoration: adminField('انتقالات مجانية'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _title,
                  decoration: adminField('عنوان الجولة'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                ),
                const SizedBox(height: 14),
                _DateTimeField(
                  label: 'وقت البداية',
                  value: _starts,
                  onTap: () async {
                    final picked = await _pick(_starts);
                    if (picked != null) setState(() => _starts = picked);
                  },
                ),
                const SizedBox(height: 8),
                _DateTimeField(
                  label: 'الديدلاين',
                  value: _deadline,
                  onTap: () async {
                    final picked = await _pick(_deadline);
                    if (picked != null) setState(() => _deadline = picked);
                  },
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

class _DateTimeField extends StatelessWidget {
  const _DateTimeField(
      {required this.label, required this.value, required this.onTap});

  final String label;
  final DateTime value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: adminField(label),
        child: Row(
          children: [
            Expanded(child: Text(adminDate(value))),
            const Icon(Icons.edit_calendar_outlined,
                size: 18, color: K.textDim),
          ],
        ),
      ),
    );
  }
}
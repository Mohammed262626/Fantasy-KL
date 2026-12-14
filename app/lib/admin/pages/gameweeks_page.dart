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
    final gws = ref.read(adminGameweeksProvider).value ?? const [];
    final next = existing == null
        ? (gws.isEmpty
            ? 1
            : (gws.map((g) => (g['number'] as num?)?.toInt() ?? 0).reduce(
                    (a, b) => a > b ? a : b) +
                1))
        : (existing['number'] as num?)?.toInt() ?? 1;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _GwFormDialog(existing: existing, next: next),
    );
    if (result == null) return;
    final client = Supabase.instance.client;
    try {
      if (existing == null) {
        final noCurrent =
            gws.every((g) => g['is_current'] != true);
        await client.from('uni_gameweeks').insert({
          ...result,
          'is_current': noCurrent,
          'is_finished': false,
        });
      } else {
        await client
            .from('uni_gameweeks')
            .update(result)
            .eq('id', existing['id']);
      }
      ref.invalidate(adminGameweeksProvider);
      if (!context.mounted) return;
      adminSnack(context, 'تم حفظ الجولة');
    } on PostgrestException catch (e) {
      if (context.mounted) {
        adminSnack(
            context,
            e.code == '23505'
                ? 'رقم الجولة موجود مسبقاً'
                : 'تعذر الحفظ: ${e.message}',
            error: true);
      }
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref,
      Map<String, dynamic> gw) async {
    var fixtures = 0;
    var stats = 0;
    try {
      final f = await Supabase.instance.client
          .from('uni_fixtures')
          .select('id')
          .eq('gameweek_id', gw['id']);
      final s = await Supabase.instance.client
          .from('uni_player_stats')
          .select('id')
          .eq('gameweek_id', gw['id']);
      fixtures = f.length;
      stats = s.length;
    } catch (_) {
      // Counts are a convenience; deletion still needs confirmation.
    }
    if (!context.mounted) return;

    final hasData = fixtures > 0 || stats > 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text('حذف GW${gw['number']}؟'),
        content: Text(
          hasData
              ? 'تحتوي الجولة على $fixtures مباراة و $stats سطر إحصائيات. الحذف يزيلها كلها.'
              : 'الجولة لا تحتوي على مباريات أو إحصائيات بعد.',
          style: TextStyle(color: K.textDim),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: K.red),
              child: Text(hasData ? 'حذف مع كل البيانات' : 'حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client
          .from('uni_gameweeks')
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
      return Center(child: CircularProgressIndicator(color: K.cyan));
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
                        style: TextStyle(
                            color: K.primary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('الجولة ${gw['number']}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            if (gw['is_current'] == true)
                              AdminBadge('حالية', K.cyan),
                            if (gw['is_finished'] == true)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(start: 4),
                                child: AdminBadge('منتهية', K.emerald),
                              ),
                            if (gw['transfers_locked'] == true)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(start: 4),
                                child: AdminBadge('انتقالات مقفلة', K.red),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'الديدلاين ${adminDate(gw['deadline'])}',
                          style: TextStyle(color: K.textDim, fontSize: 11.5),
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
                    onPressed: () => _delete(context, ref, gw),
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
  const _GwFormDialog({this.existing, required this.next});

  final Map<String, dynamic>? existing;
  final int next;

  @override
  State<_GwFormDialog> createState() => _GwFormDialogState();
}

class _GwFormDialogState extends State<_GwFormDialog> {
  late final _number = TextEditingController(
      text: widget.existing?['number']?.toString() ?? '${widget.next}');
  late DateTime _deadline = _parse(widget.existing?['deadline']) ??
      DateTime.now().add(const Duration(days: 2));
  final _form = GlobalKey<FormState>();

  static DateTime? _parse(dynamic v) =>
      v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

  @override
  void dispose() {
    _number.dispose();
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
      'deadline': _deadline.toUtc().toIso8601String(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(widget.existing == null ? 'جولة جديدة' : 'تعديل الجولة'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _number,
                  keyboardType: TextInputType.number,
                  decoration: adminField('رقم الجولة'),
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 0) return 'رقم صحيح أكبر من صفر';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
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
            Icon(Icons.edit_calendar_outlined,
                size: 18, color: K.textDim),
          ],
        ),
      ),
    );
  }
}

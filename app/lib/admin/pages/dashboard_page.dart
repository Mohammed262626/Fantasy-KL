import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool _busy = false;

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: Text(title),
        content: Text(body, style: const TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تأكيد')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _publish(Map<String, dynamic> gw) async {
    final ok = await _confirm(
      'نشر الجولة ${gw['number']}؟',
      'سيتم احتساب النقاط وتثبيت النتائج نهائياً. لا يمكن التراجع.',
    );
    if (!ok || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'publish-gameweek',
        body: {'gameweekId': gw['id']},
      );
      final data = res.data;
      final processed = data is Map ? data['entriesProcessed'] : null;
      if (!mounted) return;
      adminSnack(context, 'تم نشر الجولة — $processed فريق');
      ref.invalidate(adminGameweeksProvider);
      ref.invalidate(adminEntryCountProvider);
    } catch (e) {
      if (mounted) adminSnack(context, 'فشل النشر: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleMarket(Map<String, dynamic> gw, bool open) async {
    final ok = await _confirm(
      open ? 'إغلاق سوق الانتقالات؟' : 'فتح سوق الانتقالات؟',
      open
          ? 'سيُقفل تعديل التشكيلات والانتقالات لهذه الجولة.'
          : 'سيُفتح التعديل لمدة ٧ أيام من الآن.',
    );
    if (!ok) return;
    final deadline = open
        ? DateTime.now().toUtc().subtract(const Duration(minutes: 1))
        : DateTime.now().toUtc().add(const Duration(days: 7));
    try {
      await Supabase.instance.client
          .from('gameweeks')
          .update({'deadline_at': deadline.toIso8601String()})
          .eq('id', gw['id']);
      ref.invalidate(adminGameweeksProvider);
      if (!mounted) return;
      adminSnack(context, open ? 'تم إغلاق السوق' : 'تم فتح السوق');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر التحديث: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gwsAsync = ref.watch(adminGameweeksProvider);
    final entriesAsync = ref.watch(adminEntryCountProvider);

    if (gwsAsync.isLoading && !gwsAsync.hasValue) {
      return const Center(child: CircularProgressIndicator(color: K.cyan));
    }

    final gws = gwsAsync.value ?? const <Map<String, dynamic>>[];
    final selectedId = ref.watch(selectedGwProvider);
    final gw = resolveGw(gws, selectedId);
    final entries = entriesAsync.value ?? 0;

    if (gw == null) {
      return const Center(
          child: Text('لا توجد جولات بعد — أضف جولة من صفحة الجولات',
              style: TextStyle(color: K.textDim)));
    }

    final deadline =
        DateTime.tryParse((gw['deadline_at'] ?? '').toString())?.toLocal();
    final open = deadline != null && deadline.isAfter(DateTime.now());
    final published = gw['is_published'] == true;
    final fixturesAsync = ref.watch(adminFixturesProvider(gw['id'] as String));
    final fixtures = fixturesAsync.value?.length ?? 0;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: gw['id'] as String,
                decoration: adminField('الجولة'),
                items: [
                  for (final g in gws)
                    DropdownMenuItem(
                      value: g['id'] as String,
                      child: Text('GW${g['number']} · ${g['title']}'
                          '${g['is_published'] == true ? ' (منشورة)' : ''}'),
                    ),
                ],
                onChanged: (v) =>
                    ref.read(selectedGwProvider.notifier).select(v),
              ),
            ),
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'تحديث',
              onPressed: () {
                ref.invalidate(adminGameweeksProvider);
                ref.invalidate(adminEntryCountProvider);
                ref.invalidate(adminFixturesProvider(gw['id'] as String));
              },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'المدربون المسجلون',
                value: '$entries',
                icon: Icons.groups_outlined,
              ),
            ),
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'مباريات الجولة',
                value: '$fixtures',
                icon: Icons.sports_soccer,
                accent: K.sky,
              ),
            ),
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'حالة النشر',
                value: published ? 'منشورة' : 'غير منشورة',
                icon: published ? Icons.verified : Icons.pending_actions,
                accent: published ? K.emerald : K.amber,
              ),
            ),
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'الديدلاين',
                value: adminDate(gw['deadline_at']),
                icon: Icons.schedule,
                accent: open ? K.cyan : K.red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AdminCard(
          title: 'إجراءات الجولة ${gw['number']}',
          trailing: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : null,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: _busy || published ? null : () => _publish(gw),
                style: FilledButton.styleFrom(
                  backgroundColor: K.emerald,
                  foregroundColor: K.canvas,
                ),
                icon: const Icon(Icons.publish, size: 18),
                label: const Text('احتساب ونشر النقاط'),
              ),
              OutlinedButton.icon(
                onPressed: _busy || published
                    ? null
                    : () => _toggleMarket(gw, open),
                icon: Icon(open ? Icons.lock_outline : Icons.lock_open),
                label: Text(open ? 'إغلاق السوق وقفل التشكيلات' : 'فتح السوق'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminCard(
          title: 'ملاحظات',
          child: Text(
            published
                ? 'هذه الجولة منشورة — النتائج مثبتة ولا تُعاد إلا بتدخل مباشر في قاعدة البيانات.'
                : (open
                    ? 'السوق مفتوح: المدربون يعدّلون التشكيلات حتى ${adminDate(gw['deadline_at'])}.'
                    : 'السوق مغلق: لا يمكن تعديل التشكيلات. يمكنك احتساب النقاط الآن.'),
            style: const TextStyle(color: K.textDim, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}

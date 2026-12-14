import 'dart:async';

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
        content: Text(body, style: TextStyle(color: K.textDim)),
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

  void _invalidateAll(String gwId) {
    ref.invalidate(adminGameweeksProvider);
    ref.invalidate(adminManagerCountProvider);
    ref.invalidate(adminSquadCountProvider);
    ref.invalidate(adminFixturesProvider(gwId));
    ref.invalidate(adminMatchStagesProvider(gwId));
    ref.invalidate(adminPlayerStatsProvider(gwId));
  }

  Future<void> _calculate(Map<String, dynamic> gw) async {
    final recalc = gw['is_finished'] == true;
    final ok = await _confirm(
      recalc ? 'إعادة احتساب GW${gw['number']}؟' : 'احتساب GW${gw['number']}؟',
      recalc
          ? 'النتائج موجودة مسبقاً. إعادة الاحتساب تستبدلها بأحدث الإحصائيات؛ التقويم والانتقالات المجانية لا تتغير.'
          : 'تُحتسب نقاط كل لاعب من إدخالات الإحصائيات، ويُطبَّق مضاعف الكابتن والتبديل التلقائي، ثم تُحفظ نتائج التشكيلات.',
    );
    if (!ok || _busy) return;
    setState(() => _busy = true);
    try {
      final count = await Supabase.instance.client
          .rpc('uni_calculate_gameweek', params: {'p_gw': gw['id']});
      _invalidateAll(gw['id'] as String);
      if (!mounted) return;
      adminSnack(context,
          'تم احتساب GW${gw['number']} — ${count ?? 0} تشكيلة');
      unawaited(_pushResults(gw['id'] as String));
    } on PostgrestException catch (e) {
      if (!mounted) return;
      adminSnack(
          context,
          switch (e.message) {
            'not_admin' => 'صلاحية الأدمن مطلوبة',
            'gw_not_found' => 'هذه الجولة غير موجودة',
            _ => 'تعذر احتساب الجولة: ${e.message}',
          },
          error: true);
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر احتساب الجولة: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Best-effort: tell every manager their points have landed.
  Future<void> _pushResults(String gameweekId) async {
    try {
      await Supabase.instance.client.functions.invoke('push-send', body: {
        'kind': 'uni-results',
        'gameweekId': gameweekId,
      });
    } catch (_) {
      // Push not configured — the results are already stored.
    }
  }

  Future<void> _toggleLock(Map<String, dynamic> gw) async {
    final locked = gw['transfers_locked'] == true;
    final ok = await _confirm(
      locked ? 'فتح الانتقالات؟' : 'قفل الانتقالات؟',
      locked
          ? 'سيتمكن المدربون من تبديل اللاعبين في هذه الجولة.'
          : 'سيُقفل تعديل التشكيلات والانتقالات لهذه الجولة.',
    );
    if (!ok) return;
    try {
      await Supabase.instance.client.from('uni_gameweeks').update(
          {'transfers_locked': !locked}).eq('id', gw['id']);
      _invalidateAll(gw['id'] as String);
      if (!mounted) return;
      adminSnack(context, locked ? 'تم فتح الانتقالات' : 'تم قفل الانتقالات');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر التحديث: $e', error: true);
    }
  }

  Future<void> _makeCurrent(Map<String, dynamic> gw) async {
    final ok = await _confirm(
      'تعيين GW${gw['number']} جولة حالية؟',
      'ستصبح هذه الجولة هي المفتوحة للمدربين بدلاً من الجولة الحالية.',
    );
    if (!ok) return;
    try {
      final db = Supabase.instance.client;
      await db.from('uni_gameweeks').update({'is_current': false}).eq('is_current', true);
      await db.from('uni_gameweeks').update({'is_current': true}).eq('id', gw['id']);
      _invalidateAll(gw['id'] as String);
      if (!mounted) return;
      adminSnack(context, 'GW${gw['number']} أصبحت الجولة الحالية');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر التحديث: $e', error: true);
    }
  }

  Future<void> _toggleFinished(Map<String, dynamic> gw) async {
    final finished = gw['is_finished'] == true;
    final ok = await _confirm(
      finished ? 'إعادة فتح GW${gw['number']}؟' : 'إنهاء GW${gw['number']}؟',
      finished
          ? 'ستعود الجولة قابلة للتعديل والاحتساب.'
          : 'تُعلَّم الجولة كمنتهية. احتسب النقاط أولاً إن لم تفعل.',
    );
    if (!ok) return;
    try {
      await Supabase.instance.client.from('uni_gameweeks').update({
        'is_finished': !finished,
        if (!finished) 'is_current': false,
      }).eq('id', gw['id']);
      _invalidateAll(gw['id'] as String);
      if (!mounted) return;
      adminSnack(context, finished ? 'تمت إعادة فتح الجولة' : 'تم إنهاء الجولة');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر التحديث: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gwsAsync = ref.watch(adminGameweeksProvider);
    final managersAsync = ref.watch(adminManagerCountProvider);
    final squadsAsync = ref.watch(adminSquadCountProvider);

    if (gwsAsync.isLoading && !gwsAsync.hasValue) {
      return Center(child: CircularProgressIndicator(color: K.cyan));
    }

    final gws = gwsAsync.value ?? const <Map<String, dynamic>>[];
    final gw = resolveGw(gws, ref.watch(selectedGwProvider));

    if (gw == null) {
      return Center(
          child: Text('لا توجد جولات بعد — أضف جولة من صفحة الجولات',
              style: TextStyle(color: K.textDim)));
    }

    final managers = managersAsync.value ?? 0;
    final squads = squadsAsync.value ?? 0;
    final fixturesAsync = ref.watch(adminFixturesProvider(gw['id'] as String));
    final fixtures = fixturesAsync.value?.length ?? 0;

    final deadline =
        DateTime.tryParse((gw['deadline'] ?? '').toString())?.toLocal();
    final open = deadline != null && deadline.isAfter(DateTime.now());
    final current = gw['is_current'] == true;
    final finished = gw['is_finished'] == true;
    final locked = gw['transfers_locked'] == true;

    final statusValue =
        finished ? 'منتهية' : (current ? 'حالية' : (open ? 'مفتوحة' : 'مغلقة'));
    final statusColor = finished
        ? K.emerald
        : (current ? K.cyan : (open ? K.sky : K.red));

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
                      child: Text('GW${g['number']}'
                          '${g['is_current'] == true ? ' · حالية' : ''}'
                          '${g['is_finished'] == true ? ' · منتهية' : ''}'),
                    ),
                ],
                onChanged: (v) =>
                    ref.read(selectedGwProvider.notifier).select(v),
              ),
            ),
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'تحديث',
              onPressed: () => _invalidateAll(gw['id'] as String),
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
                value: '$managers',
                icon: Icons.groups_outlined,
              ),
            ),
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'التشكيلات',
                value: '$squads',
                icon: Icons.diversity_3_outlined,
                accent: K.sky,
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
                label: 'حالة الجولة',
                value: statusValue,
                icon: finished
                    ? Icons.verified
                    : (current ? Icons.play_circle : Icons.pending_actions),
                accent: statusColor,
              ),
            ),
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'الديدلاين',
                value: adminDate(gw['deadline']),
                icon: Icons.schedule,
                accent: open ? K.cyan : K.red,
              ),
            ),
            SizedBox(
              width: 230,
              child: AdminStatCard(
                label: 'حالة الانتقالات',
                value: locked ? 'مقفلة' : 'مفتوحة',
                icon: locked ? Icons.lock_outline : Icons.lock_open,
                accent: locked ? K.red : K.emerald,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        AdminCard(
          title: 'إجراءات GW${gw['number']}',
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
                onPressed: _busy ? null : () => _calculate(gw),
                style: FilledButton.styleFrom(
                  backgroundColor: K.emerald,
                  foregroundColor: K.canvas,
                ),
                icon: const Icon(Icons.publish, size: 18),
                label: Text(finished ? 'إعادة احتساب النقاط' : 'احتساب النقاط'),
              ),
              OutlinedButton.icon(
                onPressed: () => _toggleLock(gw),
                icon: Icon(locked ? Icons.lock_open : Icons.lock_outline),
                label: Text(locked ? 'فتح الانتقالات' : 'قفل الانتقالات'),
              ),
              OutlinedButton.icon(
                onPressed: current ? null : () => _makeCurrent(gw),
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('تعيين كجولة حالية'),
              ),
              OutlinedButton.icon(
                onPressed: () => _toggleFinished(gw),
                icon: Icon(finished ? Icons.restart_alt : Icons.flag_outlined),
                label: Text(finished ? 'إعادة فتح الجولة' : 'إنهاء الجولة'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminCard(
          title: 'ملاحظات',
          child: Text(
            finished
                ? 'هذه الجولة منتهية — النتائج محتسبة. يمكنك إعادة الاحتساب بعد تعديل الإحصائيات.'
                : (open
                    ? 'الديدلاين لم يمرّ: المدربون يعدّلون تشكيلاتهم حتى ${adminDate(gw['deadline'])}.'
                    : 'انتهى الديدلاين: لا تعديل جديد للتشكيلات. يمكنك احتساب النقاط الآن.'),
            style: TextStyle(color: K.textDim, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

/// Admin > Reports — problem reports filed from the app (More > Report a
/// problem). Open reports float to the top; resolve/reopen or delete.
///
/// The search box filters on the server by reporter email or team name.
class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _query = ref.read(adminReportsSearchProvider);
    _search.text = _query;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _applySearch(value);
    });
  }

  void _applySearch(String value) {
    final q = value.trim();
    if (q == ref.read(adminReportsSearchProvider)) return;
    ref.read(adminReportsSearchProvider.notifier).state = q;
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
    _applySearch('');
  }

  Future<void> _resolve(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> r,
  ) async {
    final resolved = r['status'] == 'resolved';
    try {
      await Supabase.instance.client
          .from('uni_reports')
          .update({
            'status': resolved ? 'open' : 'resolved',
            'resolved_at': resolved
                ? null
                : DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', r['id']);
      ref.invalidate(adminReportsProvider);
      if (!context.mounted) return;
      adminSnack(
        context,
        resolved ? 'تمت إعادة فتح البلاغ' : 'تم إغلاق البلاغ',
      );
    } catch (e) {
      if (context.mounted) adminSnack(context, 'تعذر التحديث: $e', error: true);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> r,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('حذف البلاغ؟'),
        content: Text('${r['message']}', style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: K.red),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client
          .from('uni_reports')
          .delete()
          .eq('id', r['id']);
      ref.invalidate(adminReportsProvider);
      if (!context.mounted) return;
      adminSnack(context, 'تم حذف البلاغ');
    } catch (e) {
      if (context.mounted) adminSnack(context, 'تعذر الحذف: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(adminReportsProvider);
    final activeSearch = ref.watch(adminReportsSearchProvider).trim();
    final reports = reportsAsync.value ?? const <Map<String, dynamic>>[];
    final open = reports.where((r) => r['status'] != 'resolved');
    final done = reports.where((r) => r['status'] == 'resolved');
    final ordered = [...open, ...done];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: TextField(
            controller: _search,
            onChanged: _onSearchChanged,
            onSubmitted: (v) {
              _debounce?.cancel();
              _applySearch(v);
            },
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'ابحث بالبريد الإلكتروني أو اسم الفريق…',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'مسح',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: _clearSearch,
                    ),
            ),
          ),
        ),
        Expanded(
          child: reportsAsync.isLoading && !reportsAsync.hasValue
              ? Center(child: CircularProgressIndicator(color: K.cyan))
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'البلاغات (${ordered.length})',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'تحديث',
                          onPressed: () => ref.invalidate(adminReportsProvider),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (ordered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          activeSearch.isEmpty
                              ? 'لا بلاغات بعد.'
                              : 'لا توجد بلاغات تطابق البحث.',
                          style: TextStyle(color: K.textDim),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final r in ordered)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _card(context, ref, r),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, Map<String, dynamic> r) {
    final resolved = r['status'] == 'resolved';
    final created = DateTime.tryParse('${r['created_at']}')?.toLocal();
    final team = (r['team_name'] as String?)?.trim() ?? '';
    final meta = [
      if (team.isNotEmpty) team,
      if ((r['email'] as String?)?.isNotEmpty == true) r['email'],
      if ((r['app_version'] as String?)?.isNotEmpty == true)
        'v${r['app_version']}',
      if ((r['platform'] as String?)?.isNotEmpty == true) r['platform'],
      if (created != null)
        '${created.year}-${created.month.toString().padLeft(2, '0')}-'
            '${created.day.toString().padLeft(2, '0')}',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: kCard(radius: KRadius.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        (r['subject'] as String?)?.trim().isNotEmpty == true
                            ? r['subject'] as String
                            : 'بلاغ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AdminBadge(
                      resolved ? 'مُغلق' : 'مفتوح',
                      resolved ? K.emerald : K.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${r['message']}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: K.textDim, fontSize: 10.5),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: resolved ? 'إعادة فتح' : 'إغلاق البلاغ',
            onPressed: () => _resolve(context, ref, r),
            icon: Icon(
              resolved ? Icons.undo : Icons.check_circle_outline,
              size: 20,
              color: resolved ? K.textDim : K.emerald,
            ),
          ),
          IconButton(
            tooltip: 'حذف',
            onPressed: () => _delete(context, ref, r),
            icon: const Icon(Icons.delete_outline, size: 20),
          ),
        ],
      ),
    );
  }
}

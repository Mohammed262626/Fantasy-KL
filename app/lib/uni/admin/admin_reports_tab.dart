import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../l10n/app_strings.dart';
import 'admin_managers_tab.dart';

/// Admin > Reports — two related jobs in one place:
///   • Reports  — problem reports filed from More > Report a problem
///                (read/resolve/delete; newest first, open reports float up).
///   • Managers — the "forgot password" side: issue a one-time temporary
///                password for a manager who messaged the admins on WhatsApp.
class AdminReportsTab extends ConsumerStatefulWidget {
  const AdminReportsTab({super.key});

  @override
  ConsumerState<AdminReportsTab> createState() => _AdminReportsTabState();
}

class _AdminReportsTabState extends ConsumerState<AdminReportsTab> {
  int _view = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
          child: Row(
            children: [
              _subChip(0, s.t('Reports'), Icons.flag_outlined),
              const SizedBox(width: 6),
              _subChip(1, s.t('Managers'), Icons.manage_accounts_rounded),
            ],
          ),
        ),
        Expanded(
          child: _view == 0 ? const _ReportsView() : const AdminManagersTab(),
        ),
      ],
    );
  }

  Widget _subChip(int index, String label, IconData icon) {
    final active = _view == index;
    return GestureDetector(
      onTap: () => setState(() => _view = index),
      child: AnimatedContainer(
        duration: Uni.motion(context, 170),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Uni.accent.withValues(alpha: 0.16) : Uni.surface2,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: active ? Uni.accent.withValues(alpha: 0.5) : Uni.line),
        ),
        child: Row(
          children: [
            Icon(icon, size: 13, color: active ? Uni.accent : Uni.dim),
            const SizedBox(width: 5),
            Text(label,
                style: Uni.title(10.5, color: active ? Uni.accent : Uni.dim)),
          ],
        ),
      ),
    );
  }
}

/// The problem-report list.
class _ReportsView extends ConsumerWidget {
  const _ReportsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final reportsAsync = ref.watch(uniReportsProvider);
    final reports = reportsAsync.value ?? const <Map<String, dynamic>>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Row(
            children: [
              Text('${reports.length} ${s.t('reports')}',
                  style: Uni.num(9, color: Uni.faint)),
              const Spacer(),
              IconButton(
                tooltip: s.t('Refresh'),
                visualDensity: VisualDensity.compact,
                onPressed: () => ref.invalidate(uniReportsProvider),
                icon: Icon(Icons.refresh_rounded, size: 18, color: Uni.dim),
              ),
            ],
          ),
        ),
        Expanded(
          child: reportsAsync.when(
            skipLoadingOnReload: true,
            loading: () =>
                Center(child: CircularProgressIndicator(color: Uni.accent)),
            error: (e, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(uniReportsProvider),
                child: Text(s.t('Retry')),
              ),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Text(s.t('No reports yet.'),
                      style: Uni.body(12, color: Uni.dim)),
                );
              }
              final open = list.where((r) => r['status'] != 'resolved');
              final done = list.where((r) => r['status'] == 'resolved');
              final ordered = [...open, ...done];
              final hasMore =
                  ordered.length >= ref.watch(uniReportsPageProvider);
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                itemCount: ordered.length + (hasMore ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, i) {
                  if (i >= ordered.length) {
                    return UniLoadMore(
                      visible: true,
                      onTap: () => ref
                          .read(uniReportsPageProvider.notifier)
                          .state += uniListPageSize,
                    );
                  }
                  return _card(context, ref, ordered[i]);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, Map<String, dynamic> r) {
    final s = AppStrings.of(context);
    final resolved = r['status'] == 'resolved';
    final created = DateTime.tryParse('${r['created_at']}')?.toLocal();
    final meta = [
      if ((r['email'] as String?)?.isNotEmpty == true) r['email'],
      if ((r['app_version'] as String?)?.isNotEmpty == true)
        'v${r['app_version']}',
      if ((r['platform'] as String?)?.isNotEmpty == true) r['platform'],
      if (created != null)
        '${created.year}-${created.month.toString().padLeft(2, '0')}-'
            '${created.day.toString().padLeft(2, '0')}',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 2, 9),
      decoration: Uni.card(
        color: resolved ? Uni.surface : Uni.accent.withValues(alpha: 0.05),
        border: resolved ? Uni.line : Uni.accent.withValues(alpha: 0.35),
      ),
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
                            : s.t('Report'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.title(11.5),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: (resolved ? Uni.green : Uni.amber)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(
                            color: (resolved ? Uni.green : Uni.amber)
                                .withValues(alpha: 0.4)),
                      ),
                      child: Text(
                          s.t(resolved ? 'RESOLVED' : 'OPEN'),
                          style: Uni.num(
                              6.5, color: resolved ? Uni.green : Uni.amber)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('${r['message']}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.body(10.5, color: Uni.text)),
                if (meta.isNotEmpty)
                  Text(meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Uni.num(8, color: Uni.faint)),
              ],
            ),
          ),
          IconButton(
            tooltip: resolved ? s.t('Reopen') : s.t('Mark resolved'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _resolve(context, ref, r),
            icon: Icon(
              resolved ? Icons.undo_rounded : Icons.check_circle_outline,
              size: 17,
              color: resolved ? Uni.dim : Uni.green,
            ),
          ),
          IconButton(
            tooltip: s.t('Delete report'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _delete(context, ref, r),
            icon: Icon(Icons.delete_outline, size: 17, color: Uni.warn),
          ),
        ],
      ),
    );
  }

  Future<void> _resolve(
      BuildContext context, WidgetRef ref, Map<String, dynamic> r) async {
    final s = AppStrings.of(context);
    final resolved = r['status'] == 'resolved';
    try {
      await Supabase.instance.client.from('uni_reports').update({
        'status': resolved ? 'open' : 'resolved',
        'resolved_at': resolved ? null : DateTime.now().toUtc().toIso8601String(),
      }).eq('id', r['id']);
      ref.invalidate(uniReportsProvider);
      if (context.mounted) {
        showUniToast(context,
            s.t(resolved ? 'Report reopened.' : 'Report resolved.'));
      }
    } on PostgrestException {
      if (context.mounted) {
        showUniToast(context, s.t('Could not update the report.'));
      }
    }
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, Map<String, dynamic> r) async {
    final s = AppStrings.of(context);
    final ok = await showUniConfirm(
      context,
      title: s.t('Delete report?'),
      message: '${r['message']}',
      confirmLabel: s.t('Delete'),
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await Supabase.instance.client
          .from('uni_reports')
          .delete()
          .eq('id', r['id']);
      ref.invalidate(uniReportsProvider);
      if (context.mounted) showUniToast(context, s.t('Report deleted.'));
    } on PostgrestException {
      if (context.mounted) {
        showUniToast(context, s.t('Could not delete the report.'));
      }
    }
  }
}

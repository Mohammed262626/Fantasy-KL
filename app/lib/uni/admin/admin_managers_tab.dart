import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_strings.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Admin > Managers — the "forgot password" side. When a manager messages the
/// admins on WhatsApp, the admin issues a one-time temporary password here;
/// the manager is forced to replace it at the next sign-in. Admin accounts can
/// never be reset this way (enforced on the server).
class AdminManagersTab extends ConsumerStatefulWidget {
  const AdminManagersTab({super.key});

  @override
  ConsumerState<AdminManagersTab> createState() => _AdminManagersTabState();
}

class _AdminManagersTabState extends ConsumerState<AdminManagersTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _query = ref.read(uniManagersSearchProvider);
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
    if (q == ref.read(uniManagersSearchProvider)) return;
    ref.read(uniManagersPageProvider.notifier).state = uniListPageSize;
    ref.read(uniManagersSearchProvider.notifier).state = q;
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
    _applySearch('');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final managersAsync = ref.watch(uniManagersProvider);
    final managers = managersAsync.value ?? const <Map<String, dynamic>>[];
    final activeSearch = ref.watch(uniManagersSearchProvider).trim();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: TextField(
            controller: _search,
            onChanged: _onSearchChanged,
            onSubmitted: (v) {
              _debounce?.cancel();
              _applySearch(v);
            },
            textInputAction: TextInputAction.search,
            style: Uni.body(12.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: s.t('Search by email or team name…'),
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: s.t('Clear'),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: _clearSearch,
                    ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Row(
            children: [
              Text(
                '${managers.length} ${s.t('managers')}',
                style: Uni.num(9, color: Uni.faint),
              ),
              const Spacer(),
              IconButton(
                tooltip: s.t('Refresh'),
                visualDensity: VisualDensity.compact,
                onPressed: () => ref.invalidate(uniManagersProvider),
                icon: Icon(Icons.refresh_rounded, size: 18, color: Uni.dim),
              ),
            ],
          ),
        ),
        Expanded(
          child: managersAsync.when(
            skipLoadingOnReload: true,
            loading: () =>
                Center(child: CircularProgressIndicator(color: Uni.accent)),
            error: (e, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(uniManagersProvider),
                child: Text(s.t('Retry')),
              ),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Text(
                    s.t(
                      activeSearch.isEmpty
                          ? 'No managers yet.'
                          : 'No managers match your search.',
                    ),
                    style: Uni.body(12, color: Uni.dim),
                  ),
                );
              }
              final hasMore = list.length >= ref.watch(uniManagersPageProvider);
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                itemCount: list.length + (hasMore ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, i) {
                  if (i >= list.length) {
                    return UniLoadMore(
                      visible: true,
                      onTap: () =>
                          ref.read(uniManagersPageProvider.notifier).state +=
                              uniListPageSize,
                    );
                  }
                  return _row(context, ref, s, list[i]);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
    Map<String, dynamic> m,
  ) {
    final name = (m['display_name'] as String?)?.trim();
    final username = (m['username'] as String?)?.trim() ?? '';
    final batch = (m['batch'] as String?)?.trim() ?? '';
    final email = (m['email'] as String?)?.trim() ?? '';
    final team = (m['team_name'] as String?)?.trim() ?? '';
    final pending = m['pending_reset'] == true;
    final label = (name == null || name.isEmpty) ? username : name;

    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 2, 9),
      decoration: Uni.card(
        color: pending ? Uni.accent.withValues(alpha: 0.05) : Uni.surface,
        border: pending ? Uni.accent.withValues(alpha: 0.35) : Uni.line,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.title(11.5),
                      ),
                    ),
                    if (pending) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Uni.amber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: Uni.amber.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          s.t('TEMP PASSWORD'),
                          style: Uni.num(6.5, color: Uni.amber),
                        ),
                      ),
                    ],
                  ],
                ),
                Text(
                  [
                    if (username.isNotEmpty) '@$username',
                    if (batch.isNotEmpty) s.batchLabel(batch),
                    s.t('manager'),
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Uni.num(8, color: Uni.faint),
                ),
                if (team.isNotEmpty || email.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (team.isNotEmpty) team,
                      if (email.isNotEmpty) email,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Uni.body(9.5, color: Uni.dim),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: s.t('Issue temporary password'),
            visualDensity: VisualDensity.compact,
            onPressed: () => _reset(context, ref, s, m, label),
            icon: Icon(Icons.key_rounded, size: 18, color: Uni.accent),
          ),
        ],
      ),
    );
  }

  String _friendly(AppStrings s, String raw) {
    if (raw.contains('cannot_reset_admin')) {
      return s.t('Admin accounts cannot be reset this way.');
    }
    if (raw.contains('not_admin')) {
      return s.t('This area is for league admins only.');
    }
    if (raw.contains('user_not_found')) {
      return s.t('That manager no longer exists.');
    }
    return s.t('Could not reset the password. Check your connection.');
  }

  Future<void> _reset(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
    Map<String, dynamic> m,
    String label,
  ) async {
    final ok = await showUniConfirm(
      context,
      title: s.t('Issue a temporary password?'),
      message:
          '${s.t('The manager will be asked to change it when they sign in.')}'
          '\n\n$label',
      confirmLabel: s.t('Issue password'),
    );
    if (!ok || !context.mounted) return;

    final String password;
    try {
      password = await ref.read(uniPasswordResetSenderProvider)(
        m['id'] as String,
      );
    } on PostgrestException catch (e) {
      if (context.mounted) {
        showUniToast(context, _friendly(s, e.message), error: true);
      }
      return;
    } catch (_) {
      if (context.mounted) {
        showUniToast(
          context,
          s.t('Could not reset the password. Check your connection.'),
          error: true,
        );
      }
      return;
    }

    ref.invalidate(uniManagersProvider);
    if (!context.mounted) return;
    await _showPassword(context, s, label, password);
  }

  Future<void> _showPassword(
    BuildContext context,
    AppStrings s,
    String label,
    String password,
  ) async {
    await showUniSheet<void>(
      context: context,
      builder: (ctx) => UniSheetFrame(
        title: s.t('Temporary password'),
        subtitle: '${s.t('For')} $label',
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t(
                'Send this to the manager now. It works once and they must change it when they sign in.',
              ),
              style: Uni.body(11.5, color: Uni.dim),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: Uni.card(color: Uni.surface2),
              child: SelectableText(
                password,
                textAlign: TextAlign.center,
                style: Uni.num(20, color: Uni.accent),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.t('Done')),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: password));
              if (ctx.mounted) {
                showUniToast(ctx, s.t('Password copied.'));
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(s.t('Copy')),
          ),
        ],
      ),
    );
  }
}

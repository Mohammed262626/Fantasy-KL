import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

/// Admin > Managers — the "forgot password" side: issue a one-time temporary
/// password for a manager who messaged the admins on WhatsApp. Admin accounts
/// can never be reset this way (enforced on the server).
///
/// The search box filters on the server by email or team name.
class ManagersPage extends ConsumerStatefulWidget {
  const ManagersPage({super.key});

  @override
  ConsumerState<ManagersPage> createState() => _ManagersPageState();
}

class _ManagersPageState extends ConsumerState<ManagersPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _query = ref.read(adminManagersSearchProvider);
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
    if (q == ref.read(adminManagersSearchProvider)) return;
    ref.read(adminManagersSearchProvider.notifier).state = q;
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
    _applySearch('');
  }

  String _friendly(String raw) {
    if (raw.contains('cannot_reset_admin')) {
      return 'حسابات الأدمن لا تُعاد بهذه الطريقة';
    }
    if (raw.contains('not_admin')) return 'هذا القسم للأدمن فقط';
    if (raw.contains('user_not_found')) return 'هذا المدرب لم يعد موجوداً';
    return 'تعذر إعادة التعيين — تحقق من الاتصال';
  }

  Future<void> _reset(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> m,
    String label,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('إصدار كلمة مرور مؤقتة؟'),
        content: Text(
          'سيُطلب من المدرب تغييرها عند الدخول.\n\n$label',
          style: TextStyle(color: K.textDim),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إصدار'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    final String password;
    try {
      password = await ref.read(adminPasswordResetSenderProvider)(
        m['id'] as String,
      );
    } on PostgrestException catch (e) {
      if (context.mounted) {
        adminSnack(context, _friendly(e.message), error: true);
      }
      return;
    } catch (_) {
      if (context.mounted) {
        adminSnack(
          context,
          'تعذر إعادة التعيين — تحقق من الاتصال',
          error: true,
        );
      }
      return;
    }

    ref.invalidate(adminManagersProvider);
    if (!context.mounted) return;
    await _showPassword(context, label, password);
  }

  Future<void> _showPassword(
    BuildContext context,
    String label,
    String password,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('كلمة المرور المؤقتة'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'للمدرب: $label',
                style: TextStyle(color: K.textDim, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                'أرسلها للمدرب الآن. تعمل مرة واحدة ويجب تغييرها عند الدخول.',
                style: TextStyle(color: K.textDim, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                decoration: kCard(radius: KRadius.lg),
                child: SelectableText(
                  password,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: K.cyan,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('تم'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: password));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: const Text('تم نسخ كلمة المرور'),
                    backgroundColor: K.emerald,
                  ),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('نسخ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final managersAsync = ref.watch(adminManagersProvider);
    final activeSearch = ref.watch(adminManagersSearchProvider).trim();
    final managers = managersAsync.value ?? const <Map<String, dynamic>>[];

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
          child: managersAsync.isLoading && !managersAsync.hasValue
              ? Center(child: CircularProgressIndicator(color: K.cyan))
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'المدراء (${managers.length})',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'تحديث',
                          onPressed: () =>
                              ref.invalidate(adminManagersProvider),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (managers.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          activeSearch.isEmpty
                              ? 'لا مدراء بعد.'
                              : 'لا يوجد مدراء يطابقون البحث.',
                          style: TextStyle(color: K.textDim),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final m in managers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _row(context, ref, m),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, Map<String, dynamic> m) {
    final name = (m['display_name'] as String?)?.trim();
    final username = (m['username'] as String?)?.trim() ?? '';
    final batch = (m['batch'] as String?)?.trim() ?? '';
    final email = (m['email'] as String?)?.trim() ?? '';
    final team = (m['team_name'] as String?)?.trim() ?? '';
    final pending = m['pending_reset'] == true;
    final label = (name == null || name.isEmpty) ? username : name;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: kCard(radius: KRadius.lg),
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
                        label.isEmpty ? '—' : label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (pending) ...[
                      const SizedBox(width: 8),
                      AdminBadge('كلمة مؤقتة', K.amber),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (username.isNotEmpty) '@$username',
                    if (batch.isNotEmpty) batch,
                    'مدرب',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: K.textDim, fontSize: 11.5),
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
                    style: TextStyle(color: K.textDim, fontSize: 10.5),
                  ),
                ],
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => _reset(context, ref, m, label),
            icon: const Icon(Icons.key_outlined, size: 18),
            label: const Text('كلمة مرور مؤقتة'),
          ),
        ],
      ),
    );
  }
}

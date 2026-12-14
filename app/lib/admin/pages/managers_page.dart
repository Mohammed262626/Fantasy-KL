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
class ManagersPage extends ConsumerWidget {
  const ManagersPage({super.key});

  String _friendly(String raw) {
    if (raw.contains('cannot_reset_admin')) {
      return 'حسابات الأدمن لا تُعاد بهذه الطريقة';
    }
    if (raw.contains('not_admin')) return 'هذا القسم للأدمن فقط';
    if (raw.contains('user_not_found')) return 'هذا المدرب لم يعد موجوداً';
    return 'تعذر إعادة التعيين — تحقق من الاتصال';
  }

  Future<void> _reset(
      BuildContext context, WidgetRef ref, Map<String, dynamic> m,
      String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('إصدار كلمة مرور مؤقتة؟'),
        content: Text(
            'سيُطلب من المدرب تغييرها عند الدخول.\n\n$label',
            style: TextStyle(color: K.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إصدار')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    final String password;
    try {
      password =
          await ref.read(adminPasswordResetSenderProvider)(m['id'] as String);
    } on PostgrestException catch (e) {
      if (context.mounted) adminSnack(context, _friendly(e.message), error: true);
      return;
    } catch (_) {
      if (context.mounted) {
        adminSnack(context, 'تعذر إعادة التعيين — تحقق من الاتصال', error: true);
      }
      return;
    }

    ref.invalidate(adminManagersProvider);
    if (!context.mounted) return;
    await _showPassword(context, label, password);
  }

  Future<void> _showPassword(
      BuildContext context, String label, String password) async {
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
              Text('للمدرب: $label',
                  style: TextStyle(color: K.textDim, fontSize: 12)),
              const SizedBox(height: 6),
              Text(
                  'أرسلها للمدرب الآن. تعمل مرة واحدة ويجب تغييرها عند الدخول.',
                  style: TextStyle(color: K.textDim, fontSize: 11.5)),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: kCard(radius: KRadius.lg),
                child: SelectableText(
                  password,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: K.cyan),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('تم')),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: password));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                  content: const Text('تم نسخ كلمة المرور'),
                  backgroundColor: K.emerald,
                ));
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
  Widget build(BuildContext context, WidgetRef ref) {
    final managersAsync = ref.watch(adminManagersProvider);
    if (managersAsync.isLoading && !managersAsync.hasValue) {
      return Center(child: CircularProgressIndicator(color: K.cyan));
    }
    final managers = managersAsync.value ?? const <Map<String, dynamic>>[];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('المدراء (${managers.length})',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            IconButton(
              tooltip: 'تحديث',
              onPressed: () => ref.invalidate(adminManagersProvider),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (managers.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('لا مدراء بعد.',
                style: TextStyle(color: K.textDim), textAlign: TextAlign.center),
          ),
        for (final m in managers)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _row(context, ref, m),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, Map<String, dynamic> m) {
    final name = (m['display_name'] as String?)?.trim();
    final username = (m['username'] as String?)?.trim() ?? '';
    final batch = (m['batch'] as String?)?.trim() ?? '';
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
                      child: Text(label.isEmpty ? '—' : label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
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

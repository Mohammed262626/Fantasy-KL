import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../admin_providers.dart';
import '../admin_widgets.dart';

/// Admin > News — publish, edit, pin/unpin and delete league posts. Publishing
/// notifies every registered device (best-effort).
class NewsPage extends ConsumerStatefulWidget {
  const NewsPage({super.key});

  @override
  ConsumerState<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends ConsumerState<NewsPage> {
  Future<void> _compose(Map<String, dynamic>? existing) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PostDialog(existing: existing),
    );
    if (result == null) return;
    final client = Supabase.instance.client;
    try {
      if (existing == null) {
        await client.from('uni_posts').insert(result);
        unawaited(_broadcast(result));
      } else {
        await client
            .from('uni_posts')
            .update(result)
            .eq('id', existing['id']);
      }
      ref.invalidate(adminPostsProvider);
      if (!mounted) return;
      adminSnack(context, existing == null ? 'تم نشر الخبر' : 'تم تحديث الخبر');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحفظ: $e', error: true);
    }
  }

  /// Best-effort push to every device. A failure never fails the publish.
  Future<void> _broadcast(Map<String, dynamic> post) async {
    try {
      final title = (post['title'] as String?)?.trim();
      await Supabase.instance.client.functions.invoke('push-send', body: {
        'kind': 'broadcast',
        'title': (title == null || title.isEmpty) ? 'League update' : title,
        'body': post['body'] ?? '',
        'route': '/feed',
      });
    } catch (_) {
      // Push not configured.
    }
  }

  Future<void> _togglePin(Map<String, dynamic> p) async {
    final pinned = p['is_pinned'] == true;
    try {
      await Supabase.instance.client
          .from('uni_posts')
          .update({'is_pinned': !pinned}).eq('id', p['id']);
      ref.invalidate(adminPostsProvider);
      if (!mounted) return;
      adminSnack(context, pinned ? 'تم إلغاء التثبيت' : 'تم تثبيت الخبر');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر التحديث: $e', error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: K.surface,
        title: const Text('حذف الخبر؟'),
        content: Text(
            '${(p['title'] ?? '').toString().trim().isEmpty ? p['body'] : p['title']}',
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
          .from('uni_posts')
          .delete()
          .eq('id', p['id']);
      ref.invalidate(adminPostsProvider);
      if (!mounted) return;
      adminSnack(context, 'تم حذف الخبر');
    } catch (e) {
      if (mounted) adminSnack(context, 'تعذر الحذف: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final postsAsync = ref.watch(adminPostsProvider);
    if (postsAsync.isLoading && !postsAsync.hasValue) {
      return Center(child: CircularProgressIndicator(color: K.cyan));
    }
    final posts = postsAsync.value ?? const <Map<String, dynamic>>[];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('الأخبار (${posts.length})',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            IconButton(
              tooltip: 'تحديث',
              onPressed: () => ref.invalidate(adminPostsProvider),
              icon: const Icon(Icons.refresh),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () => _compose(null),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('خبر جديد'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (posts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('لا أخبار بعد.',
                style: TextStyle(color: K.textDim), textAlign: TextAlign.center),
          ),
        for (final p in posts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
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
                                (p['title'] ?? '').toString().trim().isEmpty
                                    ? 'بدون عنوان'
                                    : p['title'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (p['is_pinned'] == true) ...[
                              const SizedBox(width: 8),
                              AdminBadge('مثبّت', K.cyan),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('${p['body']}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: K.textDim, fontSize: 12.5)),
                        const SizedBox(height: 4),
                        Text(adminDate(p['created_at']),
                            style:
                                TextStyle(color: K.textDim, fontSize: 10.5)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: p['is_pinned'] == true ? 'إلغاء التثبيت' : 'تثبيت',
                    onPressed: () => _togglePin(p),
                    icon: Icon(
                      p['is_pinned'] == true
                          ? Icons.push_pin
                          : Icons.push_pin_outlined,
                      size: 20,
                      color: p['is_pinned'] == true ? K.cyan : K.textDim,
                    ),
                  ),
                  IconButton(
                    tooltip: 'تعديل',
                    onPressed: () => _compose(p),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    onPressed: () => _delete(p),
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

class _PostDialog extends StatefulWidget {
  const _PostDialog({this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<_PostDialog> createState() => _PostDialogState();
}

class _PostDialogState extends State<_PostDialog> {
  late final _title =
      TextEditingController(text: widget.existing?['title']?.toString() ?? '');
  late final _body =
      TextEditingController(text: widget.existing?['body']?.toString() ?? '');
  late final _image = TextEditingController(
      text: widget.existing?['image_url']?.toString() ?? '');
  late bool _pinned = widget.existing?['is_pinned'] == true;
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _image.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      'title': _title.text.trim().isEmpty ? null : _title.text.trim(),
      'body': _body.text.trim(),
      'image_url': _image.text.trim().isEmpty ? null : _image.text.trim(),
      'is_pinned': _pinned,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: K.surface,
      title: Text(widget.existing == null ? 'خبر جديد' : 'تعديل الخبر'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: adminField('العنوان (اختياري)'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _body,
                  maxLines: 5,
                  decoration: adminField('النص'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'النص مطلوب' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _image,
                  decoration: adminField('رابط الصورة (اختياري)'),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _pinned,
                  onChanged: (v) => setState(() => _pinned = v),
                  activeTrackColor: K.cyan.withValues(alpha: 0.35),
                  title: const Text('تثبيت في الأعلى',
                      style: TextStyle(fontSize: 12.5)),
                ),
                Text('النشر يُرسل إشعاراً لكل الأجهزة.',
                    style: TextStyle(color: K.textDim, fontSize: 11)),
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

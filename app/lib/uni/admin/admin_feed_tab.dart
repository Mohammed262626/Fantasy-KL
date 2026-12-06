import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

class AdminFeedTab extends ConsumerWidget {
  const AdminFeedTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postsAsync = ref.watch(uniPostsProvider);
    final posts = postsAsync.value ?? const <UniPost>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Row(
            children: [
              Text('${posts.length} posts', style: Uni.num(9, color: Uni.faint)),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => _compose(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New post'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: postsAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: Uni.lime),
            ),
            error: (e, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(uniPostsProvider),
                child: const Text('Retry'),
              ),
            ),
            data: (list) => ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                final p = list[i];
                return Container(
                  padding: const EdgeInsets.fromLTRB(11, 9, 4, 9),
                  decoration: Uni.card(),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(p.title ?? 'Untitled',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Uni.title(11.5)),
                                ),
                                if (p.isPinned) ...[
                                  const SizedBox(width: 5),
                                  Text('PINNED',
                                      style: Uni.num(7, color: Uni.lime)),
                                ],
                              ],
                            ),
                            Text(p.body,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Uni.body(9.5, color: Uni.dim)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete post',
                        onPressed: () => _delete(context, ref, p),
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: Uni.red),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _compose(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _PostDialog(),
    );
    if (result == null || !context.mounted) return;
    try {
      await Supabase.instance.client.from('uni_posts').insert(result);
      ref.invalidate(uniPostsProvider);
      if (context.mounted) _snack(context, 'Post published.');
    } on PostgrestException {
      if (context.mounted) _snack(context, 'Could not publish the post.');
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, UniPost p) async {
    try {
      await Supabase.instance.client.from('uni_posts').delete().eq('id', p.id);
      ref.invalidate(uniPostsProvider);
      if (context.mounted) _snack(context, 'Post deleted.');
    } on PostgrestException {
      if (context.mounted) _snack(context, 'Could not delete the post.');
    }
  }

  void _snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 3)),
    );
  }
}

class _PostDialog extends StatefulWidget {
  const _PostDialog();

  @override
  State<_PostDialog> createState() => _PostDialogState();
}

class _PostDialogState extends State<_PostDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _image = TextEditingController();
  bool _pinned = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text('New post', style: Uni.title(17)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              maxLength: 60,
              style: Uni.body(13),
              decoration:
                  const InputDecoration(labelText: 'Title (optional)', counterText: ''),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _body,
              maxLines: 5,
              maxLength: 600,
              style: Uni.body(12.5),
              decoration: const InputDecoration(
                  labelText: 'Body', counterText: ''),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _image,
              style: Uni.body(12),
              decoration: const InputDecoration(
                  labelText: 'Image URL (optional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _pinned,
              onChanged: (v) => setState(() => _pinned = v),
              activeTrackColor: Uni.lime.withValues(alpha: 0.35),
              activeThumbColor: Uni.lime,
              title: Text('Pin to the top', style: Uni.body(12.5)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final body = _body.text.trim();
            if (body.isEmpty) return;
            Navigator.of(context).pop({
              'title': _title.text.trim().isEmpty ? null : _title.text.trim(),
              'body': body,
              'image_url':
                  _image.text.trim().isEmpty ? null : _image.text.trim(),
              'is_pinned': _pinned,
            });
          },
          child: const Text('Publish'),
        ),
      ],
    );
  }
}
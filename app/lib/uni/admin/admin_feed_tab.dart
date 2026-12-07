import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';

/// Admin > Feed: publish, edit, pin/unpin, delete.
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
              Text('${posts.length} posts',
                  style: Uni.num(9, color: Uni.faint)),
              const Spacer(),
              FilledButton.icon(
                onPressed: () => _compose(context, ref, null),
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
            loading: () => Center(
              child: CircularProgressIndicator(color: Uni.accent),
            ),
            error: (e, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(uniPostsProvider),
                child: const Text('Retry'),
              ),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Center(
                  child: Text('No posts yet.',
                      style: Uni.body(12, color: Uni.dim)),
                );
              }
              final wide = MediaQuery.sizeOf(context).width > 700;
              if (wide) {
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisExtent: 96,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _card(context, ref, list[i]),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 18),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, i) => _card(context, ref, list[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, UniPost p) {
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 9, 2, 9),
      decoration: Uni.card(
        color: p.isPinned ? Uni.accent.withValues(alpha: 0.05) : Uni.surface,
        border: p.isPinned ? Uni.accent.withValues(alpha: 0.35) : Uni.line,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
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
                      Text('PINNED', style: Uni.num(7, color: Uni.accent)),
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
            tooltip: p.isPinned ? 'Unpin post' : 'Pin post',
            visualDensity: VisualDensity.compact,
            onPressed: () => _togglePin(context, ref, p),
            icon: Icon(
              p.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              size: 17,
              color: p.isPinned ? Uni.accent : Uni.dim,
            ),
          ),
          IconButton(
            tooltip: 'Edit post',
            visualDensity: VisualDensity.compact,
            onPressed: () => _compose(context, ref, p),
            icon: Icon(Icons.edit_outlined, size: 17, color: Uni.dim),
          ),
          IconButton(
            tooltip: 'Delete post',
            visualDensity: VisualDensity.compact,
            onPressed: () => _delete(context, ref, p),
            icon: Icon(Icons.delete_outline, size: 17, color: Uni.warn),
          ),
        ],
      ),
    );
  }

  Future<void> _compose(
      BuildContext context, WidgetRef ref, UniPost? existing) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PostDialog(existing: existing),
    );
    if (result == null || !context.mounted) return;
    try {
      final db = Supabase.instance.client;
      if (existing == null) {
        await db.from('uni_posts').insert(result);
        // Notify every registered device about the new post. Best-effort: a
        // push failure must never fail the publish itself.
        unawaited(_broadcastPost(result));
      } else {
        await db.from('uni_posts').update(result).eq('id', existing.id);
      }
      ref.invalidate(uniPostsProvider);
      if (context.mounted) {
        _snack(context,
            existing == null ? 'Post published.' : 'Post updated.');
      }
    } on PostgrestException {
      if (context.mounted) _snack(context, 'Could not save the post.');
    }
  }

  /// Fires the server-side `push-send` broadcast for a freshly published post.
  Future<void> _broadcastPost(Map<String, dynamic> post) async {
    try {
      await Supabase.instance.client.functions.invoke('push-send', body: {
        'kind': 'broadcast',
        'title': (post['title'] as String?)?.trim().isNotEmpty == true
            ? post['title']
            : 'League update',
        'body': post['body'] ?? '',
        'route': '/feed',
      });
    } catch (_) {
      // Offline / push not configured — the post is already saved.
    }
  }

  Future<void> _togglePin(
      BuildContext context, WidgetRef ref, UniPost p) async {
    try {
      await Supabase.instance.client
          .from('uni_posts')
          .update({'is_pinned': !p.isPinned}).eq('id', p.id);
      ref.invalidate(uniPostsProvider);
      if (context.mounted) {
        _snack(context, p.isPinned ? 'Post unpinned.' : 'Post pinned.');
      }
    } on PostgrestException {
      if (context.mounted) _snack(context, 'Could not update the post.');
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, UniPost p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Uni.surface,
        title: Text('Delete post?', style: Uni.title(16)),
        content: Text(p.title ?? p.body,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Uni.body(11.5, color: Uni.dim)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Uni.warn),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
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
  const _PostDialog({this.existing});

  final UniPost? existing;

  @override
  State<_PostDialog> createState() => _PostDialogState();
}

class _PostDialogState extends State<_PostDialog> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late final TextEditingController _image;
  late bool _pinned;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _title = TextEditingController(text: p?.title ?? '');
    _body = TextEditingController(text: p?.body ?? '');
    _image = TextEditingController(text: p?.imageUrl ?? '');
    _pinned = p?.isPinned ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      backgroundColor: Uni.surface,
      title: Text(editing ? 'Edit post' : 'New post', style: Uni.title(17)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              maxLength: 60,
              style: Uni.body(13),
              decoration: const InputDecoration(
                  labelText: 'Title (optional)', counterText: ''),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _body,
              maxLines: 5,
              maxLength: 600,
              style: Uni.body(12.5),
              decoration:
                  const InputDecoration(labelText: 'Body', counterText: ''),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _image,
              style: Uni.body(12),
              decoration:
                  const InputDecoration(labelText: 'Image URL (optional)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _pinned,
              onChanged: (v) => setState(() => _pinned = v),
              activeTrackColor: Uni.accent.withValues(alpha: 0.35),
              activeThumbColor: Uni.accent,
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
          child: Text(editing ? 'Save' : 'Publish'),
        ),
      ],
    );
  }
}
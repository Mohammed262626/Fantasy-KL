import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'feed_prefs.dart';

/// Screen 7 — league news with device-local read state.
///
/// Posts are grouped by day (Today / Yesterday / Earlier), filtered by a type
/// chip and an unread-only switch, and each card carries an unread dot. Read
/// markers and notification preferences are stored locally (see feed_prefs).
class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  String _filter = 'ALL'; // ALL | PINNED | NEWS
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    final postsAsync = ref.watch(uniPostsProvider);
    final read = ref.watch(uniReadPostsProvider).value ?? const <String>{};

    final posts = postsAsync.value ?? const <UniPost>[];
    final unread = posts.where((p) => !read.contains(p.id)).length;

    return UniPage(
      title: 'Feed',
      subtitle: posts.isEmpty
          ? 'News from the league'
          : (unread == 0
              ? 'All caught up · ${posts.length} posts'
              : '$unread unread · ${posts.length} posts'),
      actions: [
        IconButton(
          tooltip: 'Mark all as read',
          onPressed: unread == 0
              ? null
              : () => ref
                  .read(uniReadPostsProvider.notifier)
                  .markAllRead(posts.map((p) => p.id)),
          icon: Icon(Icons.done_all_rounded,
              size: 21, color: unread == 0 ? Uni.faint : Uni.dim),
        ),
        IconButton(
          tooltip: 'Feed settings',
          onPressed: _openSettings,
          icon: Icon(Icons.tune_rounded, size: 21, color: Uni.dim),
        ),
      ],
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
        data: (all) {
          if (all.isEmpty) {
            return const UniStub(
              icon: Icons.dynamic_feed_outlined,
              title: 'No posts yet',
              message: 'League news and admin announcements will appear here.',
            );
          }

          final pinned = all.where((p) => p.isPinned).length;
          final counts = {
            'ALL': all.length,
            'PINNED': pinned,
            'NEWS': all.length - pinned,
          };

          var visible = all.where((p) {
            if (_filter == 'PINNED' && !p.isPinned) return false;
            if (_filter == 'NEWS' && p.isPinned) return false;
            if (_unreadOnly && read.contains(p.id)) return false;
            return true;
          }).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          final groups = _group(visible);
          final empty = visible.isEmpty;

          return Column(
            children: [
              _chips(counts),
              _unreadRow(all.length),
              Expanded(
                child: empty
                    ? Center(
                        child: Text(
                          _unreadOnly
                              ? 'No unread posts.'
                              : 'Nothing in this filter.',
                          style: Uni.body(12, color: Uni.dim),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 22),
                        children: [
                          for (final g in groups) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                              child: Text(g.$1,
                                  style: Uni.num(9.5,
                                      color: Uni.faint,
                                      weight: FontWeight.w700)),
                            ),
                            for (final p in g.$2)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _PostCard(
                                  post: p,
                                  unread: !read.contains(p.id),
                                  onTap: () => _openPost(p, !read.contains(p.id)),
                                ),
                              ),
                          ],
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Buckets posts into Today / Yesterday / Earlier.
  List<(String, List<UniPost>)> _group(List<UniPost> posts) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final buckets = <String, List<UniPost>>{
      'TODAY': [],
      'YESTERDAY': [],
      'EARLIER': [],
    };
    for (final p in posts) {
      final d = DateTime(p.createdAt.year, p.createdAt.month, p.createdAt.day);
      if (!d.isBefore(today)) {
        buckets['TODAY']!.add(p);
      } else if (!d.isBefore(yesterday)) {
        buckets['YESTERDAY']!.add(p);
      } else {
        buckets['EARLIER']!.add(p);
      }
    }
    return [
      for (final e in buckets.entries)
        if (e.value.isNotEmpty) (e.key, e.value),
    ];
  }

  Widget _chips(Map<String, int> counts) {
    const labels = {'ALL': 'All', 'PINNED': 'Pinned', 'NEWS': 'News'};
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        children: [
          for (final key in labels.keys)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 7),
              child: _Chip(
                label: labels[key]!,
                count: counts[key] ?? 0,
                active: _filter == key,
                onTap: () => setState(() => _filter = key),
              ),
            ),
        ],
      ),
    );
  }

  Widget _unreadRow(int total) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 14, 2),
      child: Row(
        children: [
          Text('Unread only', style: Uni.body(12, color: Uni.dim)),
          const Spacer(),
          Switch.adaptive(
            value: _unreadOnly,
            onChanged: (v) => setState(() => _unreadOnly = v),
            activeTrackColor: Uni.accent,
          ),
        ],
      ),
    );
  }

  Future<void> _openPost(UniPost post, bool isUnread) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Uni.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Uni.rSheet)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(post.title ?? 'Post', style: Uni.title(16)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(_PostCard._dateLabel(post.createdAt),
                  style: Uni.num(9.5, color: Uni.faint)),
            ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.open_in_full_rounded, size: 20, color: Uni.dim),
              title: Text('Open', style: Uni.body(13)),
              onTap: () => Navigator.of(ctx).pop('open'),
            ),
            ListTile(
              leading: Icon(
                  isUnread
                      ? Icons.mark_email_read_outlined
                      : Icons.markunread_outlined,
                  size: 20,
                  color: Uni.accent),
              title: Text(isUnread ? 'Mark as read' : 'Mark as unread',
                  style: Uni.body(13)),
              onTap: () => Navigator.of(ctx).pop('toggle'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (action == 'toggle') {
      final n = ref.read(uniReadPostsProvider.notifier);
      if (isUnread) {
        await n.markRead(post.id);
      } else {
        await n.markUnread(post.id);
      }
    } else if (action == 'open') {
      await ref.read(uniReadPostsProvider.notifier).markRead(post.id);
      if (mounted) await _openFull(post);
    }
  }

  Future<void> _openFull(UniPost post) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Uni.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Uni.rSheet)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (post.title != null) ...[
                Text(post.title!, style: Uni.title(18)),
                const SizedBox(height: 8),
              ],
              Text(post.body, style: Uni.body(13)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    final prefs = ref.read(uniFeedPrefsProvider).value ??
        const UniFeedPrefs(push: true, quietHours: false);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Uni.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Uni.rSheet)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final p = ref.watch(uniFeedPrefsProvider).value ?? prefs;
          final notifier = ref.read(uniFeedPrefsProvider.notifier);
          return SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                  child: Text('Feed settings', style: Uni.title(16)),
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  value: p.push,
                  activeTrackColor: Uni.accent,
                  title: Text('Push notifications', style: Uni.body(13.5)),
                  subtitle: Text(
                    'Delivered by the league server for new posts.',
                    style: Uni.body(9.5, color: Uni.faint),
                  ),
                  onChanged: notifier.setPush,
                ),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  value: p.quietHours,
                  activeTrackColor: Uni.accent,
                  title: Text('Quiet hours', style: Uni.body(13.5)),
                  subtitle: Text('Silence alerts between 22:00 and 08:00.',
                      style: Uni.body(9.5, color: Uni.faint)),
                  onChanged: notifier.setQuietHours,
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: active ? Uni.accent.withValues(alpha: 0.6) : Uni.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: Uni.body(11.5,
                    color: active ? Uni.accent : Uni.dim,
                    weight: FontWeight.w700)),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: active
                    ? Uni.accent.withValues(alpha: 0.22)
                    : Uni.surface3,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('$count',
                  style: Uni.num(9.5,
                      color: active ? Uni.accent : Uni.dim,
                      weight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    required this.unread,
    required this.onTap,
  });

  final UniPost post;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Uni.rCard),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: Uni.card(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (post.imageUrl != null && post.imageUrl!.isNotEmpty)
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    post.imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: Uni.surface2,
                      alignment: Alignment.center,
                      child: Icon(Icons.image_not_supported_outlined,
                          size: 26, color: Uni.faint),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: unread ? Uni.accent : Colors.transparent,
                            shape: BoxShape.circle,
                            border: unread
                                ? null
                                : Border.all(color: Uni.line),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(_dateLabel(post.createdAt),
                            style: Uni.num(8.5, color: Uni.faint)),
                        const Spacer(),
                        if (post.isPinned)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: Uni.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                  color: Uni.accent.withValues(alpha: 0.4)),
                            ),
                            child: Text('PINNED',
                                style: Uni.num(7, color: Uni.accent)),
                          ),
                      ],
                    ),
                    if (post.title != null) ...[
                      const SizedBox(height: 6),
                      Text(post.title!,
                          style: Uni.title(15,
                              weight: unread
                                  ? FontWeight.w800
                                  : FontWeight.w600)),
                    ],
                    const SizedBox(height: 5),
                    Text(post.body, style: Uni.body(12, color: Uni.dim)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _dateLabel(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} · $h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
  }
}

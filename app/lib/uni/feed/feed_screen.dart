import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Screen 7 — read-only admin news.
class FeedScreen extends ConsumerWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postsAsync = ref.watch(uniPostsProvider);

    return UniPage(
      title: 'Feed',
      subtitle: 'News from the league',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => ref.invalidate(uniPostsProvider),
          icon: const Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
        ),
      ],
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
        data: (posts) {
          if (posts.isEmpty) {
            return const UniStub(
              icon: Icons.dynamic_feed_outlined,
              title: 'No posts yet',
              message: 'League news and admin announcements will appear here.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
            itemCount: posts.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) => _PostCard(post: posts[i]),
          );
        },
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post});

  final UniPost post;

  @override
  Widget build(BuildContext context) {
    return Container(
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
                  child: const Icon(Icons.image_not_supported_outlined,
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
                      decoration: const BoxDecoration(
                          color: Uni.lime, shape: BoxShape.circle),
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
                          color: Uni.lime.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                              color: Uni.lime.withValues(alpha: 0.4)),
                        ),
                        child: Text('PINNED',
                            style: Uni.num(7, color: Uni.lime)),
                      ),
                  ],
                ),
                if (post.title != null) ...[
                  const SizedBox(height: 6),
                  Text(post.title!, style: Uni.title(15)),
                ],
                const SizedBox(height: 5),
                Text(post.body, style: Uni.body(12, color: Uni.dim)),
              ],
            ),
          ),
        ],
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
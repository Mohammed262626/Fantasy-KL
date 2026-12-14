import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// The manager's notification inbox: news, admin messages, goals, red cards
/// and gameweek results, newest first, with an unread marker per row.
///
/// Rows are generated server-side (migration 0059) and read back through RLS,
/// so this screen only lists them and records read state.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final async = ref.watch(uniNotificationsProvider);
    // Counted on the server so "Mark all read" is right even when the inbox
    // has only loaded its first page.
    final unread = ref.watch(uniUnreadCountProvider).value ?? 0;

    return Scaffold(
      backgroundColor: Uni.bg,
      appBar: AppBar(
        backgroundColor: Uni.bg,
        foregroundColor: Uni.text,
        elevation: 0,
        title: Text(s.t('Notifications'), style: Uni.title(18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            tooltip: s.t('Mark all read'),
            onPressed: unread == 0
                ? null
                : () async {
                    await ref
                        .read(uniDbProvider)
                        .rpc('uni_mark_all_notifications_read');
                    ref.invalidate(uniNotificationsProvider);
                  },
            icon: Icon(Icons.done_all_rounded,
                size: 21, color: unread == 0 ? Uni.faint : Uni.dim),
          ),
          IconButton(
            tooltip: s.t('Notification settings'),
            onPressed: () => _openSettings(context, ref),
            icon: Icon(Icons.tune_rounded, size: 21, color: Uni.dim),
          ),
        ],
      ),
      body: async.when(
        skipLoadingOnReload: true,
        loading: () => Center(child: CircularProgressIndicator(color: Uni.accent)),
        error: (e, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(uniNotificationsProvider),
            child: Text(s.t('Retry')),
          ),
        ),
        data: (all) {
          if (all.isEmpty) {
            return UniStub(
              icon: Icons.notifications_none_rounded,
              title: s.t('No notifications yet'),
              message: s.t('News, results and match events will appear here.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 22),
            children: [
              for (final n in all)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _NotificationCard(
                    notification: n,
                    onTap: () => _open(context, ref, n),
                  ),
                ),
              UniLoadMore(
                visible: all.length >= ref.watch(uniNotificationsPageProvider),
                onTap: () => ref
                    .read(uniNotificationsPageProvider.notifier)
                    .state += uniListPageSize,
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _open(
      BuildContext context, WidgetRef ref, UniNotification n) async {
    if (!n.isRead) {
      await ref
          .read(uniDbProvider)
          .rpc('uni_mark_notifications_read', params: {
        'p_ids': [n.id],
      });
      ref.invalidate(uniNotificationsProvider);
    }
    final route = n.route;
    if (route != null && route.isNotEmpty && route != '/notifications') {
      if (context.mounted) context.go(route);
    }
  }

  Future<void> _openSettings(BuildContext context, WidgetRef ref) async {
    await showUniSheet<void>(
      context: context,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final s = AppStrings.of(ctx);
          final prefs =
              ref.watch(uniNotificationPrefsProvider).value ?? const {};
          return SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                  child: Text(s.t('Notification settings'), style: Uni.title(16)),
                ),
                for (final (kind, icon) in kUniNotificationKinds)
                  SwitchListTile.adaptive(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    value: prefs[kind] ?? true,
                    activeTrackColor: Uni.accent,
                    secondary: Icon(icon, size: 20, color: uniNotificationColor(kind)),
                    title: Text(s.t(uniNotificationLabel(kind)),
                        style: Uni.body(13.5)),
                    onChanged: (v) async {
                      await ref
                          .read(uniDbProvider)
                          .rpc('uni_set_notification_pref', params: {
                        'p_kind': kind,
                        'p_enabled': v,
                      });
                      ref.invalidate(uniNotificationPrefsProvider);
                    },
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

/// Localised label for a notification kind.
String uniNotificationLabel(String kind) => switch (kind) {
      'news' => 'News',
      'message' => 'Messages',
      'goal' => 'Goals',
      'red_card' => 'Red cards',
      'result' => 'Results',
      'price_change' => 'Price changes',
      'update' => 'App updates',
      _ => 'Notifications',
    };

/// Accent colour for a notification kind.
Color uniNotificationColor(String kind) => switch (kind) {
      'news' => Uni.blue,
      'message' => Uni.gold,
      'goal' => Uni.green,
      'red_card' => Uni.red,
      'result' => Uni.accent,
      'price_change' => Uni.green,
      'update' => Uni.blue,
      _ => Uni.accent,
    };

IconData uniNotificationIcon(String kind) => switch (kind) {
      'news' => Icons.campaign_outlined,
      'message' => Icons.mark_email_unread_outlined,
      'goal' => Icons.sports_soccer_outlined,
      'red_card' => Icons.style_outlined,
      'result' => Icons.emoji_events_outlined,
      'price_change' => Icons.trending_up_rounded,
      'update' => Icons.system_update_alt_rounded,
      _ => Icons.notifications_none_rounded,
    };

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.notification, required this.onTap});

  final UniNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final color = uniNotificationColor(n.kind);
    final unread = !n.isRead;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Uni.rCard),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        decoration: Uni.card(
          color: unread ? Uni.surface2 : Uni.surface,
          border: unread ? color.withValues(alpha: 0.5) : Uni.line,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(uniNotificationIcon(n.kind), color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(n.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Uni.title(13.5)),
                      ),
                      if (unread) ...[
                        const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration:
                              BoxDecoration(color: color, shape: BoxShape.circle),
                        ),
                      ],
                    ],
                  ),
                  if (n.body.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(n.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Uni.body(12, color: Uni.dim)),
                  ],
                  const SizedBox(height: 5),
                  Text(_relative(n.createdAt),
                      style: Uni.num(9.5,
                          color: Uni.faint, weight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _relative(DateTime when) {
    final d = DateTime.now().difference(when);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    return '${d.inDays}d';
  }
}

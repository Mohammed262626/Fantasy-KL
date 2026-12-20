import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_strings.dart';
import 'providers.dart';
import 'theme.dart';
import 'update/update_banner.dart';
import 'update/whats_new.dart';

/// Bottom-nav destinations in display order (path, label, icon).
const List<(String, String, IconData)> kUniNavItems = [
  ('/', 'Home', Icons.home_rounded),
  ('/leagues', 'Leagues', Icons.emoji_events_rounded),
  ('/fixtures', 'Fixtures', Icons.calendar_month_rounded),
  ('/feed', 'Feed', Icons.dynamic_feed_rounded),
  ('/more', 'More', Icons.more_horiz_rounded),
];

/// Identifies the inner nav capsule (used by layout tests).
const Key kUniNavCapsuleKey = ValueKey('uni-nav-capsule');

/// Bottom-nav shell: Home, Leagues, Fixtures, Feed, More.
/// Branches are kept alive (IndexedStack) so staged changes and scroll
/// positions survive tab switches. A pinned update banner sits above them.
///
/// The nav is a floating capsule (0.75rem from the edges) with a soft shadow,
/// the active tab tinted with the accent at 16%.
class UniShell extends ConsumerStatefulWidget {
  const UniShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<UniShell> createState() => _UniShellState();
}

class _UniShellState extends ConsumerState<UniShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(maybeShowUniWhatsNew(context, ref));
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasUpdate =
        ref.watch(uniPendingUpdateProvider).asData?.value != null;
    final notifUnread = ref.watch(uniUnreadCountProvider).value ?? 0;
    final navigationShell = widget.navigationShell;

    return Scaffold(
      backgroundColor: Uni.bg,
      body: Column(
        children: [
          if (hasUpdate)
            const SafeArea(
              bottom: false,
              child: UniUpdateBanner(),
            ),
          Expanded(
            child: hasUpdate
                ? MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: navigationShell,
                  )
                : navigationShell,
          ),
        ],
      ),
      bottomNavigationBar: UniBottomNav(
        currentIndex: navigationShell.currentIndex,
        unread: notifUnread,
        onTap: (i) => navigationShell.goBranch(
          i,
          initialLocation: i == navigationShell.currentIndex,
        ),
      ),
    );
  }
}

/// The floating bottom nav capsule.
///
/// Scaffold lays the bottom bar out with the *whole screen height* as its
/// loose constraint, so the bar must never let its content expand vertically:
/// each item's [Column] is `MainAxisSize.min` and the capsule shrink-wraps
/// (`Center(heightFactor: 1)`). Without that, the bar fills the screen, the
/// active pill's tint stretches top-to-bottom and the body collapses to zero.
///
/// Public so widget tests can pin this: it has to stay a short bar pinned to
/// the bottom at both phone and tablet widths.
class UniBottomNav extends StatelessWidget {
  const UniBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.unread = 0,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Unread notification count shown on the Feed tab.
  final int unread;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Center(
          // Shrink-wrap vertically so the capsule stays bar-height even
          // though the Scaffold hands it the full screen height.
          heightFactor: 1,
          child: ConstrainedBox(
            // On tablets the bar would otherwise span the whole screen and
            // the five tabs look huge; cap it and keep it centred.
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              key: kUniNavCapsuleKey,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Uni.surface,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: Uni.line),
                boxShadow: Uni.floatShadow,
              ),
              child: Row(
                children: [
                  for (var i = 0; i < kUniNavItems.length; i++)
                    Expanded(
                      child: _NavItem(
                        label: kUniNavItems[i].$2,
                        icon: kUniNavItems[i].$3,
                        active: currentIndex == i,
                        badge: kUniNavItems[i].$1 == '/feed' ? unread : 0,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
    this.badge = 0,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final color = active ? Uni.accent : Uni.dim;
    return Semantics(
      button: true,
      selected: active,
      label: s.t(label),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        splashColor: Uni.accent.withValues(alpha: 0.10),
        highlightColor: Colors.transparent,
        child: AnimatedContainer(
          duration: Uni.motion(context, 200),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            color: active
                ? Uni.accent.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            // Must be `min`: a max Column would stretch to the full screen
            // height that Scaffold offers this slot. See [UniBottomNav].
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(icon, size: 22, color: color),
                  if (badge > 0)
                    Positioned(
                      top: -5,
                      right: -7,
                      child: Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        constraints: const BoxConstraints(minWidth: 15),
                        decoration: BoxDecoration(
                          color: Uni.warnDot,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badge > 9 ? '9+' : '$badge',
                          textAlign: TextAlign.center,
                          style: Uni.num(8.5,
                              color: Colors.white, weight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                s.t(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Uni.body(10.5,
                    color: color,
                    weight: active ? FontWeight.w800 : FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

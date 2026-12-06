import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'theme.dart';
import 'update/update_banner.dart';

/// Bottom-nav shell: Home, Leagues, Fixtures, Feed, More.
/// Branches are kept alive (IndexedStack) so staged changes and scroll
/// positions survive tab switches. A pinned update banner sits above them.
class UniShell extends ConsumerWidget {
  const UniShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _items = [
    ('/', 'Home', Icons.home_rounded),
    ('/leagues', 'Leagues', Icons.emoji_events_rounded),
    ('/fixtures', 'Fixtures', Icons.calendar_month_rounded),
    ('/feed', 'Feed', Icons.dynamic_feed_rounded),
    ('/more', 'More', Icons.more_horiz_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasUpdate =
        ref.watch(uniPendingUpdateProvider).asData?.value != null;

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
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Uni.surface,
          border: Border(top: BorderSide(color: Uni.line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: Uni.navBarHeight,
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: _NavItem(
                      label: _items[i].$2,
                      icon: _items[i].$3,
                      active: navigationShell.currentIndex == i,
                      onTap: () => navigationShell.goBranch(
                        i,
                        initialLocation: i == navigationShell.currentIndex,
                      ),
                    ),
                  ),
              ],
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
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Uni.lime : Uni.faint;
    return InkWell(
      onTap: onTap,
      splashColor: Uni.lime.withValues(alpha: 0.08),
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 21, color: color),
          const SizedBox(height: 4),
          Text(
            label,
            style: Uni.body(9.5,
                color: color, weight: active ? FontWeight.w700 : FontWeight.w500),
          ),
          const SizedBox(height: 3),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: active ? 16 : 0,
            height: 2.5,
            decoration: BoxDecoration(
              color: Uni.lime,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}
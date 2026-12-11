import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'theme.dart';
import 'update/update_banner.dart';

/// Bottom-nav shell: Home, Leagues, Fixtures, Feed, More.
/// Branches are kept alive (IndexedStack) so staged changes and scroll
/// positions survive tab switches. A pinned update banner sits above them.
///
/// The nav is a floating capsule (0.75rem from the edges) with a soft shadow,
/// the active tab tinted with the accent at 16%.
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
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Center(
            // Loose constraints (tight width → loosened width, intrinsic
            // height) so the capsule can shrink instead of stretching.
            heightFactor: 1,
            child: ConstrainedBox(
              // On tablets the bar would otherwise span the whole screen and
              // the five tabs look huge; cap it and keep it centred.
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: Uni.surface,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: Uni.line),
                  boxShadow: Uni.floatShadow,
                ),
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
    final color = active ? Uni.accent : Uni.dim;
    return Semantics(
      button: true,
      selected: active,
      label: label,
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
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(
                label,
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

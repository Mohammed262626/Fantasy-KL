import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/notification_sync.dart';
import 'core/paper_theme.dart';
import 'core/push_banner.dart';
import 'core/theme.dart';
import 'core/update_banner.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';
import 'features/pitch/pitch_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/rules/rules_screen.dart';
import 'features/standings/standings_screen.dart';
import 'features/transfers/transfers_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  onAuthStateChange() {
    final db = Supabase.instance.client.auth;
    db.onAuthStateChange.listen((_) => refresh.value++);
  }

  // kick off listener once
  // (GoRouter provider persists for app lifetime)
  Future.microtask(onAuthStateChange);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = Supabase.instance.client.auth.currentSession;
      final loggingIn = state.matchedLocation == '/login';
      if (session == null) return loggingIn ? null : '/login';
      if (loggingIn) return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/rules',
        name: 'rules',
        builder: (context, state) => const RulesScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            builder: (_, _) => const HomeTab(),
          ),
          GoRoute(
            path: '/pitch',
            name: 'pitch',
            builder: (_, _) => const PitchScreen(),
          ),
          GoRoute(
            path: '/transfers',
            name: 'transfers',
            builder: (_, _) => const TransfersScreen(),
          ),
          GoRoute(
            path: '/fixtures',
            name: 'fixtures',
            builder: (_, _) => const PlaceholderTab(title: 'المباريات', icon: Icons.emoji_events),
          ),
          GoRoute(
            path: '/standings',
            name: 'standings',
            builder: (_, _) => const StandingsScreen(),
          ),
          GoRoute(
            path: '/profile',
            name: 'profile',
            builder: (_, _) => const ProfileScreen(),
          ),
        ],
      ),
    ],
  );
});

/// Bottom-nav shell with 80px thumb strip (design spec).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    return Scaffold(
      body: Column(
        children: [
          const NotificationSync(),
          const UpdateBanner(),
          const PushSync(),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: _KamsaNav(location: location),
    );
  }
}

/// Custom bottom nav — «ورق كسلا»: cream stub, ink rule, painted icons.
class _KamsaNav extends StatelessWidget {
  const _KamsaNav({required this.location});
  final String location;

  // (path, label, icon)
  static const _items = [
    ('/', 'الرئيسية', PIconType.home),
    ('/pitch', 'تشكيلتي', PIconType.shirt),
    ('/transfers', 'الانتقالات', PIconType.transfer),
    ('/fixtures', 'المباريات', PIconType.calendar),
    ('/standings', 'الترتيب', PIconType.podium),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: P.paper,
        border: Border(top: BorderSide(color: P.ink, width: 2)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final it in _items)
              Expanded(
                child: _NavItem(
                  label: it.$2,
                  icon: it.$3,
                  active: location == it.$1,
                  onTap: () => context.go(it.$1),
                ),
              ),
          ],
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
  final PIconType icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? P.green : P.muted;
    return Pressable(
      onTap: onTap,
      slide: 2,
      child: Container(
        height: 62,
        color: active ? P.paperShade : Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PIcon(icon, size: 21, color: color, stroke: active ? 2.1 : 1.8),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: PFont.display,
                fontSize: 10,
                height: 1,
                fontWeight: active ? FontWeight.w900 : FontWeight.w500,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              width: 16,
              height: 2.5,
              child: active
                  ? const DecoratedBox(
                      decoration: BoxDecoration(color: P.rust),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class PlaceholderTab extends StatelessWidget {
  const PlaceholderTab({super.key, required this.title, required this.icon});
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: K.textDim),
            const SizedBox(height: 12),
            Text('$title — قيد البناء', style: const TextStyle(color: K.textDim)),
          ],
        ),
      ),
    );
  }
}

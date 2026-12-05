import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/app_lifecycle.dart';
import 'core/notification_sync.dart';
import 'core/paper_theme.dart';
import 'core/push_banner.dart';
import 'core/theme.dart';
import 'core/update_banner.dart';
import 'features/auth/login_screen.dart';
import 'features/fixtures/fixtures_screen.dart';
import 'features/home/home_screen.dart';
import 'features/pitch/pitch_screen.dart';
import 'features/pitch/squad_builder_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/rules/rules_screen.dart';
import 'features/standings/standings_screen.dart';
import 'features/update/update_screen.dart';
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
      GoRoute(
        path: '/update',
        name: 'update',
        builder: (context, state) => const UpdateScreen(),
      ),
      // first-time squad selection — full-screen flow, no bottom nav
      GoRoute(
        path: '/build-squad',
        name: 'build-squad',
        builder: (context, state) => const SquadBuilderScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => HomeShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            pageBuilder: (context, state) => _tabPage(state, const HomeTab()),
          ),
          GoRoute(
            path: '/pitch',
            name: 'pitch',
            pageBuilder: (context, state) => _tabPage(state, const PitchScreen()),
          ),
          GoRoute(
            path: '/transfers',
            name: 'transfers',
            pageBuilder: (context, state) => _tabPage(state, const TransfersScreen()),
          ),
          GoRoute(
            path: '/fixtures',
            name: 'fixtures',
            pageBuilder: (context, state) => _tabPage(state, const FixturesScreen()),
          ),
          GoRoute(
            path: '/standings',
            name: 'standings',
            pageBuilder: (context, state) => _tabPage(state, const StandingsScreen()),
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

/// Shell tab page with a soft paper-style transition: fade + a 6px rise.
/// Keeps tab switches from feeling like a hard cut.
Page<void> _tabPage(GoRouterState state, Widget child) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 190),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      transitionsBuilder: (context, animation, secondary, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.014), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

/// Bottom-nav shell with 80px thumb strip (design spec).
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    return Scaffold(
      body: AppLifecycleSync(
        child: Column(
          children: [
            const NotificationSync(),
            const UpdateBanner(),
            const PushSync(),
            Expanded(child: child),
          ],
        ),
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
      decoration: BoxDecoration(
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
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: active ? 1 : 0),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) {
        final color = Color.lerp(P.muted, P.green, t)!;
        return Pressable(
          onTap: onTap,
          slide: 2,
          child: Container(
            height: 62,
            color: Color.lerp(Colors.transparent, P.paperShade, t),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PIcon(icon, size: 21, color: color, stroke: 1.8 + 0.3 * t),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: PFont.display,
                    fontSize: 10,
                    height: 1,
                    fontWeight: FontWeight.lerp(FontWeight.w500, FontWeight.w900, t),
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  width: 16 * t,
                  height: 2.5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: P.rust.withValues(alpha: t),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
            Text('$title — قيد البناء', style: TextStyle(color: K.textDim)),
          ],
        ),
      ),
    );
  }
}

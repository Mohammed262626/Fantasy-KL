import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme.dart';
import 'core/notification_sync.dart';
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
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: _KamsaNav(location: location),
    );
  }
}

/// Custom bottom nav — 1:1 with design/14-home (80px, cyan active + glowing dot).
class _KamsaNav extends StatelessWidget {
  const _KamsaNav({required this.location});
  final String location;

  static const _cyanNav = Color(0xFF22D3EE);

  // (path, label, inactive icon, active icon)
  static const _items = [
    ('/', 'الرئيسية', Icons.home_outlined, Icons.home),
    ('/pitch', 'تشكيلتي', Icons.sports_soccer, Icons.sports_soccer),
    ('/transfers', 'الانتقالات', Icons.swap_horiz, Icons.swap_horiz),
    ('/fixtures', 'المباريات', Icons.calendar_month_outlined, Icons.calendar_month),
    ('/standings', 'الترتيب', Icons.leaderboard_outlined, Icons.leaderboard),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: K.homeTop.withValues(alpha: 0.95),
        border: Border(top: BorderSide(color: K.cyan.withValues(alpha: 0.2))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              for (final it in _items)
                Expanded(
                  child: InkWell(
                    onTap: () => context.go(it.$1),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          height: 26,
                          width: 26,
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                location == it.$1 ? it.$4 : it.$3,
                                size: 24,
                                color: location == it.$1 ? _cyanNav : K.textDim,
                              ),
                              if (location == it.$1)
                                Positioned(
                                  bottom: -5,
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: _cyanNav,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          it.$2,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: location == it.$1 ? FontWeight.w700 : FontWeight.w500,
                            color: location == it.$1 ? _cyanNav : K.textDim,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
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

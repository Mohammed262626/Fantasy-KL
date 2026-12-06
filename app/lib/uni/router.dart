import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_screen.dart';
import 'feed/feed_screen.dart';
import 'fixtures/fixtures_screen.dart';
import 'home/home_screen.dart';
import 'leagues/leagues_screen.dart';
import 'more/more_screen.dart';
import 'shell.dart';
import 'splash_screen.dart';

/// Router for the university app. Session gate + the five-tab shell.
final uniRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  final sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
    refresh.value++;
  });

  ref.onDispose(() {
    sub.cancel();
    refresh.dispose();
  });

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final session = Supabase.instance.client.auth.currentSession;
      final loc = state.matchedLocation;

      // The splash owns its own short timer, then routes by session.
      if (loc == '/splash') return null;

      if (session == null) return loc == '/login' ? null : '/login';
      if (loc == '/login') return '/';

      // Logged-in users with no squad will be sent to /squad in step 3,
      // once the squad tables/read model exist.
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const AuthScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => UniShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            name: 'home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: '/leagues',
            name: 'leagues',
            builder: (context, state) => const LeaguesScreen(),
          ),
          GoRoute(
            path: '/fixtures',
            name: 'fixtures',
            builder: (context, state) => const FixturesScreen(),
          ),
          GoRoute(
            path: '/feed',
            name: 'feed',
            builder: (context, state) => const FeedScreen(),
          ),
          GoRoute(
            path: '/more',
            name: 'more',
            builder: (context, state) => const MoreScreen(),
          ),
        ],
      ),
    ],
  );
});
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin/admin_screen.dart';
import 'auth/auth_screen.dart';
import 'auth/change_password_screen.dart';
import 'feed/feed_screen.dart';
import 'fixtures/fixtures_screen.dart';
import 'fixtures/match_details_screen.dart';
import 'fixtures/match_editor_screen.dart';
import 'home/home_screen.dart';
import 'leagues/league_detail_screen.dart';
import 'leagues/leagues_screen.dart';
import 'leagues/rival_team_screen.dart';
import 'more/more_screen.dart';
import 'more/report_problem.dart';
import 'notifications/notifications_screen.dart';
import 'providers.dart';
import 'settings.dart';
import 'shell.dart';
import 'splash_screen.dart';
import 'squad/squad_screen.dart';
import 'update/update_screen.dart';

/// Router for the university app. Session gate + the five-tab shell.
final uniRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  final sub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
    // A different user (or a sign-out) must not inherit any of the previous
    // account's cached data — squad, profile, admin flag, staged transfers…
    if (data.event == AuthChangeEvent.signedOut) uniRecoveryPending = false;
    invalidateUniUserData(ref.invalidate);
    refresh.value++;
  });

  ref.onDispose(() {
    sub.cancel();
    refresh.dispose();
  });

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) async {
      final session = Supabase.instance.client.auth.currentSession;
      final loc = state.matchedLocation;

      // The splash owns its own short timer, then routes by session.
      if (loc == '/splash') return null;

      if (session == null) {
        // A reset link that failed to verify leaves no session: drop the flag
        // so a later normal sign-in is not forced back to change-password.
        uniRecoveryPending = false;
        return loc == '/login' ? null : '/login';
      }
      if (loc == '/login') return '/';

      // Opened from a password-reset e-mail link: set a new password first.
      if (uniRecoveryPending) {
        return loc == '/change-password' ? null : '/change-password';
      }

      // A temporary password from the admins must be replaced before anything
      // else opens. The check is cheap and cached; a backend hiccup must never
      // trap the user, so a failure is treated as "nothing pending".
      bool pendingReset;
      try {
        pendingReset = await ref.read(uniPasswordResetPendingProvider.future);
      } catch (_) {
        pendingReset = false;
      }
      if (pendingReset) return loc == '/change-password' ? null : '/change-password';
      if (loc == '/change-password') return '/';

      // Lifecycle gate: signed in without a squad -> squad selection.
      // Admins can open the panel without building a squad, so they are exempt.
      bool hasSquad;
      try {
        final squad = await ref.read(uniSquadProvider.future);
        hasSquad = squad != null;
      } catch (_) {
        // A backend hiccup should not trap the user in a redirect loop.
        hasSquad = true;
      }

      if (loc == '/squad') return hasSquad ? '/' : null;
      if (!hasSquad) {
        var isAdmin = false;
        try {
          isAdmin = await ref.read(uniIsAdminProvider.future);
        } catch (_) {}
        // An admin may still open the management panel and the updater before
        // building a squad, but every other route — home / My Team included —
        // needs a team first. Otherwise an admin with no squad lands on an
        // empty My Team and never sees the squad-selection screen.
        if (isAdmin && (loc == '/admin' || loc == '/update')) return null;
        return '/squad';
      }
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
      GoRoute(
        path: '/change-password',
        name: 'change-password',
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/squad',
        name: 'squad',
        builder: (context, state) => const SquadScreen(),
      ),
      GoRoute(
        path: '/admin',
        name: 'admin',
        builder: (context, state) => const AdminScreen(),
      ),
      GoRoute(
        path: '/match/:id',
        name: 'match',
        builder: (context, state) =>
            MatchDetailsScreen(fixtureId: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            name: 'match-edit',
            builder: (context, state) =>
                MatchEditorScreen(fixtureId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: '/update',
        name: 'update',
        builder: (context, state) => const UniUpdateScreen(),
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/report',
        name: 'report',
        builder: (context, state) => const ReportProblemScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            UniShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                name: 'home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/leagues',
                name: 'leagues',
                builder: (context, state) => const LeaguesScreen(),
              ),
              GoRoute(
                path: '/leagues/team/:squadId',
                name: 'rival-team',
                builder: (context, state) => RivalTeamScreen(
                  squadId: state.pathParameters['squadId']!,
                  teamName: state.uri.queryParameters['name'],
                  rank: int.tryParse(state.uri.queryParameters['rank'] ?? ''),
                ),
              ),
              GoRoute(
                path: '/leagues/:id',
                name: 'league-detail',
                builder: (context, state) =>
                    LeagueDetailScreen(leagueId: state.pathParameters['id']!),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/fixtures',
                name: 'fixtures',
                builder: (context, state) => const FixturesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/feed',
                name: 'feed',
                builder: (context, state) => const FeedScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                name: 'more',
                builder: (context, state) => const MoreScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

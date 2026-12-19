// University Fantasy League — Flutter Web entrypoint (iPhone / desktop browser).
//
//   flutter build web --release -t lib/web_main.dart \
//     --dart-define=SUPABASE_URL=https://tkcxgnzqnwbzmodpnaeu.supabase.co \
//     --dart-define=SUPABASE_PUBLISHABLE_KEY=...
//
// Unlike the Android entry (lib/uni_main.dart), a browser cannot read the
// bundled `.env`: the app is served over HTTPS while `.env` points at the HTTP
// LAN address (mixed-content blocking, and the LAN host is unreachable from
// other devices). So the Supabase endpoint comes from --dart-define, exactly
// like the admin web app (lib/admin_main.dart).
//
// Push (FCM) and local notifications are Android-only; PushService.init()
// already no-ops on web.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'uni/app.dart';
import 'uni/settings.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts are bundled in pubspec — no runtime fetching.
  GoogleFonts.config.allowRuntimeFetching = false;

  if (_supabaseUrl.isEmpty || _supabaseKey.isEmpty) {
    runApp(const _ConfigError());
    return;
  }

  // A password-reset e-mail redirects to /change-password#...&type=recovery.
  // Record it before Supabase consumes (and clears) the URL, so the router can
  // hold the user on the change-password screen.
  final boot = Uri.base;
  if (boot.fragment.contains('type=recovery') ||
      boot.queryParameters['type'] == 'recovery') {
    uniRecoveryPending = true;
  }

  await Supabase.initialize(
    url: _supabaseUrl,
    publishableKey: _supabaseKey,
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: true,
      persistSession: true,
      // Implicit flow so a reset link requested in the Android app works when
      // opened in this browser (PKCE would need the requesting device).
      authFlowType: AuthFlowType.implicit,
    ),
  );

  // "Keep me signed in" off → drop the persisted session before the router
  // runs, so the manager lands on /login after every fresh load.
  final prefs = await SharedPreferences.getInstance();
  final remember = prefs.getBool(kUniRememberSessionKey) ?? true;
  if (!remember && Supabase.instance.client.auth.currentSession != null) {
    try {
      await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // A local sign-out should not block startup; the router will bounce to
      // /login on the next auth event if the session is really gone.
    }
  }

  runApp(const ProviderScope(child: UniApp()));
}

/// Shown when the build was made without the Supabase --dart-define values.
class _ConfigError extends StatelessWidget {
  const _ConfigError();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Color(0xFF0A0F0D),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Build misconfigured: pass --dart-define=SUPABASE_URL and '
              '--dart-define=SUPABASE_PUBLISHABLE_KEY.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFFEEF3EA), fontSize: 16),
            ),
          ),
        ),
      ),
    );
  }
}

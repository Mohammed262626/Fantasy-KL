// University Fantasy League — new app entrypoint.
//
//   flutter run   -t lib/uni_main.dart
//   flutter build apk --release -t lib/uni_main.dart
//
// Kept separate from lib/main.dart so the released KaMSA paper app (v1.9.0)
// remains untouched while this build grows step by step.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/push.dart';
import 'core/supabase.dart';
import 'uni/app.dart';
import 'uni/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The university app is portrait-only (Android manifest + iOS plist too).
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // Fonts are bundled in pubspec — no runtime fetching.
  GoogleFonts.config.allowRuntimeFetching = false;

  await dotenv.load();
  await initSupabase();

  // Firebase Cloud Messaging: no-ops when the FCM_* keys are absent, so the
  // app still builds and runs without Firebase configured.
  await PushService.instance.init();

  // "Keep me signed in" off → drop the persisted session before the router
  // runs, so the manager lands on /login after every fresh launch.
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
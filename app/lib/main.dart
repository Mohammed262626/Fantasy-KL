import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/notifications.dart';
import 'core/push.dart';
import 'core/supabase.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // All fonts are bundled via pubspec (assets/fonts) — never fetch at runtime.
  // Keeps typography working offline / on-device.
  GoogleFonts.config.allowRuntimeFetching = false;
  await dotenv.load();
  await initSupabase();
  await NotificationService.instance.init();
  // No-ops when FCM_* keys are absent — local notifications carry on.
  await PushService.instance.init();

  // "تذكرني" off → a restored session is discarded on cold start.
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('remember_login') == false) {
    await Supabase.instance.client.auth.signOut();
  }

  runApp(const ProviderScope(child: FantasyApp()));
}

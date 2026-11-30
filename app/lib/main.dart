import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/notifications.dart';
import 'core/push.dart';
import 'core/theme_mode.dart';
import 'core/supabase.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // All fonts are bundled via pubspec (assets/fonts) — never fetch at runtime.
  // Keeps typography working offline / on-device.
  GoogleFonts.config.allowRuntimeFetching = false;

  // Release builds paint a blank screen when a widget fails to build. Show the
  // error text instead, so a broken screen is diagnosable from a screenshot.
  if (kReleaseMode) {
    ErrorWidget.builder = (details) => Container(
      color: const Color(0xFFF3EBDB),
      alignment: Alignment.topCenter,
      padding: const EdgeInsets.all(16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('مشكلة في العرض',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF8E3B2C))),
            const SizedBox(height: 8),
            Text(details.exceptionAsString(),
                style: const TextStyle(fontSize: 12, color: Color(0xFF1F1710))),
          ],
        ),
      ),
    );
  }

  await dotenv.load();
  await initSupabase();
  await NotificationService.instance.init();
  // No-ops when FCM_* keys are absent — local notifications carry on.
  await PushService.instance.init();

  // "تذكرني" off → a restored session is discarded on cold start.
  await ThemePrefs.load();
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('remember_login') == false) {
    await Supabase.instance.client.auth.signOut();
  }

  runApp(const ProviderScope(child: FantasyApp()));
}

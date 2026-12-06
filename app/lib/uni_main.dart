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

import 'core/supabase.dart';
import 'uni/app.dart';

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

  runApp(const ProviderScope(child: UniApp()));
}
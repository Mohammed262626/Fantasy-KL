import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Connected project: KaMSA Fantasy League (dzruizrqvzrxrjaucyie)
Future<void> initSupabase() async {
  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    publishableKey: dotenv.env['SUPABASE_PUBLISHABLE_KEY']!,
    authOptions: const FlutterAuthClientOptions(
      autoRefreshToken: true,
      persistSession: true,
      // Implicit flow: a reset link requested in the Android app must work when
      // opened in any browser. PKCE stores its verifier on the requesting
      // device and fails cross-device.
      authFlowType: AuthFlowType.implicit,
    ),
  );
}

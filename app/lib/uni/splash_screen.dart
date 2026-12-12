import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'theme.dart';
import 'widgets.dart';
import '../l10n/app_strings.dart';

/// First frame: brand + session check. Hands off to /login or the shell.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 900), _decide);
  }

  void _decide() {
    if (!mounted) return;
    final session = Supabase.instance.client.auth.currentSession;
    context.go(session == null ? '/login' : '/');
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Uni.bg,
      body: PitchBackdrop(
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const KamsaLogo(width: 232),
                const SizedBox(height: 22),
                Text('UNIVERSITY', style: Uni.num(11, color: Uni.accent)),
                const SizedBox(height: 6),
                Text('Fantasy League',
                    style: Uni.title(26, weight: FontWeight.w700)),
                const SizedBox(height: 30),
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Uni.accent.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 12),
                Text(AppStrings.of(context).t('Checking your session…'),
                    style: Uni.body(11, color: Uni.faint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../widgets.dart';

/// Squad Selection (screen 1). The real builder lands in step 3.
/// Until then this gate keeps the lifecycle correct: a signed-in manager
/// without a squad cannot reach the main shell.
class SquadScreen extends StatefulWidget {
  const SquadScreen({super.key});

  @override
  State<SquadScreen> createState() => _SquadScreenState();
}

class _SquadScreenState extends State<SquadScreen> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final meta = user?.userMetadata ?? const {};
    final team = ((meta['team_name'] ?? meta['display_name'] ?? '') as String)
        .trim();
    final email = user?.email ?? '';

    return Scaffold(
      backgroundColor: Uni.bg,
      body: PitchBackdrop(
        opacity: 0.65,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const UniLogo(size: 40),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Squad Selection', style: Uni.title(18)),
                        Text('One time only', style: Uni.body(10.5, color: Uni.faint)),
                      ],
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Sign out',
                      onPressed: _signingOut ? null : _signOut,
                      icon: const Icon(Icons.logout, size: 20, color: Uni.dim),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
                  decoration: Uni.card(),
                  child: Column(
                    children: [
                      Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: Uni.lime.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: Uni.lime.withValues(alpha: 0.45), width: 1.2),
                        ),
                        child: const Icon(Icons.groups_rounded,
                            size: 30, color: Uni.lime),
                      ),
                      const SizedBox(height: 16),
                      Text('Welcome${team.isEmpty ? '' : ', $team'}',
                          textAlign: TextAlign.center,
                          style: Uni.title(20)),
                      const SizedBox(height: 6),
                      Text(
                        'Your club is registered. The 100.0m squad builder — '
                        '2 GK · 5 DEF · 5 MID · 3 FWD, max 3 per club — lands in step 3.',
                        textAlign: TextAlign.center,
                        style: Uni.body(12.5, color: Uni.dim),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Uni.surface2,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Uni.line),
                        ),
                        child: Text(email.isEmpty ? 'No squad yet' : email,
                            style: Uni.body(10.5, color: Uni.faint)),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Uni.surface2,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Uni.line),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.construction_rounded,
                                size: 17, color: Uni.gold),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Build step 3 — squad builder & confirm.',
                                style: Uni.body(11, color: Uni.gold),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  'The main app unlocks as soon as your squad is saved.',
                  textAlign: TextAlign.center,
                  style: Uni.body(10.5, color: Uni.faint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
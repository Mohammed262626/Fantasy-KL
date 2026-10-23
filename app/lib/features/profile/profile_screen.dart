import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';

/// حسابي — My Profile (design/04-my-profile)
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    final headline = Theme.of(context).textTheme.headlineSmall;

    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // identity
          Container(
            padding: const EdgeInsets.all(20),
            decoration: kCard(radius: KRadius.xl),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: K.row,
                  child: const Icon(Icons.person, size: 40, color: K.cyan),
                ),
                const SizedBox(height: 12),
                Text(user?.email ?? 'غير مسجل', style: headline?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // game stats teaser
          Container(
            padding: const EdgeInsets.all(16),
            decoration: kCard(color: K.row),
            child: const Text(
              'إحصائياتك تظهر بعد مشاركتك في أول جولة',
              style: TextStyle(color: K.textDim, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),

          // actions
          _ActionTile(
            icon: Icons.menu_book_outlined,
            label: 'قواعد اللعبة',
            onTap: () => GoRouter.of(context).push('/rules'),
          ),
          _ActionTile(
            icon: Icons.logout,
            label: 'تسجيل الخروج',
            danger: true,
            onTap: () async {
              try {
                await db.auth.signOut();
              } catch (_) {
                // offline / already-revoked token: still leave the session UI
              }
              if (context.mounted) GoRouter.of(context).go('/login');
            },
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.label, required this.onTap, this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: K.navy,
        borderRadius: KRadius.lg,
        child: InkWell(
          onTap: onTap,
          borderRadius: KRadius.lg,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(borderRadius: KRadius.lg, border: Border.all(color: K.divider)),
            child: Row(
              children: [
                Icon(icon, color: danger ? K.red : K.cyan, size: 22),
                const SizedBox(width: 12),
                Text(label, style: TextStyle(color: danger ? K.red : K.text, fontWeight: FontWeight.w600)),
                const Spacer(),
                const Icon(Icons.chevron_left, color: K.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

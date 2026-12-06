import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

/// Screen 8 — profile, rules, settings, logout, admin link.
class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  bool _loggingOut = false;

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    await Supabase.instance.client.auth.signOut();
    // The router's auth listener returns to /login.
  }

  @override
  Widget build(BuildContext context) {
    final team = ref.watch(uniTeamNameProvider);
    final email = ref.watch(uniEmailProvider);
    final isAdmin = ref.watch(uniIsAdminProvider).value ?? false;

    return UniPage(
      title: 'More',
      subtitle: 'Account & league info',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: Uni.card(),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Uni.lime.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                    border: Border.all(color: Uni.lime.withValues(alpha: 0.4)),
                  ),
                  child: Text(_initials(team),
                      style: Uni.title(16, color: Uni.lime)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(team, style: Uni.title(15)),
                      const SizedBox(height: 2),
                      Text(email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.body(10.5, color: Uni.dim)),
                    ],
                  ),
                ),
                if (isAdmin)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Uni.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Uni.gold.withValues(alpha: 0.4)),
                    ),
                    child: Text('ADMIN', style: Uni.num(8, color: Uni.gold)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: Uni.card(),
            child: Column(
              children: [
                _row(Icons.menu_book_outlined, 'Rules & scoring',
                    onTap: _showRules),
                const Divider(),
                _row(Icons.settings_outlined, 'Settings', onTap: _showSettings),
                if (isAdmin) ...[
                  const Divider(),
                  _row(
                    Icons.admin_panel_settings_outlined,
                    'Admin Panel',
                    color: Uni.gold,
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Admin Panel arrives in step 6.'),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _loggingOut ? null : _logout,
              icon: _loggingOut
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout, size: 18),
              label: Text(_loggingOut ? 'Signing out…' : 'Log out'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Uni.red,
                side: BorderSide(color: Uni.red.withValues(alpha: 0.45)),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                textStyle: Uni.title(13),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text('University Fantasy League',
                style: Uni.body(9.5, color: Uni.faint)),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label,
      {VoidCallback? onTap, Color? color}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(icon, size: 19, color: color ?? Uni.dim),
              const SizedBox(width: 11),
              Expanded(
                child: Text(label,
                    style: Uni.body(13.5, color: color ?? Uni.text)),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right, size: 18, color: Uni.faint),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRules() async {
    final rules = <(String, String)>[
      ('Appearance', '1 pt under 60 min · 2 pts from 60 min'),
      ('Goals', 'GK / DEF 6 · MID 5 · FWD 4'),
      ('Assists', '3 pts'),
      ('Clean sheet', 'GK / DEF 4 · MID 1'),
      ('Cards', 'Yellow -1 · Red -3'),
      ('Captain', 'Double points (x2)'),
      ('Auto-sub', 'A starter with 0 minutes is replaced by the first valid sub in order'),
      ('Deadline', 'Every gameweek locks at its deadline — transfers and lineup changes are disabled'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Uni.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Rules & scoring', style: Uni.title(18)),
              const SizedBox(height: 4),
              Text('FPL-style scoring for the university league.',
                  style: Uni.body(10.5, color: Uni.dim)),
              const SizedBox(height: 12),
              for (final r in rules)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(top: 5, right: 8),
                        decoration: const BoxDecoration(
                            color: Uni.lime, shape: BoxShape.circle),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.$1, style: Uni.title(11.5)),
                            Text(r.$2, style: Uni.body(10.5, color: Uni.dim)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Uni.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Settings', style: Uni.title(18)),
              const SizedBox(height: 10),
              _settingRow('Theme', 'Dark (fixed for this build)'),
              const Divider(),
              _settingRow('League', 'University League 2026/27'),
              const Divider(),
              _settingRow('Notifications', 'Coming with the admin panel'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Text(label, style: Uni.body(12.5, color: Uni.dim)),
            const Spacer(),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: Uni.body(12, color: Uni.text)),
            ),
          ],
        ),
      );

  static String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'U';
    if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
    return '${words[0][0]}${words[1][0]}'.toUpperCase();
  }
}
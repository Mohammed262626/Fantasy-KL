import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../widgets.dart';

/// More — profile, rules, settings, logout (and the admin link for admins).
/// The profile card and logout are live; the rest lands in step 5/6.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  bool _loggingOut = false;

  String get _teamName {
    final user = Supabase.instance.client.auth.currentUser;
    final meta = user?.userMetadata ?? const {};
    final name = (meta['team_name'] ?? meta['display_name'] ?? '') as String;
    return name.trim().isEmpty ? 'My Club' : name.trim();
  }

  String get _email =>
      Supabase.instance.client.auth.currentUser?.email ?? '—';

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    await Supabase.instance.client.auth.signOut();
    // The router's auth listener redirects to /login.
  }

  Widget _row(IconData icon, String label, {VoidCallback? onTap, Color? color}) {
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

  @override
  Widget build(BuildContext context) {
    return UniPage(
      title: 'More',
      subtitle: 'Account & league info',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: Uni.card(),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Uni.lime.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: Uni.lime.withValues(alpha: 0.4)),
                  ),
                  child: Text(_initials(_teamName),
                      style: Uni.title(15, color: Uni.lime)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_teamName, style: Uni.title(15)),
                      const SizedBox(height: 2),
                      Text(_email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Uni.body(11, color: Uni.dim)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: Uni.card(),
            child: Column(
              children: [
                _row(Icons.menu_book_outlined, 'Rules', onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Rules arrive in step 5.')),
                  );
                }),
                const Divider(),
                _row(Icons.settings_outlined, 'Settings', onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Settings arrive in step 5.')),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 18),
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
        ],
      ),
    );
  }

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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers.dart';
import '../settings.dart';
import '../theme.dart';
import '../update/update_banner.dart';
import '../widgets.dart';
import '../../core/app_info.dart';

/// Screen 8 — profile, rules, logout, admin link.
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
    final profile = ref.watch(uniProfileProvider).value;
    final isAdmin = ref.watch(uniIsAdminProvider).value ?? false;
    final batch = (profile?.batch ?? '').trim();
    final settings = ref.watch(uniSettingsProvider).value;
    final info = ref.watch(appInfoProvider).value;
    final update =
        ref.watch(uniPendingUpdateProvider).asData?.value;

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
                      if (batch.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Uni.blue.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Uni.blue.withValues(alpha: 0.35)),
                          ),
                          child: Text('Batch $batch',
                              style: Uni.num(8, color: Uni.blue)),
                        ),
                      ],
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
                if (isAdmin) ...[
                  const Divider(),
                  _row(
                    Icons.admin_panel_settings_outlined,
                    'Admin Panel',
                    color: Uni.gold,
                    onTap: () => context.push('/admin'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: Uni.card(),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
              children: [
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  value: settings?.autoUpdate ?? true,
                  onChanged: settings == null
                      ? null
                      : (v) async {
                          await ref
                              .read(uniSettingsProvider.notifier)
                              .setAutoUpdate(v);
                          if (v) {
                            ref.invalidate(uniLatestReleaseProvider);
                            ref.invalidate(uniPendingUpdateProvider);
                          }
                        },
                  activeTrackColor: Uni.lime.withValues(alpha: 0.35),
                  activeThumbColor: Uni.lime,
                  secondary: Icon(Icons.system_update_alt_rounded,
                      size: 19, color: Uni.dim),
                  title: Text('Automatic updates', style: Uni.body(13.5)),
                  subtitle: Text(
                    'Check for a new version every time the app opens.',
                    style: Uni.body(9.5, color: Uni.faint),
                  ),
                ),
                const Divider(),
                SwitchListTile.adaptive(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  value: settings?.rememberSession ?? true,
                  onChanged: settings == null
                      ? null
                      : (v) => ref
                          .read(uniSettingsProvider.notifier)
                          .setRememberSession(v),
                  activeTrackColor: Uni.lime.withValues(alpha: 0.35),
                  activeThumbColor: Uni.lime,
                  secondary:
                      Icon(Icons.lock_outline_rounded, size: 19, color: Uni.dim),
                  title: Text('Keep me signed in', style: Uni.body(13.5)),
                  subtitle: Text(
                    'Takes effect the next time the app starts.',
                    style: Uni.body(9.5, color: Uni.faint),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.brightness_6_rounded,
                              size: 19, color: Uni.dim),
                          const SizedBox(width: 12),
                          Text('Appearance', style: Uni.body(13.5)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _ThemeSeg(
                        mode: settings?.themeMode ?? ThemeMode.system,
                        onChanged: settings == null
                            ? null
                            : (m) => ref
                                .read(uniSettingsProvider.notifier)
                                .setThemeMode(m),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                _row(
                  update == null
                      ? Icons.cloud_download_outlined
                      : Icons.download_for_offline_rounded,
                  update == null ? 'Check for updates' : 'Update available',
                  color: update == null ? null : Uni.lime,
                  trailing: update == null
                      ? null
                      : Text(update.tag,
                          style: Uni.num(10, color: Uni.lime)),
                  onTap: _checkUpdates,
                ),
                const Divider(),
                _row(
                  Icons.info_outline_rounded,
                  'App version',
                  trailing: Text(
                    info == null ? '—' : appVersionLabel(info),
                    style: Uni.body(10.5, color: Uni.dim),
                  ),
                ),
              ],
            ),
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

  Future<void> _checkUpdates() async {
    ref.invalidate(uniLatestReleaseProvider);
    ref.invalidate(uniPendingUpdateProvider);
    final release = await ref.read(uniLatestReleaseProvider.future);
    if (!mounted) return;
    if (release == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are on the latest version.')),
      );
      return;
    }
    await context.push('/update');
    if (mounted) ref.invalidate(uniPendingUpdateProvider);
  }

  Widget _row(IconData icon, String label,
      {VoidCallback? onTap, Color? color, Widget? trailing}) {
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
              trailing ??
                  (onTap != null
                      ? Icon(Icons.chevron_right, size: 18, color: Uni.faint)
                      : const SizedBox.shrink()),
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
                        decoration: BoxDecoration(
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

/// System / Light / Dark segmented control (44px targets).
class _ThemeSeg extends StatelessWidget {
  const _ThemeSeg({required this.mode, required this.onChanged});

  final ThemeMode mode;
  final ValueChanged<ThemeMode>? onChanged;

  static const _opts = [
    (ThemeMode.system, 'System', Icons.brightness_auto_rounded),
    (ThemeMode.light, 'Light', Icons.light_mode_rounded),
    (ThemeMode.dark, 'Dark', Icons.dark_mode_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Uni.surface2,
        borderRadius: BorderRadius.circular(Uni.rBtn),
      ),
      child: Row(
        children: [
          for (final o in _opts)
            Expanded(
              child: Semantics(
                button: true,
                selected: mode == o.$1,
                label: '${o.$2} theme',
                child: InkWell(
                  onTap: onChanged == null ? null : () => onChanged!(o.$1),
                  borderRadius: BorderRadius.circular(Uni.rCardSm),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 44,
                    decoration: BoxDecoration(
                      color: mode == o.$1 ? Uni.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(Uni.rCardSm),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(o.$3,
                            size: 16,
                            color: mode == o.$1 ? Uni.onAccent : Uni.dim),
                        const SizedBox(width: 6),
                        Text(
                          o.$2,
                          style: Uni.body(12,
                              weight: FontWeight.w700,
                              color: mode == o.$1 ? Uni.onAccent : Uni.dim),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
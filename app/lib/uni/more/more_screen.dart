import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_strings.dart';
import '../providers.dart';
import '../settings.dart';
import '../theme.dart';
import '../update/update_banner.dart';
import '../widgets.dart';
import '../../core/app_info.dart';
import 'status_tab.dart';

/// Screen 8 — profile, rules, logout, admin link.
class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  bool _loggingOut = false;
  bool _refreshing = false;

  /// 0 = Status (default), 1 = the original More content.
  int _tab = 0;

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    await Supabase.instance.client.auth.signOut();
    // The router's auth listener also clears these; doing it here as well keeps
    // the admin flag/profile from flashing on the login screen.
    invalidateUniUserData(ref.invalidate);
    // The router's auth listener returns to /login.
  }

  /// Rename the club everywhere it is shown: the auth metadata (profile) and
  /// the squad row the standings are built from.
  Future<void> _editTeamName() async {
    final s = AppStrings.of(context);
    final current = ref.read(uniTeamNameProvider);
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('Change team name'), style: Uni.title(17)),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: s.t('Team name'),
            hintText: s.t('e.g. Faculty FC'),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(s.t('Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == current) return;
    try {
      final db = Supabase.instance.client;
      await db.auth.updateUser(UserAttributes(data: {
        'team_name': trimmed,
        'display_name': trimmed,
      }));
      final squad = ref.read(uniSquadProvider).value;
      if (squad != null) {
        await db.from('uni_squads').update({'name': trimmed}).eq('id', squad.id);
      }
      ref.invalidate(uniTeamNameProvider);
      ref.invalidate(uniSquadProvider);
      if (!mounted) return;
      showUniToast(context, s.t('Team name updated.'));
    } catch (_) {
      if (mounted) {
        showUniToast(context, s.t('Could not update the team name.'), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final team = ref.watch(uniTeamNameProvider);
    final email = ref.watch(uniEmailProvider);
    final profile = ref.watch(uniProfileProvider).value;
    final isAdmin = ref.watch(uniIsAdminProvider).value ?? false;
    final batch = (profile?.batch ?? '').trim();
    final settings = ref.watch(uniSettingsProvider).value;
    final info = ref.watch(appInfoProvider).value;
    final update =
        ref.watch(uniPendingUpdateProvider).asData?.value;

    final statusGw = ref.watch(uniStatusGameweekProvider).value;

    return UniPage(
      title: _tab == 0 ? s.t('Status') : s.t('More'),
      subtitle: _tab == 0
          ? (statusGw == null
              ? s.t('Nothing here yet.')
              : '${s.t('Gameweek')} ${statusGw.number}')
          : s.t('Account & league info'),
      actions: _tab == 0
          ? [
              IconButton(
                tooltip: s.t('Refresh'),
                onPressed: _refreshing ? null : _refreshStatus,
                icon: _refreshing
                    ? SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Uni.accent,
                        ),
                      )
                    : Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
              ),
            ]
          : const [],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: _tabBar(s),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                const StatusTab(),
                ListView(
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
                              color: Uni.accent.withValues(alpha: 0.13),
                              shape: BoxShape.circle,
                              border: Border.all(color: Uni.accent.withValues(alpha: 0.4)),
                            ),
                            child: Text(_initials(team),
                                style: Uni.title(16, color: Uni.accent)),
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
                                      color: Uni.accent.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                          color: Uni.accent.withValues(alpha: 0.35)),
                                    ),
                                    child: Text(s.batchLabel(batch),
                                        style: Uni.num(8, color: Uni.accent)),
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
                                color: Uni.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Uni.accent.withValues(alpha: 0.4)),
                              ),
                              child: Text(s.t('ADMIN'), style: Uni.num(8, color: Uni.accent)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: Uni.card(),
                      child: _row(
                        Icons.edit_outlined,
                        s.t('Change team name'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 128),
                              child: Text(
                                team,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: Uni.body(11, color: Uni.dim),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right, size: 18, color: Uni.faint),
                          ],
                        ),
                        onTap: _editTeamName,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: Uni.card(),
                      child: Column(
                        children: [
                          _row(Icons.menu_book_outlined, s.t('Rules & scoring'),
                              onTap: _showRules),
                          const Divider(),
                          _row(
                            Icons.flag_outlined,
                            s.t('Report a problem'),
                            onTap: () => context.push('/report'),
                          ),
                          if (isAdmin) ...[
                            const Divider(),
                            _row(
                              Icons.admin_panel_settings_outlined,
                              s.t('Admin Panel'),
                              color: Uni.accent,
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
                            activeTrackColor: Uni.accent.withValues(alpha: 0.35),
                            activeThumbColor: Uni.accent,
                            secondary: Icon(Icons.system_update_alt_rounded,
                                size: 19, color: Uni.dim),
                            title: Text(s.t('Automatic updates'), style: Uni.body(13.5)),
                            subtitle: Text(
                              s.t('Check for a new version every time the app opens.'),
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
                            activeTrackColor: Uni.accent.withValues(alpha: 0.35),
                            activeThumbColor: Uni.accent,
                            secondary:
                                Icon(Icons.lock_outline_rounded, size: 19, color: Uni.dim),
                            title: Text(s.t('Keep me signed in'), style: Uni.body(13.5)),
                            subtitle: Text(
                              s.t('Takes effect the next time the app starts.'),
                              style: Uni.body(9.5, color: Uni.faint),
                            ),
                          ),
                          const Divider(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Appearance selector hidden — the app is always dark now.
                                // Code kept on purpose so light mode can be restored.
                                // Row(
                                //   children: [
                                //     Icon(Icons.brightness_6_rounded,
                                //         size: 19, color: Uni.dim),
                                //     const SizedBox(width: 12),
                                //     Text(s.t('Appearance'), style: Uni.body(13.5)),
                                //   ],
                                // ),
                                // const SizedBox(height: 10),
                                // _ThemeSeg(
                                //   mode: settings?.themeMode ?? ThemeMode.system,
                                //   onChanged: settings == null
                                //       ? null
                                //       : (m) => ref
                                //           .read(uniSettingsProvider.notifier)
                                //           .setThemeMode(m),
                                // ),
                                // const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Icon(Icons.translate_rounded,
                                        size: 19, color: Uni.dim),
                                    const SizedBox(width: 12),
                                    Text(s.t('Language'), style: Uni.body(13.5)),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _LangSeg(
                                  code: settings?.languageCode ?? kUniDefaultLanguage,
                                  onChanged: settings == null
                                      ? null
                                      : (c) => ref
                                          .read(uniSettingsProvider.notifier)
                                          .setLanguageCode(c),
                                ),
                              ],
                            ),
                          ),
                          const Divider(),
                          _row(
                            update == null
                                ? Icons.cloud_download_outlined
                                : Icons.download_for_offline_rounded,
                            update == null
                                ? s.t('Check for updates')
                                : s.t('Update available'),
                            color: update == null ? null : Uni.accent,
                            trailing: update == null
                                ? null
                                : Text(update.tag,
                                    style: Uni.num(10, color: Uni.accent)),
                            onTap: _checkUpdates,
                          ),
                          const Divider(),
                          _row(
                            Icons.info_outline_rounded,
                            s.t('App version'),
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
                        label: Text(_loggingOut ? s.t('Signing out…') : s.t('Log out')),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Uni.warn,
                          side: BorderSide(color: Uni.warn.withValues(alpha: 0.45)),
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
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBar(AppStrings s) {
    const tabs = ['Status', 'More'];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Uni.surface2,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Uni.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _tab = i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: Uni.motion(context, 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == i ? Uni.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    s.t(tabs[i]),
                    style: Uni.title(
                      12.5,
                      color: _tab == i ? Uni.onAccent : Uni.dim,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Pull the Status tab's server-side numbers again.
  Future<void> _refreshStatus() async {
    setState(() => _refreshing = true);
    ref.invalidate(uniGameweeksProvider);
    ref.invalidate(uniManagerStatusProvider);
    ref.invalidate(uniGwTransferTrendsProvider);
    ref.invalidate(uniGwTransfersMadeProvider);
    ref.invalidate(uniGwHubProvider);
    ref.invalidate(uniSquadValuesProvider);
    ref.invalidate(uniBestLeaguesProvider);
    ref.invalidate(uniTeamOfWeekProvider);
    ref.invalidate(uniTopPlayersByGwProvider);
    ref.invalidate(uniGameweekDaysProvider);
    ref.invalidate(uniInjuryNewsProvider);
    ref.invalidate(uniNewPlayersProvider);
    try {
      await ref.read(uniStatusGameweekProvider.future);
    } catch (_) {
      // The cards render their own error state.
    }
    if (!mounted) return;
    setState(() => _refreshing = false);
    showUniToast(context, AppStrings.of(context).t('Squad refreshed.'));
  }

  Future<void> _checkUpdates() async {
    ref.invalidate(uniLatestReleaseProvider);
    ref.invalidate(uniPendingUpdateProvider);
    final release = await ref.read(uniLatestReleaseProvider.future);
    if (!mounted) return;
    if (release == null) {
      showUniToast(
          context, AppStrings.of(context).t('You are on the latest version.'));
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
    final s = AppStrings.of(context);
    final rules = <(String, String)>[
      (s.t('Appearance'), s.t('1 pt under 60 min · 2 pts from 60 min')),
      (s.t('Goals'), s.t('GK / DEF 6 · MID 5 · FWD 4')),
      (s.t('Assists'), s.t('3 pts')),
      (s.t('Clean sheet'), s.t('GK / DEF 4 · MID 1')),
      (s.t('Cards'), s.t('Yellow -1 · Red -3')),
      (s.t('Captain'), s.t('Double points (x2)')),
      (s.t('Auto-sub'),
          s.t('A starter with 0 minutes is replaced by the first valid sub in order')),
      (s.t('Deadline'),
          s.t('Every gameweek locks at its deadline — transfers and lineup changes are disabled')),
    ];
    await showUniSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.t('Rules & scoring'), style: Uni.title(18)),
              const SizedBox(height: 4),
              Text(s.t('FPL-style scoring for the university league.'),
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
                            color: Uni.accent, shape: BoxShape.circle),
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
// ignore: unused_element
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
    final s = AppStrings.of(context);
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
                label: s.t(o.$2),
                child: InkWell(
                  onTap: onChanged == null ? null : () => onChanged!(o.$1),
                  borderRadius: BorderRadius.circular(Uni.rCardSm),
                  child: AnimatedContainer(
                    duration: Uni.motion(context, 200),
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
                          s.t(o.$2),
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

/// English / العربية segmented control (44px targets). Arabic flips the app
/// to RTL; English stays LTR.
class _LangSeg extends StatelessWidget {
  const _LangSeg({required this.code, required this.onChanged});

  final String code;
  final ValueChanged<String>? onChanged;

  static const _codes = ['en', 'ar'];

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
          for (final c in _codes)
            Expanded(
              child: Semantics(
                button: true,
                selected: code == c,
                label: kUniLanguageNames[c],
                child: InkWell(
                  onTap: onChanged == null ? null : () => onChanged!(c),
                  borderRadius: BorderRadius.circular(Uni.rCardSm),
                  child: AnimatedContainer(
                    duration: Uni.motion(context, 200),
                    height: 44,
                    decoration: BoxDecoration(
                      color: code == c ? Uni.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(Uni.rCardSm),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      kUniLanguageNames[c] ?? c,
                      style: Uni.body(12,
                          weight: FontWeight.w700,
                          color: code == c ? Uni.onAccent : Uni.dim),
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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers.dart';
import '../theme.dart';
import '../../l10n/app_strings.dart';
import 'admin_feed_tab.dart';
import 'admin_gameweeks_tab.dart';
import 'admin_matches_tab.dart';
import 'admin_managers_tab.dart';
import 'admin_players_tab.dart';
import 'admin_reports_tab.dart';

/// Screen 9 — admin panel. Six sections, each task in one place:
/// Gameweeks · Teams & players · Matches · News · Reports · Managers.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  int _section = 0;

  static const _sections = [
    ('Gameweeks', Icons.event_note_rounded),
    ('Teams & players', Icons.groups_rounded),
    ('Matches', Icons.sports_soccer_rounded),
    ('News', Icons.dynamic_feed_rounded),
    ('Reports', Icons.flag_outlined),
    ('Managers', Icons.manage_accounts_rounded),
  ];

  String _t(String key) => AppStrings.of(context).t(key);

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(uniIsAdminProvider);

    return Scaffold(
      backgroundColor: Uni.bg,
      body: SafeArea(
        bottom: false,
        child: admin.when(
          loading: () => Center(
            child: CircularProgressIndicator(color: Uni.accent),
          ),
          error: (e, _) => _gate(_t('Could not verify admin access.'), true),
          data: (ok) {
            if (!ok) {
              return _gate(_t('This area is for league admins only.'), false);
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 14, 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => context.pop(),
                        icon: Icon(Icons.arrow_back_rounded,
                            size: 21, color: Uni.dim),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_t('Admin Panel'), style: Uni.title(18)),
                            Text(_t('Manage players, gameweeks and scoring'),
                                style: Uni.body(10, color: Uni.dim)),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Uni.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Uni.accent.withValues(alpha: 0.4)),
                        ),
                        child:
                            Text('ADMIN', style: Uni.num(8, color: Uni.accent)),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 42,
                  child: ListView(
                    key: const ValueKey('admin-sections'),
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (var i = 0; i < _sections.length; i++)
                        _sectionChip(
                            i, _t(_sections[i].$1), _sections[i].$2),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: IndexedStack(
                    index: _section,
                    children: const [
                      AdminGameweeksTab(),
                      AdminPlayersTab(),
                      AdminMatchesTab(),
                      AdminFeedTab(),
                      AdminReportsTab(),
                      AdminManagersTab(),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sectionChip(int index, String label, IconData icon) {
    final active = _section == index;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 7),
      child: GestureDetector(
        onTap: () => setState(() => _section = index),
        child: AnimatedContainer(
          duration: Uni.motion(context, 170),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: active ? Uni.accent : Uni.surface2,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: active ? Uni.accent : Uni.line),
          ),
          child: Row(
            children: [
              Icon(icon,
                  size: 14,
                  color: active ? Uni.onAccent : Uni.dim),
              const SizedBox(width: 5),
              Text(label,
                  style: Uni.title(11,
                      color: active ? Uni.onAccent : Uni.dim)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gate(String message, bool retry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.admin_panel_settings_outlined,
                size: 44, color: Uni.accent),
            const SizedBox(height: 12),
            Text(_t('Admins only'), style: Uni.title(20)),
            const SizedBox(height: 6),
            Text(message,
                textAlign: TextAlign.center,
                style: Uni.body(12, color: Uni.dim)),
            const SizedBox(height: 16),
            if (retry)
              TextButton(
                onPressed: () => ref.invalidate(uniIsAdminProvider),
                child: Text(_t('Retry')),
              ),
            TextButton(
              onPressed: () => context.pop(),
              child: Text(_t('Back')),
            ),
          ],
        ),
      ),
    );
  }
}
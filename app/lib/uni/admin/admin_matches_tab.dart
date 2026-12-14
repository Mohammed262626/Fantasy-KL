import 'package:flutter/material.dart';

import '../theme.dart';
import '../../l10n/app_strings.dart';
import 'admin_fixtures_tab.dart';
import 'admin_stats_tab.dart';

/// Admin > Matches — one section holding the fixture list / match editor
/// (Fixtures) and the manual stat-entry fallback (Stats). The workflow stage of
/// each fixture (Scheduled > Lineups > Live > Review > Published) is shown on
/// the fixture cards; scoring itself comes from the match timeline, so Stats is
/// only the rare manual override.
class AdminMatchesTab extends StatefulWidget {
  const AdminMatchesTab({super.key});

  @override
  State<AdminMatchesTab> createState() => _AdminMatchesTabState();
}

class _AdminMatchesTabState extends State<AdminMatchesTab> {
  int _view = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
          child: Row(
            children: [
              _seg(s.t('Fixtures'), 0),
              const SizedBox(width: 6),
              _seg(s.t('Stats'), 1),
            ],
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _view,
            children: const [AdminFixturesTab(), AdminStatsTab()],
          ),
        ),
      ],
    );
  }

  Widget _seg(String label, int index) {
    final active = _view == index;
    return GestureDetector(
      onTap: () => setState(() => _view = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: active ? Uni.accent.withValues(alpha: 0.14) : Uni.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: active ? Uni.accent.withValues(alpha: 0.55) : Uni.line),
        ),
        child: Text(label,
            style: Uni.title(11, color: active ? Uni.accent : Uni.dim)),
      ),
    );
  }
}

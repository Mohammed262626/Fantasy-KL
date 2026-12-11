import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_strings.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';
import 'my_team_tab.dart';
import 'points_tab.dart';
import 'transfers_tab.dart';

/// Home with the three top tabs: My Team, Points, Transfers.
/// All three render the same [UniPitch] widget.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = 0;
  bool _refreshing = false;

  static const _tabs = ['My Team', 'Points', 'Transfers'];

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    ref.invalidate(uniSquadProvider);
    ref.invalidate(uniGameweeksProvider);
    ref.invalidate(uniPlayersProvider);
    ref.invalidate(uniNextOpponentsProvider);
    ref.invalidate(uniClubDifficultyProvider);
    ref.invalidate(uniTransfersProvider);
    try {
      await ref.read(uniSquadProvider.future);
    } catch (_) {
      // The tab bodies surface their own error state.
    }
    if (!mounted) return;
    setState(() => _refreshing = false);
    showUniToast(context, AppStrings.of(context).t('Squad refreshed.'));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final team = ref.watch(uniTeamNameProvider);
    final gw = ref.watch(uniCurrentGameweekProvider).value;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(team, style: Uni.title(20)),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: gw?.isLocked ?? false ? Uni.warn : Uni.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            gw == null
                                ? s.t('No gameweek yet')
                                : '${s.t('Gameweek')} ${gw.number}${gw.isLocked ? ' · ${s.t('locked')}' : ''}',
                            style: Uni.body(10.5, color: Uni.dim),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: s.t('Refresh'),
                  onPressed: _refreshing ? null : _refresh,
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
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            child: _tabBar(),
          ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: const [
                MyTeamTab(),
                PointsTab(),
                TransfersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabBar() {
    final s = AppStrings.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Uni.surface2,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Uni.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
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
                    s.t(_tabs[i]),
                    style: Uni.title(12.5,
                        color: _tab == i ? Uni.onAccent : Uni.dim),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
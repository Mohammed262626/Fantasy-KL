import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../theme.dart';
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
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Squad refreshed.')),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                              color: gw?.isLocked ?? false ? Uni.red : Uni.lime,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            gw == null
                                ? 'No gameweek yet'
                                : 'Gameweek ${gw.number}${gw.isLocked ? ' · locked' : ''}',
                            style: Uni.body(10.5, color: Uni.dim),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _refreshing ? null : _refresh,
                  icon: _refreshing
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Uni.lime,
                          ),
                        )
                      : const Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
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
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == i ? Uni.lime : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _tabs[i],
                    style: Uni.title(12.5,
                        color: _tab == i ? const Color(0xFF10170D) : Uni.dim),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
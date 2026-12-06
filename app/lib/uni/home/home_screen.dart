import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../widgets.dart';

/// Home with the three top tabs: My Team, Points, Transfers.
/// Tab bodies land in step 4; the shared header and tab control are final.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  static const _tabs = ['My Team', 'Points', 'Transfers'];

  String get _teamName {
    final user = Supabase.instance.client.auth.currentUser;
    final meta = user?.userMetadata ?? const {};
    final name = (meta['team_name'] ?? meta['display_name'] ?? '') as String;
    if (name.trim().isNotEmpty) return name.trim();
    final email = user?.email ?? '';
    return email.isEmpty ? 'My Club' : email.split('@').first;
  }

  Future<void> _refresh() async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Squad is up to date.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return UniPage(
      title: _teamName,
      subtitle: 'Gameweek 1 · 2026/27',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded, size: 21, color: Uni.dim),
        ),
      ],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
            child: _tabBar(),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  0 => const UniStub(
                      icon: Icons.grid_view_rounded,
                      title: 'My Team',
                      message:
                          'The pitch, 11 starters, 4 subs, captain badges and next opponents arrive in step 4.',
                      step: 4,
                    ),
                  1 => const UniStub(
                      icon: Icons.insights_rounded,
                      title: 'Points',
                      message:
                          'Read-only pitch with each player’s gameweek points and doubled captain points — step 4.',
                      step: 4,
                    ),
                  _ => const UniStub(
                      icon: Icons.swap_horiz_rounded,
                      title: 'Transfers',
                      message:
                          'Prices, price changes, free transfers, hits, bank and the deadline panel — step 4.',
                      step: 4,
                    ),
                },
              ),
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
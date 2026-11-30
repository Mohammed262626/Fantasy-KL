import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/home/home_providers.dart';
import '../features/pitch/pitch_providers.dart';
import 'paper_theme.dart';

/// Pull-to-refresh in the paper identity: a cream ring on an ink circular
/// plate, no glow.
class PaperRefresh extends StatelessWidget {
  const PaperRefresh({super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: P.ink,
      backgroundColor: P.paperShade,
      strokeWidth: 2.4,
      displacement: 28,
      child: child,
    );
  }
}

/// Invalidates the shared, read-mostly providers and waits for the gameweeks
/// fetch (the cheapest "did anything change" signal). Screens can call this
/// from their own refresh handler so one pull updates every tab.
Future<void> refreshShared(WidgetRef ref) async {
  ref.invalidate(gameweeksProvider);
  ref.invalidate(currentGameweekProvider);
  ref.invalidate(leaderboardProvider);
  ref.invalidate(myProfileProvider);
  ref.invalidate(entryProvider);
  ref.invalidate(playersProvider);
  ref.invalidate(latestGwResultProvider);
  ref.invalidate(myLineupProvider);
  try {
    await ref.read(gameweeksProvider.future);
  } catch (_) {
    // offline: keep whatever is cached
  }
}

/// Physics that keep the pull gesture working even when the list is short.
const kPaperScrollPhysics = AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics());

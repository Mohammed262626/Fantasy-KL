import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../features/home/home_providers.dart';
import '../features/pitch/pitch_providers.dart';

/// One place that knows which game data can go stale.
///
/// Providers stay cached for the session (that is what makes tab switching
/// instant), so every mutation has to say "this changed" once — otherwise the
/// other tabs keep showing the old captain, the old bank, the old rank …
///
/// The provider list lives in [invalidateAll] so it can be exercised from a
/// plain `ProviderContainer` in tests.
void invalidateAll(
  void Function(ProviderOrFamily provider) invalidate, {
  String? entryId,
}) {
  // squad + entry
  invalidate(entryProvider);
  if (entryId != null && entryId.isNotEmpty) {
    invalidate(squadProvider(entryId));
  }

  // shared reads
  invalidate(gameweeksProvider);
  invalidate(currentGameweekProvider);
  invalidate(openGameweekProvider);
  invalidate(leaderboardProvider);
  invalidate(myProfileProvider);
  invalidate(playersProvider);

  // my lineup / results / rank
  invalidate(myLineupProvider);
  invalidate(latestGwResultProvider);
  invalidate(rankMoveProvider);
  invalidate(gwAverageProvider);

  // transfers bookkeeping
  invalidate(gwTransferLogProvider);
  invalidate(chipUsageProvider);
  invalidate(playerSeasonPointsProvider);
  invalidate(playerGwPointsProvider);
  invalidate(teamNextFixtureProvider);
}

/// Widget version: invalidates everything above, then waits for the cheapest
/// refetch so the caller can finish its own UI update afterwards. The previous
/// values stay on screen while the new ones load (no skeleton flash).
Future<void> invalidateGameData(WidgetRef ref, {String? entryId}) async {
  invalidateAll(ref.invalidate, entryId: entryId);
  try {
    await ref.read(gameweeksProvider.future);
  } catch (_) {
    // offline: whatever is cached stays on screen
  }
}
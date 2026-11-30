import 'package:fantasy_kl/core/invalidate.dart';
import 'package:fantasy_kl/features/home/home_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A change made on one tab must reach the providers every other tab reads.
/// This is the regression guard for "I change the captain in تشكيلتي and the
/// home tab keeps showing the old one".
void main() {
  test('invalidateAll refreshes the providers other tabs read', () {
    var lineupReads = 0;
    var leaderboardReads = 0;
    var resultReads = 0;

    final container = ProviderContainer(
      overrides: [
        // cheap stand-ins so nothing touches the network
        myLineupProvider.overrideWith((ref) async {
          lineupReads++;
          return <String, dynamic>{'captain_player_id': 'p$lineupReads'};
        }),
        leaderboardProvider.overrideWith((ref) async {
          leaderboardReads++;
          return const <LBRow>[];
        }),
        latestGwResultProvider.overrideWith((ref) async {
          resultReads++;
          return null;
        }),
      ],
    );
    addTearDown(container.dispose);

    // first reads
    container.read(myLineupProvider);
    container.read(leaderboardProvider);
    container.read(latestGwResultProvider);
    expect(lineupReads, 1);
    expect(leaderboardReads, 1);
    expect(resultReads, 1);

    // a mutation on the pitch screen invalidates the shared data
    invalidateAll(container.invalidate, entryId: 'entry-1');

    // reading again must produce a *fresh* value, not the cached one
    container.read(myLineupProvider);
    container.read(leaderboardProvider);
    container.read(latestGwResultProvider);
    expect(lineupReads, 2, reason: 'home reads the captain from here');
    expect(leaderboardReads, 2);
    expect(resultReads, 2);
  });
}
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/fixtures/match_prediction_card.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/providers.dart';
import 'package:fantasy_kl/uni/theme.dart';

UniFixture _fixture({required DateTime kickoff, String status = 'scheduled'}) =>
    UniFixture(
      id: 'f1',
      gameweekId: 'gw4',
      homeClubId: 'c33',
      awayClubId: 'c31',
      kickoffAt: kickoff,
      venue: 'ملعب جامعة كسلا',
      status: status,
      homeClub: UniClub(id: 'c33', name: 'B33', shortName: 'B33'),
      awayClub: UniClub(id: 'c31', name: 'B31', shortName: 'B31'),
    );

Widget _wrap(Widget child, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: buildUniTheme(),
    darkTheme: buildUniTheme(),
    themeMode: ThemeMode.dark,
    home: Scaffold(body: child),
  ),
);

void main() {
  test('parses the prediction summary payload', () {
    final p = UniMatchPrediction.fromJson({
      'pick': 'away',
      'home': 5,
      'draw': 3,
      'away': 2,
      'total': 10,
      'locked': false,
    });
    expect(p.pick, 'away');
    expect(p.homeVotes, 5);
    expect(p.drawVotes, 3);
    expect(p.awayVotes, 2);
    expect(p.total, 10);
    expect(p.locked, false);
  });

  testWidgets('shows options, own pick and crowd percentages', (tester) async {
    final fixture = _fixture(
      kickoff: DateTime.now().add(const Duration(days: 2)),
    );
    const prediction = UniMatchPrediction(
      pick: 'home',
      homeVotes: 5,
      drawVotes: 3,
      awayVotes: 2,
      total: 10,
      locked: false,
    );

    await tester.pumpWidget(
      _wrap(MatchPredictionCard(fixture: fixture), [
        uniMatchPredictionProvider(
          'f1',
        ).overrideWith((ref) async => prediction),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Predict the winner'), findsOneWidget);
    expect(find.text('For fun only — no points.'), findsOneWidget);
    expect(find.text('B33'), findsOneWidget);
    expect(find.text('Draw'), findsOneWidget);
    expect(find.text('B31'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget);
    expect(find.text('20%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the closed label once kicking off', (tester) async {
    final fixture = _fixture(
      kickoff: DateTime.now().add(const Duration(hours: 1)),
      status: 'live',
    );
    const prediction = UniMatchPrediction(
      pick: 'draw',
      homeVotes: 1,
      drawVotes: 1,
      awayVotes: 0,
      total: 2,
      locked: true,
    );

    await tester.pumpWidget(
      _wrap(MatchPredictionCard(fixture: fixture), [
        uniMatchPredictionProvider(
          'f1',
        ).overrideWith((ref) async => prediction),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Predictions are closed.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

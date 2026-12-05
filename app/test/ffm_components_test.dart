import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/design/ffm_player_plate.dart';
import 'package:fantasy_kl/design/ffm_theme.dart';
import 'package:fantasy_kl/features/fixtures/ffm_match_card.dart';
import 'package:fantasy_kl/features/home/home_providers.dart';

FPlayer _player({
  String name = 'محمد عثمان',
  String position = 'MID',
  String status = 'available',
  double price = 8.5,
}) =>
    FPlayer(
      id: 'p1',
      name: name,
      position: position,
      price: price,
      status: status,
      teamName: 'دفعة 30',
      teamShort: 'B30',
      photoUrl: null,
    );

FFixture _fixture({int? home, int? away, String status = 'scheduled'}) => FFixture(
      id: 'f1',
      homeName: 'دفعة 30',
      homeShort: 'B30',
      awayName: 'دفعة 33',
      awayShort: 'B33',
      kickoffAt: DateTime(2026, 12, 8, 22, 34),
      venue: 'ملعب جامعة كسلا',
      status: status,
      homeGoals: home,
      awayGoals: away,
    );

Widget _host(Widget child) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: SizedBox(width: 320, child: child),
          ),
        ),
      ),
    );

void main() {
  group('FfmPlayerPlate', () {
    testWidgets('renders the name, team, price slot and status bar',
        (tester) async {
      await tester.pumpWidget(_host(
        FfmPlayerPlate(
          player: _player(),
          trailing: Text('£8.5m', style: Ffm.num(11)),
        ),
      ));
      await tester.pump();

      expect(find.text('محمد عثمان'), findsOneWidget);
      expect(find.text('دفعة 30'), findsOneWidget);
      expect(find.text('وسط'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('marks an unavailable player and never overflows at 320px',
        (tester) async {
      await tester.pumpWidget(_host(
        FfmPlayerPlate(
          player: _player(name: 'لاعب طويل الاسم جداً للاختبار', status: 'injured'),
          trailing: const SizedBox(width: 70),
        ),
      ));
      await tester.pump();

      expect(find.text('!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the captain badge when requested', (tester) async {
      await tester.pumpWidget(_host(
        FfmPlayerPlate(player: _player(), captain: true),
      ));
      await tester.pump();

      expect(find.text('C'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('FfmMatchCard', () {
    testWidgets('renders both sides, kickoff and venue', (tester) async {
      await tester.pumpWidget(_host(FfmMatchCard(fixture: _fixture(), index: 1)));
      await tester.pump();

      expect(find.text('دفعة 30'), findsOneWidget);
      expect(find.text('دفعة 33'), findsOneWidget);
      expect(find.text('ملعب جامعة كسلا'), findsOneWidget);
      expect(find.text('ضد'), findsOneWidget);
      expect(find.textContaining('تذكرة 01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a played fixture shows the full-time score', (tester) async {
      await tester.pumpWidget(_host(
        FfmMatchCard(fixture: _fixture(home: 3, away: 1, status: 'played')),
      ));
      await tester.pump();

      expect(find.text('3 — 1'), findsOneWidget);
      expect(find.text('ضد'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a postponed fixture is labelled', (tester) async {
      await tester.pumpWidget(_host(
        FfmMatchCard(fixture: _fixture(status: 'postponed')),
      ));
      await tester.pump();

      expect(find.text('مؤجلة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
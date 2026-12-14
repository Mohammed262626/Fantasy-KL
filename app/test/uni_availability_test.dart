import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/l10n/app_strings.dart';
import 'package:fantasy_kl/uni/models.dart';
import 'package:fantasy_kl/uni/widgets.dart';

UniPlayer _player({
  String status = 'available',
  String? statusNote,
  String? news,
  int? returnGameweek,
}) =>
    UniPlayer(
      id: 'p1',
      clubId: 'c1',
      name: 'Alpha Striker',
      position: 'FWD',
      price: 8.5,
      status: status,
      statusNote: statusNote,
      news: news,
      returnGameweek: returnGameweek,
    );

void main() {
  group('UniPlayer availability', () {
    test('available players carry no flag', () {
      final p = _player();
      expect(p.hasFlag, isFalse);
      expect(p.statusCode, 'OK');
      expect(p.availabilityReason, isNull);
    });

    test('each problem state maps to its own code and predicate', () {
      expect(_player(status: 'doubtful').isDoubtful, isTrue);
      expect(_player(status: 'injured').isInjured, isTrue);
      expect(_player(status: 'suspended').isSuspended, isTrue);
      expect(_player(status: 'unavailable').isUnavailable, isTrue);
      expect(_player(status: 'doubtful').statusCode, 'D');
      expect(_player(status: 'injured').statusCode, 'I');
      expect(_player(status: 'suspended').statusCode, 'S');
      expect(_player(status: 'unavailable').statusCode, 'OUT');
      for (final s in ['doubtful', 'injured', 'suspended', 'unavailable']) {
        expect(_player(status: s).hasFlag, isTrue, reason: s);
      }
    });

    test('reason prefers the note, then news, and appends the return GW', () {
      expect(
        _player(status: 'injured', statusNote: 'Hamstring', news: 'news')
            .availabilityReason,
        'Hamstring',
      );
      expect(
        _player(status: 'doubtful', news: 'Knock').availabilityReason,
        'Knock',
      );
      expect(
        _player(status: 'suspended', statusNote: 'Red card', returnGameweek: 5)
            .availabilityReason,
        'Red card · GW5',
      );
      expect(
        _player(status: 'injured', returnGameweek: 7).availabilityReason,
        'GW7',
      );
    });
  });

  group('UniNewsItem availability', () {
    test('parses the new server columns', () {
      final item = UniNewsItem.fromJson(const {
        'player_id': 'p1',
        'player_name': 'Alpha',
        'pos': 'MID',
        'club_short': 'B30',
        'status': 'injured',
        'news': 'Knock',
        'status_note': 'Groin',
        'return_gameweek': 4,
      });
      expect(item.status, 'injured');
      expect(item.statusNote, 'Groin');
      expect(item.returnGameweek, 4);
      expect(item.reason, 'Groin');
    });

    test('falls back to the news line when there is no note', () {
      final item = UniNewsItem.fromJson(const {
        'player_id': 'p1',
        'player_name': 'Alpha',
        'status': 'doubtful',
        'news': 'Late fitness test',
      });
      expect(item.reason, 'Late fitness test');
    });
  });

  group('shared status vocabulary', () {
    test('codes mirror the server mapping', () {
      expect(uniStatusCode('suspended'), 'S');
      expect(uniStatusCode('injured'), 'I');
      expect(uniStatusCode('doubtful'), 'D');
      expect(uniStatusCode('unavailable'), 'OUT');
      expect(uniStatusCode('available'), 'OK');
    });

    test('every availability state has an icon and a colour', () {
      for (final s in uniAvailabilityStatuses) {
        expect(uniStatusIcon(s), isA<IconData>(), reason: s);
        expect(uniStatusColor(s), isA<Color>(), reason: s);
      }
    });
  });

  testWidgets('the availability line renders in English and Arabic',
      (tester) async {
    Future<void> pump(Locale locale) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: kUniLocalizationsDelegates,
          home: Scaffold(
            body: Builder(
              builder: (context) => const UniAvailabilityLine(
                status: 'suspended',
                reason: 'Red card',
                returnGameweek: 5,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(const Locale('en'));
    expect(find.textContaining('Suspended'), findsOneWidget);
    expect(find.textContaining('Back for GW 5'), findsOneWidget);

    await pump(const Locale('ar'));
    expect(find.textContaining('موقوف'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('available players render nothing', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: UniAvailabilityLine(status: 'available')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Icon), findsNothing);
    expect(find.text('Available'), findsNothing);
  });
}

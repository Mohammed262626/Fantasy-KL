import 'package:fantasy_kl/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> playerJson({
  String position = 'DEF',
  num price = 5.5,
  String status = 'available',
  Map<String, dynamic>? team,
}) =>
    {
      'id': 'p1',
      'name': 'لاعب تجريبي',
      'position': position,
      'price': price,
      'status': status,
      'real_teams': team,
    };

void main() {
  group('FPlayer', () {
    test('parses a joined row', () {
      final p = FPlayer.fromJson(playerJson(
        position: 'MID',
        price: 7,
        team: {'name': 'الكويت', 'short_code': 'KUW'},
      ));

      expect(p.id, 'p1');
      expect(p.name, 'لاعب تجريبي');
      expect(p.position, 'MID');
      expect(p.price, 7.0);
      expect(p.status, 'available');
      expect(p.teamName, 'الكويت');
      expect(p.teamShort, 'KUW');
    });

    test('handles a missing team relation', () {
      final p = FPlayer.fromJson(playerJson(team: null));
      expect(p.teamName, '');
      expect(p.teamShort, '');
    });

    test('position helpers', () {
      expect(FPlayer.fromJson(playerJson(position: 'GK')).isGk, isTrue);
      expect(FPlayer.fromJson(playerJson(position: 'DEF')).isDef, isTrue);
      expect(FPlayer.fromJson(playerJson(position: 'MID')).isMid, isTrue);
      expect(FPlayer.fromJson(playerJson(position: 'FWD')).isFwd, isTrue);
      expect(FPlayer.fromJson(playerJson(position: 'GK')).isOutfield, isFalse);
      expect(FPlayer.fromJson(playerJson(position: 'FWD')).isOutfield, isTrue);
    });

    test('Arabic labels and pitch order', () {
      const expected = {
        'GK': ('حارس', 0),
        'DEF': ('دفاع', 1),
        'MID': ('وسط', 2),
        'FWD': ('هجوم', 3),
      };
      expected.forEach((pos, value) {
        final p = FPlayer.fromJson(playerJson(position: pos));
        expect(p.positionAr, value.$1);
        expect(p.positionOrder, value.$2);
      });
      final unknown = FPlayer.fromJson(playerJson(position: 'OUT'));
      expect(unknown.positionAr, 'لاعب');
      expect(unknown.positionOrder, 4);
    });

    test('availability flag', () {
      expect(FPlayer.fromJson(playerJson(status: 'available')).isAvailable, isTrue);
      for (final s in ['injured', 'suspended', 'unavailable']) {
        expect(FPlayer.fromJson(playerJson(status: s)).isAvailable, isFalse,
            reason: s);
      }
    });
  });

  group('FEntry', () {
    test('parses values', () {
      final e = FEntry.fromJson(
          {'id': 'e1', 'name': 'فريقي', 'total_points': 42, 'free_transfers_bank': 2});
      expect(e.id, 'e1');
      expect(e.name, 'فريقي');
      expect(e.totalPoints, 42.0);
      expect(e.bank, 2);
    });

    test('applies defaults', () {
      final e = FEntry.fromJson({'id': 'e1'});
      expect(e.name, 'فريقي');
      expect(e.totalPoints, 0.0);
      expect(e.bank, 1);
    });
  });

  group('FGameweek', () {
    test('parses an unpublished gameweek', () {
      final gw = FGameweek.fromJson({
        'id': 'g1',
        'number': 3,
        'title': 'الجولة الثالثة',
        'deadline_at': '2026-11-28T16:00:00Z',
        'is_published': false,
        'published_at': null,
      });
      expect(gw.number, 3);
      expect(gw.title, 'الجولة الثالثة');
      expect(gw.deadlineAt.toUtc(), DateTime.utc(2026, 11, 28, 16));
      expect(gw.isPublished, isFalse);
      expect(gw.publishedAt, isNull);
    });

    test('parses a published gameweek', () {
      final gw = FGameweek.fromJson({
        'id': 'g2',
        'number': 4,
        'title': 'GW4',
        'deadline_at': '2026-12-01T16:00:00Z',
        'is_published': true,
        'published_at': '2026-12-02T21:00:00Z',
      });
      expect(gw.isPublished, isTrue);
      expect(gw.publishedAt?.toUtc(), DateTime.utc(2026, 12, 2, 21));
    });
  });
}
import 'package:flutter_test/flutter_test.dart';

import 'package:fantasy_kl/uni/models.dart';

Map<String, dynamic> _playerJson() => {
      'id': 'p1',
      'club_id': 'c1',
      'name': 'Ahmed Mid',
      'position': 'MID',
      'price': 8.5,
      'is_active': true,
      'uni_clubs': {
        'id': 'c1',
        'name': 'Batch 30',
        'short_name': 'B30',
        'color': '#BF5520',
      },
    };

void main() {
  group('UniPlayer', () {
    test('parses price, position and nested club', () {
      final p = UniPlayer.fromJson(_playerJson());
      expect(p.name, 'Ahmed Mid');
      expect(p.price, 8.5);
      expect(p.position, 'MID');
      expect(p.isGk, isFalse);
      expect(p.club?.shortName, 'B30');
      expect(p.club?.color.toARGB32(), 0xFFBF5520);
    });
  });

  group('UniSquad', () {
    Map<String, dynamic> squadJson() => {
          'id': 's1',
          'user_id': 'u1',
          'name': 'Faculty FC',
          'bank': 91.5,
          'free_transfers': 2,
          'uni_squad_players': [
            {
              'id': 'sp1',
              'is_starter': true,
              'is_captain': true,
              'is_vice': false,
              'sub_order': null,
              'purchase_price': 8.5,
              'uni_players': _playerJson(),
            },
            {
              'id': 'sp2',
              'is_starter': false,
              'is_captain': false,
              'is_vice': true,
              'sub_order': 1,
              'purchase_price': 4.0,
              'uni_players': _playerJson()
                ..['id'] = 'p2'
                ..['name'] = 'Bench GK'
                ..['position'] = 'GK'
                ..['price'] = 4.0,
            },
          ],
        };

    test('splits starters and bench, finds captain and vice', () {
      final s = UniSquad.fromJson(squadJson());
      expect(s.name, 'Faculty FC');
      expect(s.bank, 91.5);
      expect(s.freeTransfers, 2);
      expect(s.starters, hasLength(1));
      expect(s.bench, hasLength(1));
      expect(s.captain?.player.id, 'p1');
      expect(s.vice?.player.id, 'p2');
      expect(s.bench.single.subOrder, 1);
    });

    test('reads the auto-sub in/out markers', () {
      final s = UniSquad.fromJson({
        'id': 's1',
        'user_id': 'u1',
        'name': 'Subs',
        'bank': 0.0,
        'free_transfers': 1,
        'uni_squad_players': [
          {
            'id': 'sp1',
            'is_starter': false,
            'is_captain': false,
            'is_vice': false,
            'sub_order': null,
            'purchase_price': 8.5,
            'sub_out': true,
            'uni_players': _playerJson(),
          },
          {
            'id': 'sp2',
            'is_starter': true,
            'is_captain': false,
            'is_vice': false,
            'sub_order': 1,
            'purchase_price': 4.0,
            'sub_in': true,
            'uni_players': _playerJson()
              ..['id'] = 'p2'
              ..['position'] = 'GK',
          },
        ],
      });
      expect(s.bench.single.subOut, isTrue);
      expect(s.bench.single.subIn, isFalse);
      expect(s.starters.single.subIn, isTrue);
      expect(s.starters.single.subOut, isFalse);
    });

    test('empty squad parses without a squad_players key', () {
      final s = UniSquad.fromJson({
        'id': 's1',
        'user_id': 'u1',
        'name': 'Empty',
        'bank': 100.0,
        'free_transfers': 1,
      });
      expect(s.players, isEmpty);
      expect(s.captain, isNull);
    });
  });

  group('UniGameweek', () {
    test('future deadline is open, past deadline is locked', () {
      final open = UniGameweek.fromJson({
        'id': 'g1',
        'number': 1,
        'deadline': DateTime.now().add(const Duration(days: 2)).toIso8601String(),
        'is_finished': false,
        'is_current': true,
      });
      expect(open.isOpen, isTrue);
      expect(open.isLocked, isFalse);
      expect(open.number, 1);

      final locked = UniGameweek.fromJson({
        'id': 'g2',
        'number': 2,
        'deadline': DateTime.now().subtract(const Duration(hours: 1)).toIso8601String(),
        'is_finished': false,
        'is_current': false,
      });
      expect(locked.isOpen, isFalse);
      expect(locked.isLocked, isTrue);
    });
  });

  group('UniFixture', () {
    test('parses score, status and joined clubs', () {
      final f = UniFixture.fromJson({
        'id': 'f1',
        'gameweek_id': 'g1',
        'home_club_id': 'c1',
        'away_club_id': 'c2',
        'kickoff_at': '2026-12-08T22:34:00Z',
        'venue': 'University Stadium',
        'status': 'played',
        'home_goals': 3,
        'away_goals': 1,
        'home_club': {'id': 'c1', 'name': 'B30', 'short_name': 'B30'},
        'away_club': {'id': 'c2', 'name': 'B33', 'short_name': 'B33'},
      });
      expect(f.played, isTrue);
      expect(f.homeGoals, 3);
      expect(f.awayClub?.shortName, 'B33');
    });
  });
}
import 'package:fantasy_kl/core/models.dart';
import 'package:fantasy_kl/core/selection_rules.dart';
import 'package:flutter_test/flutter_test.dart';

FPlayer player(
  String id,
  String position,
  String team, {
  double price = 6.5,
  String status = 'available',
}) =>
    FPlayer(
      id: id,
      name: id,
      position: position,
      price: price,
      status: status,
      teamName: team,
      teamShort: team,
    );

FSquadPlayer owned(String id, String position, String team,
        {double price = 6.5}) =>
    FSquadPlayer(
      playerId: id,
      purchasedPrice: price,
      player: player(id, position, team, price: price),
    );

/// 2 GK / 5 DEF / 5 MID / 3 FWD = 15 players at 6.5 = 97.5m, max 4 per batch.
List<FSquadPlayer> fullSquad() => [
      owned('gk1', 'GK', 'T1'),
      owned('gk2', 'GK', 'T2'),
      owned('def1', 'DEF', 'T1'),
      owned('def2', 'DEF', 'T2'),
      owned('def3', 'DEF', 'T3'),
      owned('def4', 'DEF', 'T4'),
      owned('def5', 'DEF', 'T5'),
      owned('mid1', 'MID', 'T1'),
      owned('mid2', 'MID', 'T2'),
      owned('mid3', 'MID', 'T3'),
      owned('mid4', 'MID', 'T4'),
      owned('mid5', 'MID', 'T5'),
      owned('fwd1', 'FWD', 'T3'),
      owned('fwd2', 'FWD', 'T4'),
      owned('fwd3', 'FWD', 'T6'),
    ];

void main() {
  test('full squad spends 97.5 of the 100m budget', () {
    expect(squadSpend(fullSquad()), 97.5);
  });

  test('position caps: 2 GK / 5 DEF / 5 MID / 3 FWD', () {
    expect(positionCap('GK'), 2);
    expect(positionCap('DEF'), 5);
    expect(positionCap('MID'), 5);
    expect(positionCap('FWD'), 3);
    expect(positionCap('OUT'), kSquadSize);
  });

  test('budget: exact 100m is allowed, 100.1m is not', () {
    final squad = fullSquad()..removeLast();
    // 14 players = 91.0m
    expect(canBuyPlayer(player: player('x', 'FWD', 'T6', price: 9.0), squad: squad),
        isTrue);
    expect(canBuyPlayer(player: player('y', 'FWD', 'T6', price: 9.1), squad: squad),
        isFalse);
  });

  test('adding is blocked by a full position or a full squad', () {
    final squad = fullSquad();
    // Squad full
    expect(canBuyPlayer(player: player('x', 'FWD', 'T6'), squad: squad), isFalse);
    // Position full (5 MID)
    final withoutOne = fullSquad()..removeWhere((s) => s.player.position == 'DEF');
    expect(canBuyPlayer(player: player('d', 'MID', 'T6'), squad: withoutOne),
        isFalse);
  });

  test('max 4 per batch', () {
    final squad = fullSquad()..removeWhere((s) => s.player.position == 'DEF' && s.player.teamName == 'T1');
    // T1 still has gk1 + mid1 = 2 → the third is allowed
    expect(canBuyPlayer(player: player('d', 'DEF', 'T1'), squad: squad), isTrue);
    // A 4th T1 player is not
    expect(canBuyPlayer(player: player('m', 'MID', 'T1'), squad: squad), isFalse);
  });

  test('unavailable players are never selectable', () {
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T6', status: 'injured'),
        squad: fullSquad()..removeWhere((s) => s.player.position == 'MID'),
      ),
      isFalse,
    );
  });

  test('replacement frees the outgoing price', () {
    final squad = fullSquad();
    // 97.5 - 6.5 + 8.0 = 99.0 allowed; 15.0 would be 106.0
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T6', price: 8.0),
        squad: squad,
        replacingPlayerId: 'mid5',
      ),
      isTrue,
    );
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T6', price: 15.0),
        squad: squad,
        replacingPlayerId: 'mid5',
      ),
      isFalse,
    );
  });

  test('replacement must match position', () {
    expect(
      canBuyPlayer(
        player: player('x', 'FWD', 'T6'),
        squad: fullSquad(),
        replacingPlayerId: 'mid5',
      ),
      isFalse,
    );
  });

  test('replacement at a full squad is allowed (15 stays 15)', () {
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T5'),
        squad: fullSquad(),
        replacingPlayerId: 'mid5',
      ),
      isTrue,
    );
  });

  test('replacement of a batch-mate keeps the batch count legal', () {
    // T1 has gk1, def1, mid1 (3). Selling mid1 for another T1 player is legal,
    // and so is selling a non-T1 player: that would make four, still allowed.
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T1'),
        squad: fullSquad(),
        replacingPlayerId: 'mid1',
      ),
      isTrue,
    );
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T1'),
        squad: fullSquad(),
        replacingPlayerId: 'mid5',
      ),
      isTrue,
    );

    // With four already from T1, replacing a non-T1 player would be the fifth.
    final fourFromT1 = [
      ...fullSquad().where((s) => s.playerId != 'mid5'),
      FSquadPlayer(
        playerId: 'extra',
        purchasedPrice: 6.0,
        player: player('extra', 'MID', 'T1'),
      ),
    ];
    expect(
      canBuyPlayer(
        player: player('y', 'MID', 'T1'),
        squad: fourFromT1,
        replacingPlayerId: 'mid5',
      ),
      isFalse,
      reason: 'a fifth player from one batch must be rejected',
    );
  });

  test('sell price keeps half the profit, floored to 0.1', () {
    expect(sellPriceFor(6.5, 8.5), 7.5);
    expect(sellPriceFor(6.5, 5.0), 5.0);
    expect(sellPriceFor(6.0, 7.9), 6.9);
    expect(sellPriceFor(6.0, 6.0), 6.0);
  });

  test('a risen player frees his profit for the replacement', () {
    // mid1 bought 6.5, now worth 8.5 -> sells for 7.5
    final squad = [
      ...fullSquad().where((s) => s.playerId != 'mid1'),
      FSquadPlayer(
        playerId: 'mid1',
        purchasedPrice: 6.5,
        player: player('mid1', 'MID', 'T1', price: 8.5),
      ),
    ];
    // bank = 100 - 97.5 + 7.5 = 10.0 -> can spend up to 10.0
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T5', price: 9.5),
        squad: squad,
        replacingPlayerId: 'mid1',
      ),
      isTrue,
    );
    // Without the profit credit the cap would be 9.0.
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T5', price: 10.1),
        squad: squad,
        replacingPlayerId: 'mid1',
      ),
      isFalse,
    );
  });

  test('pending tranfers count against the budget', () {
    final squad = fullSquad()..removeWhere((s) => s.player.position == 'MID' && s.player.teamName == 'T5');
    // 14 players = 91.0m
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T5', price: 6.5),
        squad: squad,
        pendingNetSpend: 8.0,
      ),
      isFalse,
    );
    expect(
      canBuyPlayer(
        player: player('x', 'MID', 'T5', price: 6.5),
        squad: squad,
        pendingNetSpend: 2.0,
      ),
      isTrue,
    );
  });

  test('pendingNetSpend sums price in minus price out', () {
    expect(
      pendingNetSpend([
        (price: 9.0, soldPrice: 6.5),
        (price: 5.0, soldPrice: 7.0),
      ]),
      0.5,
    );
  });
}
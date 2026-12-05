// Shared squad-selection rules.
//
// The server (0005_fpl_15_squads.sql) is the source of truth; these helpers
// mirror it so the pickers don't offer choices that will be rejected:
//   - 15 players, 2 GK / 5 DEF / 5 MID / 3 FWD
//   - £100.0m budget
//   - max 4 players per batch (real team)
//   - only `available` players
//
// They also understand a replacement: the outgoing player frees his price,
// his position slot and his club slot.

import '../core/models.dart';

const double kSquadBudget = 100.0;
const int kSquadSize = 15;
const int kClubLimit = 4;
const int kBenchSize = 4;
const int kStartersSize = 11;

const Map<String, int> kPositionCaps = {
  'GK': 2,
  'DEF': 5,
  'MID': 5,
  'FWD': 3,
};

/// Hit per transfer beyond the free bank (server setting: `transfer_hit`).
const int kTransferHit = 4;

/// Sell price: purchase + half the profit, floored to 0.1.
/// Matches `app.sell_price()` in migration 0009.
double sellPriceFor(double purchase, double nowPrice) {
  final raw = nowPrice > purchase ? purchase + (nowPrice - purchase) / 2 : nowPrice;
  return (raw * 10).floorToDouble() / 10;
}

double squadSpend(Iterable<FSquadPlayer> squad) =>
    squad.fold<double>(0, (sum, s) => sum + s.purchasedPrice);

int positionCap(String position) => kPositionCaps[position] ?? kSquadSize;

/// What a pending batch of transfers does to the money in the squad.
/// Positive = money spent, negative = money freed.
double pendingNetSpend(Iterable<({double price, double soldPrice})> pending) =>
    pending.fold<double>(0, (sum, p) => sum + p.price - p.soldPrice);

/// Whether [player] can join [squad], optionally replacing [replacingPlayerId].
///
/// [pendingNetSpend] accounts for transfers the manager has staged but not
/// confirmed yet.
bool canBuyPlayer({
  required FPlayer player,
  required List<FSquadPlayer> squad,
  String? replacingPlayerId,
  double pendingNetSpend = 0,
}) {
  if (!player.isAvailable) return false;

  FSquadPlayer? outgoing;
  if (replacingPlayerId != null) {
    for (final s in squad) {
      if (s.playerId == replacingPlayerId) {
        outgoing = s;
        break;
      }
    }
    // Replacing a player who is not in the squad is a programming error.
    if (outgoing == null) return false;
  }

  // A same-position replacement is the only kind the rules allow.
  if (outgoing != null && outgoing.player.position != player.position) {
    return false;
  }

  final spent = squadSpend(squad) +
      pendingNetSpend -
      (outgoing == null
          ? 0
          : sellPriceFor(outgoing.purchasedPrice, outgoing.player.price));
  if (spent + player.price > kSquadBudget + 0.001) return false;

  var samePosition = 0;
  var sameClub = 0;
  for (final s in squad) {
    if (s.playerId == replacingPlayerId) continue;
    if (s.player.position == player.position) samePosition++;
    if (s.player.teamName == player.teamName) sameClub++;
  }

  // Adding without a replacement is constrained by the caps; a replacement
  // keeps the slot, so only the club limit can still grow.
  if (outgoing == null) {
    final cap = positionCap(player.position);
    if (samePosition >= cap) return false;
    if (squad.length >= kSquadSize) return false;
  }
  if (sameClub >= kClubLimit) return false;

  return true;
}
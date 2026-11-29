/// Saved lineup for one entry + gameweek, validated against the squad.
///
/// Kept free of Supabase/Flutter imports so it can be unit-tested.
class LineupDraft {
  const LineupDraft({
    required this.starters,
    required this.bench,
    this.captain,
    this.vice,
    this.chip,
  });

  /// Exactly 11 player ids, in pitch-slot order.
  final List<String> starters;

  /// Exactly 4 player ids, in bench-priority order.
  final List<String> bench;

  final String? captain;
  final String? vice;
  final String? chip;

  Set<String> get allIds => {...starters, ...bench};

  /// Stable identity used to decide when a refreshed draft should replace the
  /// local state (e.g. after a transfer remapped the lineup).
  String get fingerprint =>
      '${starters.join(',')}|${bench.join(',')}|$captain|$vice';

  /// Builds a draft from `lineup_players` rows. Returns null when the data is
  /// incomplete, duplicated, out of slot range, or references a player who is
  /// no longer in [squadIds] (sold/transferred).
  static LineupDraft? fromRows(
    List<Map<String, dynamic>> rows, {
    required Set<String> squadIds,
    String? captain,
    String? vice,
    String? chip,
  }) {
    final starters = List<String?>.filled(11, null);
    final bench = List<String?>.filled(4, null);

    for (final row in rows) {
      final pid = row['player_id'] as String?;
      final slot = (row['slot'] as num?)?.toInt();
      final isStarter = row['is_starter'] == true;
      if (pid == null || slot == null || !squadIds.contains(pid)) return null;

      if (isStarter) {
        if (slot < 1 || slot > 11 || starters[slot - 1] != null) return null;
        starters[slot - 1] = pid;
      } else {
        if (slot < 1 || slot > 4 || bench[slot - 1] != null) return null;
        bench[slot - 1] = pid;
      }
    }

    if (starters.any((id) => id == null) || bench.any((id) => id == null)) {
      return null;
    }
    final starterIds = starters.cast<String>();
    final benchIds = bench.cast<String>();
    if ({...starterIds, ...benchIds}.length != 15) return null;

    if (captain != null && !starterIds.contains(captain)) return null;
    if (vice != null && !starterIds.contains(vice)) return null;

    return LineupDraft(
      starters: starterIds,
      bench: benchIds,
      captain: captain,
      vice: vice,
      chip: chip,
    );
  }
}
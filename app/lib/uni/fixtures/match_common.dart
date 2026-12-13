import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/player_avatar.dart';
import '../../l10n/app_strings.dart';
import '../models.dart';
import '../theme.dart';

/// Shared presentation helpers for the match screens (fixtures list, the points
/// breakdown sheet, Match Details and the admin editor). Keeping the shirt, the
/// kickoff formatting and the event iconography in one place means the whole
/// match experience reads identically everywhere.

const List<String> kMatchDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> kMatchDaysFull = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
];
const List<String> kMatchMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const List<String> kMatchMonthsFull = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// The batch digits in a club short code ("B30" → "30").
String? shirtDigits(String? short) {
  if (short == null || short.isEmpty) return null;
  return RegExp(r'(\d+)').firstMatch(short)?.group(1);
}

/// A painted kit shirt for a club, sized to fit the surrounding layout.
Widget matchShirt(UniClub? club, {double width = 26}) {
  final digits = shirtDigits(club?.shortName);
  final (body, sleeve, numColor) = Uni.kit(int.tryParse(digits ?? '') ?? -1);
  return SizedBox(
    width: width,
    height: width * 1.08,
    child: CustomPaint(
      painter: JerseyPainter(
        color: body,
        sleeveColor: sleeve,
        number: digits,
        numberColor: numColor,
      ),
    ),
  );
}

/// "3:30 PM"
String matchTimeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour >= 12 ? 'PM' : 'AM'}';
}

/// "Sat 12 Dec"
String matchDateLabel(DateTime d) =>
    '${kMatchDays[d.weekday - 1]} ${d.day} ${kMatchMonths[d.month - 1]}';

/// "Sat 12 Dec, 3:30 PM"
String matchKickoffLabel(DateTime d) =>
    '${matchDateLabel(d)}, ${matchTimeLabel(d)}';

/// "Saturday 12 December"
String matchDayFull(DateTime d) =>
    '${kMatchDaysFull[d.weekday - 1]} ${d.day} ${kMatchMonthsFull[d.month - 1]}';

/// The English source label for an event kind (run through `AppStrings.t`).
String eventLabel(String kind) => switch (kind) {
  'goal' => 'Goal',
  'owngoal' => 'Own goal',
  'yellow' => 'Yellow card',
  'yellow2' => 'Second yellow',
  'red' => 'Red card',
  'sub' => 'Substitution',
  'penmiss' => 'Penalty missed',
  'pensave' => 'Penalty saved',
  'save' => 'Goalkeeper save',
  'mom' => 'Man of the match',
  _ => kind,
};

/// A small square booking card (yellow / red / second yellow).
class MatchCardIcon extends StatelessWidget {
  const MatchCardIcon({super.key, required this.kind, this.size = 12});

  final String kind; // yellow | yellow2 | red
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size * 0.78,
      height: size,
      decoration: BoxDecoration(
        color: kind == 'yellow' ? Uni.gold : Uni.warnDot,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// The icon shown beside an event in the timeline and on the pitch.
class MatchEventIcon extends StatelessWidget {
  const MatchEventIcon({super.key, required this.kind, this.size = 16});

  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (kind == 'yellow' || kind == 'yellow2' || kind == 'red') {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: MatchCardIcon(kind: kind, size: size),
      );
    }
    final (icon, color) = switch (kind) {
      'goal' => (Icons.sports_soccer_rounded, Uni.text),
      'owngoal' => (Icons.sports_soccer_rounded, Uni.warnDot),
      'sub' => (Icons.swap_horiz_rounded, Uni.blue),
      'penmiss' => (Icons.block_rounded, Uni.warnDot),
      'pensave' => (Icons.pan_tool_rounded, Uni.green),
      'save' => (Icons.back_hand_rounded, Uni.green),
      'mom' => (Icons.star_rounded, Uni.gold),
      _ => (Icons.circle, Uni.dim),
    };
    return Icon(icon, size: size, color: color);
  }
}

/// A signed points badge ("+6" / "−1") used through the breakdown sheet and the
/// admin timeline. Null points render as a neutral dot.
class MatchPointsBadge extends StatelessWidget {
  const MatchPointsBadge({super.key, required this.points, this.size = 16});

  final int? points;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = points;
    if (p == null) return SizedBox(width: size, height: size);
    final positive = p >= 0;
    return Container(
      width: size + 2,
      height: size,
      alignment: Alignment.center,
      child: Container(
        constraints: BoxConstraints(minWidth: size),
        height: size,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: positive ? Uni.green : Uni.warnDot,
          borderRadius: BorderRadius.circular(size),
        ),
        child: Text(
          '${positive ? '+' : '−'}${p.abs()}',
          style: Uni.num(size * 0.52, color: Colors.white, weight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// A centred section title ("Events", "Substitutes", "Match Details"), the
/// accent heading used on the match screens.
class MatchSectionTitle extends StatelessWidget {
  const MatchSectionTitle({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Uni.title(15, color: Uni.accent),
      ),
    );
  }
}

/// The bar header used by the points breakdown sheet ("Goals", "Yellow cards").
class MatchCategoryBar extends StatelessWidget {
  const MatchCategoryBar({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 5),
      color: Uni.surface3,
      alignment: Alignment.center,
      child: Text(label, style: Uni.title(13, color: Uni.text)),
    );
  }
}

/// A "Home 2 — 0 Away" score pill (or just the kickoff when not played).
class MatchScorePill extends StatelessWidget {
  const MatchScorePill({
    super.key,
    required this.fixture,
    this.big = false,
  });

  final UniFixture fixture;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final postponed = fixture.status == 'postponed';
    final label = fixture.played
        ? '${fixture.homeGoals} — ${fixture.awayGoals}'
        : postponed
            ? s.t('Postponed')
            : matchTimeLabel(fixture.kickoffAt);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: big ? 16 : 12,
        vertical: big ? 6 : 5,
      ),
      decoration: BoxDecoration(
        color: Uni.surface3,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: fixture.status == 'live' ? Uni.accent : Uni.line,
        ),
      ),
      child: Text(
        label,
        style: Uni.num(
          big ? 22 : 15,
          color: fixture.played ? Uni.text : Uni.dim,
          weight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Map a rejected `uni_match_admin_*` call to a readable message.
///
/// The RPCs raise short codes (`player_not_on_pitch`, `match_published`, …);
/// anything unrecognised falls back to [fallback] so the admin still sees that
/// the write did not go through.
String matchErrorText(
  AppStrings s,
  Object error, {
  required String fallback,
}) {
  final code = switch (error) {
    PostgrestException(:final message) => message,
    _ => error.toString(),
  };
  final key = switch (code) {
    'not_admin' => 'Admins only.',
    'fixture_not_found' || 'event_not_found' || 'club_not_in_fixture' =>
      'Could not load this match.',
    'match_published' => 'This match is published. Reopen it to make changes.',
    'starters_must_be_11' || 'duplicate_starter' || 'player_twice' =>
      'Pick 11 starters.',
    'must_have_one_keeper' => 'The two XIs need one goalkeeper.',
    'duplicate_bench' => 'Bench players must be different.',
    'bad_phase' || 'match_not_started' => 'Start the match first.',
    'bad_clock' || 'before_kickoff' => 'The event is before kick-off.',
    'player_required' => 'Pick a player first.',
    'sub_in_required' => 'Pick the player coming on.',
    'sub_out_not_on_pitch' || 'player_not_on_pitch' =>
      'This player is not on the pitch.',
    'sub_in_already_on_pitch' => 'That player is already on the pitch.',
    'no_first_yellow' => 'A second yellow needs a first booking.',
    'assist_only_on_goal' => 'Only goals take an assist.',
    'assist_equals_scorer' => 'A player cannot assist their own goal.',
    'player_not_in_lineup' ||
    'starter_not_in_club' ||
    'bench_not_in_club' ||
    'sub_in_not_in_lineup' ||
    'player_not_found' ||
    'assist_not_in_lineup' =>
      'That player is not in the line-up.',
    'no_lineups' || 'no_setup' => 'Add the line-ups first.',
    _ => null,
  };
  return s.t(key ?? fallback);
}

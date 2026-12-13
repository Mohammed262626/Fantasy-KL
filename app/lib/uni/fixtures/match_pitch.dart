import 'package:flutter/material.dart';

import '../../core/player_avatar.dart';
import '../models.dart';
import '../theme.dart';

/// A vertical match pitch for the Match Details > Line-ups tab.
///
/// Both XIs are drawn facing the centre circle: the home team's keeper sits at
/// the top goal, the away keeper at the bottom. Each player carries the events
/// that happened to them — a ball for a goal, cards, a substitution arrow and
/// the captain's `C` — so the tactics and the story read together.
class UniMatchHomePitch extends StatelessWidget {
  const UniMatchHomePitch({
    super.key,
    required this.homeName,
    required this.awayName,
    required this.homeShort,
    required this.awayShort,
    required this.homeStarters,
    required this.awayStarters,
    required this.events,
  });

  final String homeName;
  final String awayName;
  final String homeShort;
  final String awayShort;
  final List<UniMatchLineup> homeStarters;
  final List<UniMatchLineup> awayStarters;
  final List<UniMatchEvent> events;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _teamLabel(homeName, homeShort, homeStarters.length),
        LayoutBuilder(
          builder: (context, c) {
            final tileW = (c.maxWidth - 16) / 5;
            return Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Uni.pitch1, Uni.pitch2],
                ),
                borderRadius: BorderRadius.circular(Uni.rPitch),
                border: Border.all(color: Uni.line),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: _MatchPitchPainter())),
                  Column(
                    children: [
                      for (final pos in const ['GK', 'DEF', 'MID', 'FWD'])
                        _row(pos, homeStarters, tileW, homeShort),
                      const SizedBox(height: 10),
                      for (final pos in const ['FWD', 'MID', 'DEF', 'GK'])
                        _row(pos, awayStarters, tileW, awayShort),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
        _teamLabel(awayName, awayShort, awayStarters.length),
      ],
    );
  }

  Widget _teamLabel(String name, String short, int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(name, style: Uni.title(12.5)),
          const SizedBox(width: 6),
          Text('${_kitNumber(short) ?? ''} · $count',
              style: Uni.num(9, color: Uni.dim)),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _row(String pos, List<UniMatchLineup> all, double tileW, String short) {
    final players = all.where((l) => _posOf(l) == pos).toList()
      ..sort((a, b) => a.slot.compareTo(b.slot));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [for (final l in players) _tile(l, tileW, short)],
      ),
    );
  }

  static String _posOf(UniMatchLineup l) => l.player?.position ?? 'MID';

  Widget _tile(UniMatchLineup l, double tileW, String short) {
    final played = events.where((e) => e.playerId == l.playerId).toList();
    final goals = played.where((e) => e.isGoal).length;
    final yellow = played.where((e) => e.kind == 'yellow').length;
    final red = played.where((e) => e.isSentOff).length;
    final subOff = played.any((e) => e.isSub);
    final subOn =
        events.any((e) => e.isSub && e.subInPlayerId == l.playerId);

    final w = tileW.clamp(30.0, 58.0);
    final jerseyW = w * 0.74;
    final jerseyH = jerseyW * 1.08;
    final badge = (w * 0.34).clamp(12.0, 20.0);

    return SizedBox(
      width: w,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: jerseyH + 4,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                SizedBox(
                  width: jerseyW,
                  height: jerseyH,
                  child: CustomPaint(
                    painter: JerseyPainter(
                      color: Uni.kit(int.tryParse(_kitNumber(short) ?? '') ?? -1).$1,
                      sleeveColor:
                          Uni.kit(int.tryParse(_kitNumber(short) ?? '') ?? -1).$2,
                      number: _kitNumber(short),
                      numberColor:
                          Uni.kit(int.tryParse(_kitNumber(short) ?? '') ?? -1).$3,
                    ),
                  ),
                ),
                if (goals > 0)
                  Positioned(
                    top: -2,
                    left: -2,
                    child: _globe(Icons.sports_soccer_rounded, Uni.text, badge,
                        count: goals),
                  ),
                if (l.isCaptain)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: _circle('C', Uni.accent, Uni.onAccent, badge),
                  ),
                if (red > 0)
                  Positioned(
                    bottom: -3,
                    left: -2,
                    child: _card(Uni.warnDot, badge),
                  )
                else if (yellow > 0)
                  Positioned(
                    bottom: -3,
                    left: -2,
                    child: _card(Uni.gold, badge),
                  ),
                if (subOff)
                  Positioned(
                    bottom: -3,
                    right: -2,
                    child: _circle('↓', Uni.red, Colors.white, badge),
                  )
                else if (subOn)
                  Positioned(
                    bottom: -3,
                    right: -2,
                    child: _circle('↑', Uni.green, Colors.white, badge),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: w + 4,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
            decoration: BoxDecoration(
              color: Uni.text.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(4),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                l.player?.name ?? '',
                maxLines: 1,
                style: Uni.body((w * 0.2).clamp(8, 11).toDouble(),
                    color: Uni.isDark ? Colors.white : Uni.surface,
                    weight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(String text, Color bg, Color fg, double size) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: Uni.bg, width: 1.4),
      ),
      child: text == '→' || text == '↑' || text == '↓'
          ? Icon(Icons.arrow_upward_rounded,
              size: size * 0.6, color: fg, textDirection: TextDirection.rtl)
          : Text(text,
              style: Uni.num(size * 0.5, color: fg, weight: FontWeight.w800)),
    );
  }

  Widget _globe(IconData icon, Color color, double size, {int count = 1}) {
    return Container(
      padding: count > 1
          ? const EdgeInsets.symmetric(horizontal: 2)
          : EdgeInsets.zero,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Uni.bg,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: size * 0.8, color: color),
    );
  }

  Widget _card(Color color, double size) {
    return Container(
      width: size * 0.7,
      height: size * 0.9,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: Uni.bg, width: 1),
      ),
    );
  }

  static String? _kitNumber(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }
}

/// Centre circle, halfway line and two goal boxes, matching the squad pitch.
class _MatchPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Uni.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height * 0.5),
        Offset(size.width, size.height * 0.5), line);
    canvas.drawCircle(
        Offset(size.width / 2, size.height * 0.5),
        (size.width * 0.12).clamp(20, 52).toDouble(),
        line);
    // goal boxes at both ends
    final boxW = size.width * 0.5;
    final boxH = size.height * 0.12;
    canvas.drawRect(
        Rect.fromLTWH((size.width - boxW) / 2, 0, boxW, boxH), line);
    canvas.drawRect(
        Rect.fromLTWH((size.width - boxW) / 2, size.height - boxH, boxW, boxH),
        line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

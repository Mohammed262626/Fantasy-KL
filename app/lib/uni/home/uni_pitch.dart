import 'package:flutter/material.dart';

import '../../core/player_avatar.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';

enum PitchMode { opponent, points, price }

/// One pitch for all three Home tabs.
///
/// My Team shows the next opponent + difficulty, Points shows the gameweek
/// score (captain doubled), Transfers shows price + movement. Everything else
/// — rows, bench, C/V badges, star — is identical.
class UniPitch extends StatelessWidget {
  const UniPitch({
    super.key,
    required this.squad,
    required this.mode,
    this.opponents = const {},
    this.difficulty = const {},
    this.stats = const {},
    this.starId,
    this.pendingOut = const {},
    this.onTap,
  });

  final UniSquad squad;
  final PitchMode mode;
  final Map<String, UniOpponent> opponents;
  final Map<String, int> difficulty;
  final Map<String, UniPlayerStats> stats;
  final String? starId;
  final Set<String> pendingOut;
  final void Function(UniSquadPlayer player)? onTap;

  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _startersPerRow = {'GK': 1, 'DEF': 4, 'MID': 4, 'FWD': 2};

  List<UniSquadPlayer> _row(String pos) {
    final list = squad.starters.where((p) => p.player.position == pos).toList();
    list.sort((a, b) => a.player.price.compareTo(b.player.price));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final bench = squad.bench;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Uni.line),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CustomPaint(
          painter: _PitchPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            child: Column(
              children: [
                for (final pos in _positions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (var i = 0; i < _startersPerRow[pos]!; i++)
                          _row(pos).elementAtOrNull(i) == null
                              ? _emptyTile(pos)
                              : _tile(_row(pos)[i], bench: false),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text('BENCH',
                              style: Uni.num(7.5,
                                  color: Colors.white.withValues(alpha: 0.6))),
                          const Spacer(),
                          Text('order 1 → 4',
                              style: Uni.body(7,
                                  color: Colors.white.withValues(alpha: 0.45))),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final p in bench) _tile(p, bench: true),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyTile(String pos) {
    return Container(
      width: 54,
      height: 64,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add, size: 13, color: Colors.white70),
          Text(pos, style: Uni.num(7, color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _tile(UniSquadPlayer sp, {required bool bench}) {
    final p = sp.player;
    final isCaptain = sp.isCaptain;
    final isVice = sp.isVice;
    final isStar = p.id == starId;
    final isOut = pendingOut.contains(p.id);
    final color = p.club?.color ?? Uni.green;
    final width = bench ? 58.0 : 64.0;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 40,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              SizedBox(
                width: 36,
                height: 38,
                child: CustomPaint(
                  painter: JerseyPainter(
                    color: color,
                    number: _kitNumber(p.club?.shortName),
                    numberColor: Colors.white,
                  ),
                ),
              ),
              if (isCaptain || isVice)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    width: 15,
                    height: 15,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isCaptain ? Uni.gold : const Color(0xFF141414),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1),
                    ),
                    child: Text(isCaptain ? 'C' : 'V',
                        style: Uni.num(7.5,
                            color: isCaptain ? const Color(0xFF141414) : Colors.white,
                            weight: FontWeight.w800)),
                  ),
                ),
              if (isStar)
                const Positioned(
                  top: 0,
                  left: 0,
                  child: Icon(Icons.star_rounded, size: 13, color: Uni.gold),
                ),
              if (bench)
                Positioned(
                  bottom: -1,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141414),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text('${sp.subOrder ?? ''}',
                        style: Uni.num(7, color: Colors.white70)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
          decoration: const BoxDecoration(
            color: Color(0xE6141414),
            borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
          ),
          child: Text(
            _short(p.name),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Uni.body(7.5, color: Colors.white, weight: FontWeight.w700),
          ),
        ),
        Container(
          width: width,
          height: 17,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xE6262626),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(3)),
          ),
          child: _info(sp),
        ),
        if (isOut)
          Container(
            width: width,
            padding: const EdgeInsets.symmetric(vertical: 1),
            color: Uni.red,
            alignment: Alignment.center,
            child: Text('OUT', style: Uni.num(6.5, color: Colors.white)),
          ),
      ],
    );

    return SizedBox(
      width: width,
      child: onTap == null
          ? content
          : InkWell(
              onTap: () => onTap!(sp),
              borderRadius: BorderRadius.circular(6),
              child: content,
            ),
    );
  }

  Widget _info(UniSquadPlayer sp) {
    final p = sp.player;
    switch (mode) {
      case PitchMode.opponent:
        final opp = opponents[p.clubId];
        final diff = difficulty[p.clubId] ?? 0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              opp == null
                  ? '—'
                  : '${opp.shortName} (${opp.home ? 'H' : 'A'})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Uni.body(7.5, color: Colors.white70),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 6,
                    height: 2.5,
                    margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    decoration: BoxDecoration(
                      color: _difficultyColor(diff),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
              ],
            ),
          ],
        );
      case PitchMode.points:
        final s = stats[p.id];
        final pts = (s?.points ?? 0) * (sp.isCaptain ? 2 : 1);
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$pts',
                  style: Uni.num(10.5,
                      color: pts > 0 ? Uni.lime : Colors.white54,
                      weight: FontWeight.w800)),
              if (sp.isCaptain) ...[
                const SizedBox(width: 2),
                Text('x2', style: Uni.num(6.5, color: Uni.gold)),
              ],
            ],
          ),
        );
      case PitchMode.price:
        final delta = p.priceChange;
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('£${p.price.toStringAsFixed(1)}',
                  style: Uni.num(8.5, color: Colors.white, weight: FontWeight.w700)),
              const SizedBox(width: 2),
              Text(
                delta == 0
                    ? '0.0'
                    : '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                style: Uni.num(6.5,
                    color: delta > 0
                        ? Uni.green
                        : delta < 0
                            ? Uni.red
                            : Colors.white38),
              ),
            ],
          ),
        );
    }
  }

  static Color _difficultyColor(int diff) => switch (diff) {
        1 => Uni.green,
        2 => Uni.amber,
        3 => Uni.red,
        _ => Colors.white24,
      };

  static String _short(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.length == 1 ? parts.first : parts.last;
  }

  static String? _kitNumber(String? short) {
    if (short == null || short.isEmpty) return null;
    return RegExp(r'(\d+)').firstMatch(short)?.group(1);
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Uni.pitch1, Uni.pitch2],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.03);
    const band = 36.0;
    var y = 0.0;
    var light = true;
    while (y < size.height) {
      if (light) {
        canvas.drawRect(
            Offset(0, y) & Size(size.width, band.clamp(0, size.height - y)), stripe);
      }
      y += band;
      light = !light;
    }

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(5), const Radius.circular(8)),
      line,
    );
    canvas.drawLine(
        Offset(5, size.height * 0.46),
        Offset(size.width - 5, size.height * 0.46),
        line);
    canvas.drawCircle(Offset(size.width / 2, size.height * 0.46), 30, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
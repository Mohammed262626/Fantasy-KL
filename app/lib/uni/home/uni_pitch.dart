import 'dart:math' as math;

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
///
/// Rows are always GK → DEF → MID → FWD. Starters arrive in stable slot order
/// from [UniSquad.starters]; the bench always renders GK → DEF → MID → FWD.
/// Sizes are derived from the available width so phones and tablets both get
/// a correctly proportioned pitch (no fixed pixel layout).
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
    this.draggable = false,
    this.locked = false,
    this.draggingId,
    this.dropTargets = const {},
    this.onDragStarted,
    this.onDragEnded,
    this.onSwap,
    this.showBench = true,
    this.allPlayers = false,
    this.availableHeight,
  });

  final UniSquad squad;
  final PitchMode mode;
  final Map<String, UniOpponent> opponents;
  final Map<String, int> difficulty;
  final Map<String, UniPlayerStats> stats;
  final String? starId;
  final Set<String> pendingOut;
  final void Function(UniSquadPlayer player)? onTap;

  final bool draggable;
  final bool locked;
  final String? draggingId;
  final Set<String> dropTargets;
  final void Function(UniSquadPlayer player)? onDragStarted;
  final VoidCallback? onDragEnded;
  final void Function(String fromId, String toId)? onSwap;
  final bool showBench;

  /// Transfers mode: render the whole 15-man squad (2/5/5/3) instead of the XI.
  final bool allPlayers;

  /// Space (logical px) the pitch may occupy. When set, shirts also shrink
  /// with the screen height so a phone never needs to scroll just to see the
  /// bench. Leave null inside unbounded scroll views.
  final double? availableHeight;

  static const _positions = ['GK', 'DEF', 'MID', 'FWD'];
  static const _quota = {'GK': 2, 'DEF': 5, 'MID': 5, 'FWD': 3};

  List<UniSquadPlayer> _row(String pos) {
    if (allPlayers) {
      final list =
          squad.players.where((p) => p.player.position == pos).toList()
            ..sort((a, b) => (a.slot ?? 999).compareTo(b.slot ?? 999));
      return list;
    }
    return squad.starters.where((p) => p.player.position == pos).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Inner pitch width after the container/inner padding below.
          final inner = constraints.maxWidth - 20;
          // The widest possible row is five (DEF/MID) — size every tile from it.
          final widthBased = (inner / 5 - 4).clamp(42.0, 150.0).toDouble();
          // On short screens the limiting factor is height, not width.
          final byHeight = _tileFromHeight(availableHeight);
          final tileW = math.min(widthBased, byHeight).clamp(42.0, 150.0).toDouble();
          final compact = tileW < 62;

          return Container(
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
                          padding: EdgeInsets.only(bottom: compact ? 3 : 6),
                          child: _rowView(pos, tileW),
                        ),
                      if (showBench)
                        Container(
                          padding: EdgeInsets.only(top: compact ? 4 : 6),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.22)),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Text('BENCH',
                                      style: Uni.num(7.5,
                                          color:
                                              Colors.white.withValues(alpha: 0.6))),
                                  if (!compact) ...[
                                    const Spacer(),
                                    Text('GK → DEF → MID → FWD',
                                        style: Uni.body(7,
                                            color: Colors.white
                                                .withValues(alpha: 0.45))),
                                  ],
                                ],
                              ),
                              SizedBox(height: compact ? 2 : 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  for (final p in squad.bench)
                                    _tile(p, tileW: tileW * 0.9, bench: true),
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
        },
      ),
    );
  }

  double _tileFromHeight(double? height) {
    if (height == null || !height.isFinite || height <= 0) {
      return double.infinity;
    }
    final fixed = showBench ? 116.0 : 92.0;
    final slope = showBench ? 5.66 : 4.62;
    return (height - fixed) / slope;
  }

  Widget _rowView(String pos, double tileW) {
    final players = _row(pos);
    final count = allPlayers
        ? _quota[pos]!
        : (players.isEmpty ? 1 : players.length);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < count; i++)
          if (players.elementAtOrNull(i) == null)
            _emptyTile(pos, tileW)
          else
            _tile(players[i], tileW: tileW, bench: false),
      ],
    );
  }

  Widget _emptyTile(String pos, double tileW) {
    return Container(
      width: tileW,
      height: tileW * 1.02,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add, size: tileW * 0.24, color: Colors.white70),
          Text(pos,
              style: Uni.num((tileW * 0.13).clamp(6.5, 11).toDouble(),
                  color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _tile(UniSquadPlayer sp, {required double tileW, required bool bench}) {
    final p = sp.player;
    final isCaptain = sp.isCaptain;
    final isVice = sp.isVice;
    final isStar = p.id == starId;
    final isOut = pendingOut.contains(p.id);
    final color = p.club?.color ?? Uni.green;

    final jerseyW = tileW * 0.58;
    final jerseyH = jerseyW * 1.06;
    final badge = (tileW * 0.26).clamp(11.0, 22.0).toDouble();
    final labelSize = (tileW * 0.145).clamp(6.8, 13.0).toDouble();
    final infoSize = (tileW * 0.135).clamp(6.5, 12.0).toDouble();
    final infoH = (tileW * 0.33).clamp(16.0, 34.0).toDouble();

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: jerseyH + 2,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              SizedBox(
                width: jerseyW,
                height: jerseyH,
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
                    width: badge,
                    height: badge,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isCaptain ? Uni.gold : const Color(0xFF141414),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1),
                    ),
                    child: Text(isCaptain ? 'C' : 'V',
                        style: Uni.num((badge * 0.5).clamp(6.5, 11).toDouble(),
                            color: isCaptain
                                ? const Color(0xFF141414)
                                : Colors.white,
                            weight: FontWeight.w800)),
                  ),
                ),
              if (isStar)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Icon(Icons.star_rounded,
                      size: (tileW * 0.2).clamp(10, 18).toDouble(), color: Uni.gold),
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
                        style: Uni.num((tileW * 0.11).clamp(6, 9).toDouble(),
                            color: Colors.white70)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: tileW,
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
          decoration: const BoxDecoration(
            color: Color(0xE6141414),
            borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
          ),
          child: Text(
            '(${p.position}) ${p.name}',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Uni.body(labelSize,
                color: Colors.white, weight: FontWeight.w700),
          ),
        ),
        Container(
          width: tileW,
          height: infoH,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xE6262626),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(3)),
          ),
          child: _info(sp, infoSize),
        ),
        if (isOut)
          Container(
            width: tileW,
            padding: const EdgeInsets.symmetric(vertical: 1),
            color: Uni.red,
            alignment: Alignment.center,
            child: Text('OUT',
                style: Uni.num((tileW * 0.1).clamp(6, 8).toDouble(),
                    color: Colors.white)),
          ),
      ],
    );

    Widget tile = SizedBox(
      width: tileW,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.9, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey(
              '${p.id}:${sp.isStarter}:${sp.slot}:$isCaptain:$isVice:$bench'),
          child: content,
        ),
      ),
    );

    final canDrag = draggable && !locked;
    if (canDrag) {
      final isTarget =
          draggingId != null && dropTargets.contains(p.id) && draggingId != p.id;
      final isDragged = draggingId == p.id;
      final dim = draggingId != null && !isTarget && !isDragged;

      final base = tile;
      final target = DragTarget<String>(
        onWillAcceptWithDetails: (details) => details.data != p.id,
        onAcceptWithDetails: (details) =>
            onSwap?.call(details.data, p.id),
        builder: (context, candidate, rejected) {
          final hover = candidate.isNotEmpty;
          return AnimatedOpacity(
            duration: const Duration(milliseconds: 130),
            opacity: dim ? 0.34 : 1,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              scale: isTarget && hover ? 1.05 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isTarget
                        ? Uni.lime
                            .withValues(alpha: hover ? 0.95 : 0.55)
                        : Colors.transparent,
                    width: hover ? 2.2 : 1.4,
                  ),
                  color: isTarget
                      ? Uni.lime.withValues(alpha: hover ? 0.16 : 0.06)
                      : Colors.transparent,
                  boxShadow: hover && isTarget
                      ? [
                          BoxShadow(
                            color: Uni.lime.withValues(alpha: 0.25),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: base,
              ),
            ),
          );
        },
      );

      tile = LongPressDraggable<String>(
        data: p.id,
        hapticFeedbackOnStart: true,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () => onDragStarted?.call(sp),
        onDragEnd: (_) => onDragEnded?.call(),
        feedback: Material(
          type: MaterialType.transparency,
          child: _feedback(sp, color, tileW),
        ),
        childWhenDragging: Opacity(opacity: 0.22, child: base),
        child: target,
      );
    }

    if (onTap == null) return tile;
    return InkWell(
      onTap: () => onTap!(sp),
      borderRadius: BorderRadius.circular(6),
      child: tile,
    );
  }

  Widget _feedback(UniSquadPlayer sp, Color color, double tileW) {
    final w = (tileW * 1.15).clamp(64.0, 120.0).toDouble();
    // Translate the artwork (not the drag hit-point) so the shirt sits above
    // the finger while DragTarget still resolves under the pointer.
    return Transform.translate(
      offset: Offset(-w * 0.5, -w * 1.15),
      child: Transform.rotate(
      angle: 0.035,
      child: Container(
        width: w,
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: Uni.surface3,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Uni.lime.withValues(alpha: 0.8), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: w * 0.42,
              height: w * 0.45,
              child: CustomPaint(
                painter: JerseyPainter(
                  color: color,
                  number: _kitNumber(sp.player.club?.shortName),
                  numberColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '(${sp.player.position}) ${sp.player.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Uni.body(9, color: Colors.white, weight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _info(UniSquadPlayer sp, double infoSize) {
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
              style: Uni.body(infoSize, color: Colors.white70),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: (infoSize * 0.7).clamp(5, 9).toDouble(),
                    height: (infoSize * 0.26).clamp(2, 3.5).toDouble(),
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
        final onBench = !sp.isStarter;
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$pts',
                  style: Uni.num((infoSize * 1.35).clamp(8.5, 15).toDouble(),
                      color: onBench
                          ? Colors.white38
                          : pts > 0
                              ? Uni.lime
                              : Colors.white54,
                      weight: FontWeight.w800)),
              if (sp.isCaptain) ...[
                const SizedBox(width: 2),
                Text('x2', style: Uni.num((infoSize * 0.8).clamp(5.5, 9).toDouble(),
                    color: Uni.gold)),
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
                  style: Uni.num((infoSize * 1.1).clamp(7.5, 13).toDouble(),
                      color: Colors.white, weight: FontWeight.w700)),
              const SizedBox(width: 2),
              Text(
                delta == 0
                    ? '0.0'
                    : '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                style: Uni.num((infoSize * 0.85).clamp(6, 10).toDouble(),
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
    final band = size.height / 9;
    if (band > 0) {
      var y = 0.0;
      var light = true;
      while (y < size.height) {
        if (light) {
          canvas.drawRect(
              Offset(0, y) &
                  Size(size.width, band.clamp(0, size.height - y).toDouble()),
              stripe);
        }
        y += band;
        light = !light;
      }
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
        Offset(5, size.height * 0.5),
        Offset(size.width - 5, size.height * 0.5),
        line);
    canvas.drawCircle(
        Offset(size.width / 2, size.height * 0.5),
        (size.width * 0.11).clamp(18, 48).toDouble(),
        line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
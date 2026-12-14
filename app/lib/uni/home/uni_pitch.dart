import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';

import '../../core/player_avatar.dart';
import '../../l10n/app_strings.dart';
import '../models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets.dart';

enum PitchMode { opponent, points, price }

/// One pitch for all three Home tabs.
///
/// My Team shows the next opponent, Points shows the gameweek score (captain
/// doubled) and Transfers shows price + movement. Everything else — rows,
/// bench, C/V badges, star — is identical.
///
/// Rows are always GK → DEF → MID → FWD. Starters arrive in stable slot order
/// from [UniSquad.starters]; the bench always renders GK → DEF → MID → FWD.
/// Sizes are derived from the available width so phones and tablets both get
/// a correctly proportioned pitch (no fixed pixel layout).
///
/// The pitch surface is neutral (stripes are painted in code). Shirts use the
/// batch kit colours, the bench sits on an accent-tinted panel and unavailable
/// players carry a red `!` dot.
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
    final s = AppStrings.of(context);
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
              borderRadius: BorderRadius.circular(Uni.rPitch),
              border: Border.all(color: Uni.line),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Uni.rPitch - 6),
              child: CustomPaint(
                painter: _PitchPainter(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                  child: Column(
                    children: [
                      for (final pos in _positions)
                        Padding(
                          padding: EdgeInsets.only(bottom: compact ? 3 : 6),
                          child: _rowView(s, pos, tileW),
                        ),
                      if (showBench)
                        Container(
                          margin: EdgeInsets.only(top: compact ? 4 : 6),
                          padding: EdgeInsets.fromLTRB(6, compact ? 5 : 7, 6, 6),
                          decoration: BoxDecoration(
                            color: Uni.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Uni.accent.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              for (final p in squad.bench)
                                _tile(s, p, tileW: tileW * 0.9, bench: true),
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

  Widget _rowView(AppStrings s, String pos, double tileW) {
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
            _tile(s, players[i], tileW: tileW, bench: false),
      ],
    );
  }

  Widget _emptyTile(String pos, double tileW) {
    return Container(
      width: tileW,
      height: tileW * 1.02,
      decoration: BoxDecoration(
        color: Uni.surface.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Uni.line),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.add_rounded, size: tileW * 0.26, color: Uni.dim),
          Text(pos,
              style: Uni.num((tileW * 0.14).clamp(7, 12).toDouble(),
                  color: Uni.dim)),
        ],
      ),
    );
  }

  Widget _tile(AppStrings s, UniSquadPlayer sp,
      {required double tileW, required bool bench}) {
    final p = sp.player;
    final isCaptain = sp.isCaptain;
    final isVice = sp.isVice;
    final isStar = p.id == starId;
    final isOut = pendingOut.contains(p.id) || !p.isActive;
    final (body, sleeve, num) = Uni.kit(int.tryParse(p.batch) ?? -1);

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
                    color: body,
                    sleeveColor: sleeve,
                    number: _kitNumber(p.club?.shortName),
                    numberColor: num,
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
                      color: isCaptain ? Uni.accent : Uni.surface3,
                      shape: BoxShape.circle,
                      border: Border.all(color: Uni.bg, width: 1.4),
                    ),
                    child: Text(isCaptain ? 'C' : 'V',
                        style: Uni.num((badge * 0.5).clamp(6.5, 11).toDouble(),
                            color: isCaptain ? Uni.onAccent : Uni.text,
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
              if (!p.isActive)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    width: badge * 0.72,
                    height: badge * 0.72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Uni.warnDot,
                      shape: BoxShape.circle,
                      border: Border.all(color: Uni.bg, width: 1),
                    ),
                    child: Text('!',
                        style: Uni.num((badge * 0.44).clamp(6, 10).toDouble(),
                            color: Colors.white)),
                  ),
                ),
              if (bench)
                Positioned(
                  bottom: -1,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Uni.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text('${sp.subOrder ?? ''}',
                        style: Uni.num((tileW * 0.11).clamp(6, 9).toDouble(),
                            color: Uni.onAccent)),
                  ),
                ),
              if (p.hasFlag)
                Positioned(
                  bottom: -1,
                  right: 0,
                  child: UniStatusBadge(
                    status: p.status,
                    height: (badge * 0.8).clamp(12, 18).toDouble(),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        // Name (position) — auto-scales down instead of clipping long names.
        SizedBox(
          width: tileW,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '(${p.position}) ${p.name}',
              maxLines: 1,
              style: Uni.body(labelSize,
                  color: Uni.text, weight: FontWeight.w700),
            ),
          ),
        ),
        if (isCaptain)
          Container(
            width: tileW * 0.72,
            height: 3,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: Uni.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        Container(
          width: tileW,
          height: infoH,
          margin: const EdgeInsets.only(top: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Uni.surface3,
            borderRadius: BorderRadius.circular(8),
          ),
          child: _info(sp, infoSize),
        ),
        if (isOut)
          Container(
            width: tileW,
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.symmetric(vertical: 1),
            decoration: BoxDecoration(
              color: Uni.warnDot,
              borderRadius: BorderRadius.circular(4),
            ),
            alignment: Alignment.center,
            child: Text(
                pendingOut.contains(p.id) ? s.t('OUT') : s.t('UNAVAILABLE'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Uni.num((tileW * 0.1).clamp(5.5, 8).toDouble(),
                    color: Colors.white)),
          ),
        if (p.hasFlag && !isOut)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: UniAvailabilityLine(
              status: p.status,
              reason: p.availabilityReason,
              returnGameweek: p.returnGameweek,
              textSize: (tileW * 0.14).clamp(6.5, 9.5).toDouble(),
            ),
          ),
      ],
    );

    Widget tile = SizedBox(
      width: tileW,
      child: AnimatedSwitcher(
        duration: Uni.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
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
            duration: Uni.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 130),
            opacity: dim ? 0.34 : 1,
            child: AnimatedScale(
              duration: Uni.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
              scale: isTarget && hover ? 1.05 : 1,
              child: AnimatedContainer(
                duration: Uni.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isTarget
                        ? Uni.accent
                            .withValues(alpha: hover ? 0.95 : 0.55)
                        : Colors.transparent,
                    width: hover ? 2.2 : 1.4,
                  ),
                  color: isTarget
                      ? Uni.accent.withValues(alpha: hover ? 0.16 : 0.06)
                      : Colors.transparent,
                  boxShadow: hover && isTarget
                      ? [
                          BoxShadow(
                            color: Uni.accent.withValues(alpha: 0.25),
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

      // Desktop browsers have a precise pointer, so an immediate drag is what
      // users expect: a 500 ms long-press never fires for a mouse, so
      // [LongPressDraggable] silently does nothing there. Touch devices keep the
      // long-press so vertical scrolling of the page still wins over a swipe.
      final precisePointer = kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.linux);

      tile = precisePointer
          ? Draggable<String>(
              data: p.id,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              onDragStarted: () => onDragStarted?.call(sp),
              onDragEnd: (_) => onDragEnded?.call(),
              feedback: Material(
                type: MaterialType.transparency,
                child: _feedback(sp, tileW),
              ),
              childWhenDragging: Opacity(opacity: 0.22, child: base),
              child: target,
            )
          : LongPressDraggable<String>(
              data: p.id,
              hapticFeedbackOnStart: true,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              onDragStarted: () => onDragStarted?.call(sp),
              onDragEnd: (_) => onDragEnded?.call(),
              feedback: Material(
                type: MaterialType.transparency,
                child: _feedback(sp, tileW),
              ),
              childWhenDragging: Opacity(opacity: 0.22, child: base),
              child: target,
            );
    }

    if (onTap == null) return tile;
    return InkWell(
      onTap: () => onTap!(sp),
      borderRadius: BorderRadius.circular(10),
      child: tile,
    );
  }

  Widget _feedback(UniSquadPlayer sp, double tileW) {
    final w = (tileW * 1.15).clamp(64.0, 120.0).toDouble();
    final (body, sleeve, num) =
        Uni.kit(int.tryParse(sp.player.batch) ?? -1);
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
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Uni.accent.withValues(alpha: 0.8), width: 1.2),
          boxShadow: Uni.floatShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: w * 0.42,
              height: w * 0.45,
              child: CustomPaint(
                painter: JerseyPainter(
                  color: body,
                  sleeveColor: sleeve,
                  number: _kitNumber(sp.player.club?.shortName),
                  numberColor: num,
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
                style: Uni.body(9, color: Uni.text, weight: FontWeight.w700),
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
        return Text(
          opp == null ? '—' : '${opp.shortName} (${opp.home ? 'H' : 'A'})',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Uni.body(infoSize, color: Uni.dim),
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
              // Auto-sub marker: green up = came on, red down = went off.
              if (sp.subIn) ...[
                Icon(Icons.arrow_upward_rounded,
                    size: (infoSize * 1.2).clamp(8, 14).toDouble(),
                    color: Uni.green),
                const SizedBox(width: 1),
              ] else if (sp.subOut) ...[
                Icon(Icons.arrow_downward_rounded,
                    size: (infoSize * 1.2).clamp(8, 14).toDouble(),
                    color: Uni.warn),
                const SizedBox(width: 1),
              ],
              Text('$pts',
                  style: Uni.num((infoSize * 1.35).clamp(8.5, 15).toDouble(),
                      color: onBench
                          ? Uni.faint
                          : pts > 0
                              ? Uni.accent
                              : Uni.dim,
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
                      color: Uni.text, weight: FontWeight.w700)),
              const SizedBox(width: 2),
              Text(
                delta == 0
                    ? '0.0'
                    : '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                style: Uni.num((infoSize * 0.85).clamp(6, 10).toDouble(),
                    color: delta > 0
                        ? Uni.green
                        : delta < 0
                            ? Uni.warn
                            : Uni.faint),
              ),
            ],
          ),
        );
    }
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
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Uni.pitch1, Uni.pitch2],
      ).createShader(rect);
    canvas.drawRect(rect, bg);

    final stripe = Paint()..color = Uni.text.withValues(alpha: 0.03);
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
      ..color = Uni.line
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

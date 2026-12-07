import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Brand mark: a lime ring with a pitch inside.
class UniLogo extends StatelessWidget {
  const UniLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Uni.surface2,
        border: Border.all(color: Uni.lime, width: 2),
        boxShadow: [
          BoxShadow(
            color: Uni.lime.withValues(alpha: 0.18),
            blurRadius: size * 0.45,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipOval(
        child: CustomPaint(
          painter: _MiniPitchPainter(),
          child: Center(
            child: Icon(Icons.sports_soccer,
                size: size * 0.46, color: Uni.text),
          ),
        ),
      ),
    );
  }
}

/// Faint pitch stripes used behind splash / auth.
class PitchBackdrop extends StatelessWidget {
  const PitchBackdrop({super.key, required this.child, this.opacity = 1});

  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Uni.bg),
        Opacity(opacity: opacity, child: CustomPaint(painter: _StripePainter())),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Uni.bg.withValues(alpha: 0.15),
                  Uni.bg.withValues(alpha: 0.75),
                  Uni.bg,
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Standard page frame inside the bottom-nav shell.
class UniPage extends StatelessWidget {
  const UniPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.child,
  });

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Uni.title(21)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsetsDirectional.only(end: 6),
                              decoration: BoxDecoration(
                                color: Uni.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Uni.body(11.5,
                                    color: Uni.dim, weight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Placeholder for a screen whose build step has not landed yet.
class UniStub extends StatelessWidget {
  const UniStub({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.step,
  });

  final IconData icon;
  final String title;
  final String message;
  final int? step;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          decoration: Uni.card(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Uni.surface2,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Uni.line),
                ),
                child: Icon(icon, color: Uni.lime, size: 26),
              ),
              const SizedBox(height: 14),
              Text(title, textAlign: TextAlign.center, style: Uni.title(17)),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Uni.body(12.5, color: Uni.dim),
              ),
              if (step != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: Uni.lime.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Uni.lime.withValues(alpha: 0.35)),
                  ),
                  child: Text('Build step $step',
                      style: Uni.num(10, color: Uni.lime)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StripePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Uni.pitch1.withValues(alpha: 0.55);
    const band = 42.0;
    var y = 0.0;
    var light = true;
    while (y < size.height) {
      final h = math.min(band, size.height - y);
      canvas.drawRect(Offset(0, y) & Size(size.width, h),
          light ? paint : (Paint()..color = Uni.pitch2.withValues(alpha: 0.45)));
      y += band;
      light = !light;
    }

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final s = size.width / 360.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(12 * s, 12 * s, 336 * s, size.height - 24 * s),
        Radius.circular(10 * s),
      ),
      line,
    );
    canvas.drawLine(
        Offset(12 * s, size.height / 2), Offset(348 * s, size.height / 2), line);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), 46 * s, line);
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - 58 * s, 12 * s, 116 * s, 44 * s), line);
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - 58 * s, size.height - 56 * s, 116 * s, 44 * s),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MiniPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final g = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Uni.pitch1, Uni.pitch2],
      ).createShader(rect);
    canvas.drawRect(rect, g);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), line);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width * 0.17, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
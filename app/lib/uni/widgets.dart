import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Shows [message] as a floating toast in the bottom corner: an icon, the
/// message and a dismiss button. Errors use the warn colour and are surfaced
/// here rather than inline. Auto-dismisses after 4 seconds.
///
/// When [onTap] is given the whole toast becomes tappable (used by foreground
/// push messages to open the screen they refer to).
void showUniToast(
  BuildContext context,
  String message, {
  bool error = false,
  VoidCallback? onTap,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      width: 256,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      content: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                messenger.hideCurrentSnackBar();
                onTap();
              },
        child: Row(
          children: [
            Icon(
              error
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 17,
              color: error ? Uni.warn : Uni.accent,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: Uni.body(12.5))),
            InkWell(
              onTap: messenger.hideCurrentSnackBar,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close_rounded, size: 15, color: Uni.faint),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A modal sheet that becomes a centred card on wide screens (≥700px).
///
/// Below 700px it is a normal bottom sheet; at or above it renders a floating
/// card capped at 560px so the same content reads well on tablets. The route
/// is modal, so focus is trapped and Esc/backdrop dismissal still works.
Future<T?> showUniSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext context) builder,
}) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: wide ? Colors.transparent : Uni.surface,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    constraints: wide ? const BoxConstraints(maxWidth: 560) : null,
    shape: wide
        ? null
        : const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(Uni.rSheet)),
          ),
    builder: (ctx) {
      if (!wide) return builder(ctx);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Material(
            color: Uni.surface,
            borderRadius: BorderRadius.circular(Uni.rSheet),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(child: builder(ctx)),
          ),
        ),
      );
    },
  );
}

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
        border: Border.all(color: Uni.accent, width: 2),
        boxShadow: [
          BoxShadow(
            color: Uni.accent.withValues(alpha: 0.18),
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
                child: Icon(icon, color: Uni.accent, size: 26),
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
                    color: Uni.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Uni.accent.withValues(alpha: 0.35)),
                  ),
                  child: Text('Build step $step',
                      style: Uni.num(10, color: Uni.accent)),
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
      ..color = Uni.text.withValues(alpha: 0.16)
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
      ..color = Uni.text.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(0, size.height / 2), Offset(size.width, size.height / 2), line);
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width * 0.17, line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
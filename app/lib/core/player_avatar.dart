import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'paper_theme.dart';

/// Player headshot with an offline-first story:
///
/// * a photo (`photo_url`) is fetched once and kept in the **disk cache**
///   (`cached_network_image`), so re-opening a tab never re-downloads it;
/// * with no photo — or while it loads, or if it fails — a painted fallback
///   shows the batch colour, the player's initials and the jersey mark.
///
/// Every player therefore has a picture today, and real photos only make it
/// better.
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.batchShort,
    this.size = 40,
    this.showJersey = false,
  });

  final String name;
  final String? photoUrl;

  /// Team/batch short code (`B29`), used for the colour and the initials badge.
  final String? batchShort;
  final double size;

  /// Adds the painted jersey behind the initials (used on the pitch).
  final bool showJersey;

  static String initialsOf(String name) {
    final raw = name.trim();
    if (raw.isEmpty) return '؟';
    final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '؟';
    if (words.length == 1) return String.fromCharCodes(words.first.runes.take(2));
    return '${String.fromCharCodes(words[0].runes.take(1))}'
        '${String.fromCharCodes(words[1].runes.take(1))}';
  }

  @override
  Widget build(BuildContext context) {
    final url = (photoUrl ?? '').trim();
    final fallback = _Fallback(
      name: name,
      batchShort: batchShort,
      size: size,
      showJersey: showJersey,
    );

    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: url.isEmpty
            ? fallback
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                // Disk cache first: no spinner flash after the first load.
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
                fadeInDuration: const Duration(milliseconds: 150),
              ),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({
    required this.name,
    required this.batchShort,
    required this.size,
    required this.showJersey,
  });

  final String name;
  final String? batchShort;
  final double size;
  final bool showJersey;

  @override
  Widget build(BuildContext context) {
    final kit = batchColor(batchShort ?? '');
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: kit,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (showJersey)
            SizedBox(
              width: size * 0.78,
              height: size * 0.78,
              child: CustomPaint(painter: JerseyPainter(color: P.paper.withValues(alpha: 0.22))),
            ),
          Text(
            PlayerAvatar.initialsOf(name),
            style: TextStyle(
              fontFamily: PFont.display,
              fontWeight: FontWeight.w900,
              fontSize: size * 0.38,
              height: 1,
              color: P.paper,
            ),
          ),
        ],
      ),
    );
  }
}

/// Painted football shirt, shared by the pitch chips and the avatars.
class JerseyPainter extends CustomPainter {
  const JerseyPainter({
    required this.color,
    this.sleeveColor,
    this.number,
    this.numberColor,
  });

  final Color color;

  /// Sleeve colour (batch kit). When set the shirt is drawn with the body in
  /// [color] and the sleeves in this colour, matching the design system's
  /// horizontal kit gradient.
  final Color? sleeveColor;

  /// Batch number printed on the chest (e.g. `29`).
  final String? number;
  final Color? numberColor;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64.0;
    final sy = size.height / 52.0;

    final body = Path()
      ..moveTo(14 * sx, 6 * sy)
      ..lineTo(26 * sx, 2 * sy)
      ..lineTo(38 * sx, 2 * sy)
      ..lineTo(50 * sx, 6 * sy)
      ..lineTo(58 * sx, 16 * sy)
      ..lineTo(49 * sx, 22 * sy)
      ..lineTo(45 * sx, 18 * sy)
      ..lineTo(45 * sx, 48 * sy)
      ..lineTo(19 * sx, 48 * sy)
      ..lineTo(19 * sx, 18 * sy)
      ..lineTo(15 * sx, 22 * sy)
      ..lineTo(6 * sx, 16 * sy)
      ..close();

    final bodyPaint = Paint();
    if (sleeveColor != null) {
      bodyPaint.shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          sleeveColor!,
          sleeveColor!,
          color,
          color,
          sleeveColor!,
          sleeveColor!,
        ],
        stops: const [0, 0.23, 0.23, 0.77, 0.77, 1],
      ).createShader(Offset.zero & size);
    } else {
      bodyPaint.color = color;
    }
    canvas.drawPath(body, bodyPaint);
    canvas.drawPath(
      body,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // collar
    canvas.drawPath(
      Path()
        ..moveTo(25 * sx, 2 * sy)
        ..cubicTo(26 * sx, 9 * sy, 38 * sx, 9 * sy, 39 * sx, 2 * sy)
        ..close(),
      Paint()..color = Colors.black.withValues(alpha: 0.30),
    );

    final label = number;
    if (label != null && label.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: PFont.numbers,
            fontSize: 20 * sy,
            height: 1,
            color: numberColor ?? Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset((size.width - tp.width) / 2, 20 * sy),
      );
    }
  }

  @override
  bool shouldRepaint(covariant JerseyPainter old) =>
      old.color != color || old.number != number || old.numberColor != numberColor;
}

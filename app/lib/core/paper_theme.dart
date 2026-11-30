import 'dart:math' as math;

import 'package:flutter/material.dart';

/// «ورق كسلا» — the KaMSA Fantasy paper identity.
///
/// Four earthy colours only, thick single-colour borders, hard offset shadows,
/// small radii and hand-drawn line icons. Nothing here glows, gradients or
/// blurs — the whole point is that it looks printed, not generated.
///
/// The fields are resolved from the active [Brightness] via [apply], so every
/// widget that reads `P.*` follows the theme. That is also why they can no
/// longer be `const` — widgets using them rebuild on a theme switch.
class P {
  // ---- light (day sheet) ----
  static const _day = _Palette(
    paper: Color(0xFFF3EBDB),
    paperShade: Color(0xFFE7DBC3),
    paperDeep: Color(0xFFDACBAE),
    ink: Color(0xFF1F1710),
    inkSoft: Color(0xFF4B3C2C),
    muted: Color(0xFF7C6A54),
    green: Color(0xFF1D4630),
    greenInk: Color(0xFF2C6144),
    rust: Color(0xFFBF5520),
    rustLight: Color(0xFFD9772F),
    sand: Color(0xFFD9A441),
    hair: Color(0xFFB9A88B),
  );

  // ---- dark (night sheet) ----
  static const _night = _Palette(
    paper: Color(0xFF17130E),
    paperShade: Color(0xFF241D15),
    paperDeep: Color(0xFF2F261A),
    ink: Color(0xFFF2EADB),
    inkSoft: Color(0xFFD6C7AF),
    muted: Color(0xFFA0906F),
    green: Color(0xFF4E9C6E),
    greenInk: Color(0xFF6FB98D),
    rust: Color(0xFFE07B39),
    rustLight: Color(0xFFF09A5C),
    sand: Color(0xFFE0B755),
    hair: Color(0xFF4A3E2E),
  );

  static _Palette _active = _day;
  static bool isDark = false;

  /// Resolves the palette for [brightness]. Called from the theme builders.
  static void apply(Brightness brightness) {
    isDark = brightness == Brightness.dark;
    _active = isDark ? _night : _day;
  }

  static Color get paper => _active.paper;
  static Color get paperShade => _active.paperShade;
  static Color get paperDeep => _active.paperDeep;
  static Color get ink => _active.ink;
  static Color get inkSoft => _active.inkSoft;
  static Color get muted => _active.muted;
  static Color get green => _active.green;
  static Color get greenInk => _active.greenInk;
  static Color get rust => _active.rust;
  static Color get rustLight => _active.rustLight;
  static Color get sand => _active.sand;
  static Color get hair => _active.hair;
}

class _Palette {
  const _Palette({
    required this.paper,
    required this.paperShade,
    required this.paperDeep,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.green,
    required this.greenInk,
    required this.rust,
    required this.rustLight,
    required this.sand,
    required this.hair,
  });

  final Color paper;
  final Color paperShade;
  final Color paperDeep;
  final Color ink;
  final Color inkSoft;
  final Color muted;
  final Color green;
  final Color greenInk;
  final Color rust;
  final Color rustLight;
  final Color sand;
  final Color hair;
}

/// Bundled fonts (assets/fonts, see pubspec.yaml).
class PFont {
  static const display = 'Tajawal';
  static const numbers = 'BebasNeue';
}

/// One hard shadow, zero blur — the printed-sheet look.
BoxShadow get kHardShadow => BoxShadow(color: P.ink, offset: const Offset(0, 5), blurRadius: 0);
BoxShadow get kHardShadowSm => BoxShadow(color: P.ink, offset: const Offset(0, 3), blurRadius: 0);

Border kEdge({double width = 2, Color? color}) =>
    Border.all(color: color ?? P.ink, width: width);

/// Paper card: cream fill, 2px ink border, hard shadow, small radius.
BoxDecoration paperCard({
  Color? fill,
  double radius = 5,
  bool shadow = true,
  Color? border,
  double width = 2,
}) =>
    BoxDecoration(
      color: fill ?? P.paper,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border ?? P.ink, width: width),
      boxShadow: shadow ? [kHardShadow] : null,
    );

// ---------------------------------------------------------------- typography

TextStyle pTitle(double size, {Color? color, double height = 1.15}) =>
    TextStyle(
      fontFamily: PFont.display,
      fontSize: size,
      height: height,
      fontWeight: FontWeight.w900,
      color: color ?? P.ink,
      letterSpacing: 0,
    );

TextStyle pBody(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w500,
  double height = 1.5,
}) =>
    TextStyle(
      fontFamily: PFont.display,
      fontSize: size,
      height: height,
      fontWeight: weight,
      color: color ?? P.ink,
    );

TextStyle pLabel(double size, {Color? color, double spacing = 0.4}) =>
    TextStyle(
      fontFamily: PFont.display,
      fontSize: size,
      height: 1.2,
      fontWeight: FontWeight.w700,
      color: color ?? P.muted,
      letterSpacing: spacing,
    );

/// Scoreboard numerals (Bebas Neue) — digits only.
TextStyle pNum(double size, {Color? color, double spacing = 0.5}) =>
    TextStyle(
      fontFamily: PFont.numbers,
      fontSize: size,
      height: 1.0,
      color: color ?? P.ink,
      letterSpacing: spacing,
    );

// ------------------------------------------------------------- batch memory

/// One colour per class batch, all inside the same earthy family.
const batchColors = <String, Color>{
  'B29': Color(0xFF1D4630),
  'B30': Color(0xFFBF5520),
  'B31': Color(0xFFC0973C),
  'B32': Color(0xFF6B4A2E),
  'B33': Color(0xFF3D5C55),
  'B34': Color(0xFF8E3B2C),
  'B35': Color(0xFF77733A),
};

Color batchColor(String short) {
  final key = short.trim().toUpperCase();
  if (batchColors.containsKey(key)) return batchColors[key]!;
  // stable fallback for any other batch/team code
  final hash = key.isEmpty ? 0 : key.codeUnits.reduce((a, b) => a + b * 31);
  final keys = batchColors.keys.toList();
  return batchColors[keys[hash.abs() % keys.length]]!;
}

String batchLabel(String short) {
  final s = short.trim();
  if (s.isEmpty) return '—';
  if (s.toUpperCase().startsWith('B')) return 'دفعة ${s.substring(1)}';
  return s;
}

// ---------------------------------------------------------------- greetings

String kamsaGreeting(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'لسه صاحي يا دكتور؟';
  if (h < 12) return 'صباح الخير يا دكتور';
  if (h < 17) return 'نهارك سعيد';
  if (h < 21) return 'مساء الخير يا دكتور';
  return 'سهرة مذاكرة؟';
}

// ---------------------------------------------------------------- paper grain

/// Static paper fibre/speckle texture. Cheap: painted once, never repainted.
class PaperGrain extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  PaperGrain({super.key, this.opacity = 0.55});

  final double opacity;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _GrainPainter(opacity: opacity),
        size: Size.infinite,
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter({required this.opacity});
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(1931);
    final speck = Paint()..style = PaintingStyle.fill;
    final fibres = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    final count = (size.width * size.height / 900).clamp(160, 900).toInt();
    for (var i = 0; i < count; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final dark = rnd.nextBool();
      final a = (0.03 + rnd.nextDouble() * 0.09) * opacity;
      speck.color = (dark ? P.ink : Colors.white).withValues(alpha: a);
      canvas.drawCircle(Offset(x, y), 0.4 + rnd.nextDouble() * 0.9, speck);
    }
    for (var i = 0; i < 26; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final len = 4 + rnd.nextDouble() * 14;
      fibres.color = P.ink.withValues(alpha: 0.05 * opacity);
      canvas.drawLine(Offset(x, y), Offset(x + len, y + rnd.nextDouble() * 2), fibres);
    }
  }

  @override
  bool shouldRepaint(covariant _GrainPainter old) => old.opacity != opacity;
}

/// Cream sheet with grain — wrap every paper screen in this.
class PaperBackground extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  PaperBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: P.paper,
      child: Stack(
        children: [
          Positioned.fill(child: PaperGrain()),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- dashed rules

/// Hand-ruled dashed line (horizontal or vertical).
class DashedLine extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  DashedLine({
    super.key,
    this.vertical = false,
    this.color,
    this.thickness = 1.6,
    this.dash = 4,
    this.gap = 4,
  });

  final bool vertical;
  final Color? color;
  final double thickness;
  final double dash;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: vertical ? double.infinity : thickness,
      width: vertical ? thickness : double.infinity,
      child: CustomPaint(
        painter: _DashPainter(
          vertical: vertical,
          color: color ?? P.hair,
          thickness: thickness,
          dash: dash,
          gap: gap,
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter({
    required this.vertical,
    required this.color,
    required this.thickness,
    required this.dash,
    required this.gap,
  });

  final bool vertical;
  final Color? color;
  final double thickness;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color ?? P.hair
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    final len = vertical ? size.height : size.width;
    var pos = 0.0;
    while (pos < len) {
      final end = math.min(pos + dash, len);
      if (vertical) {
        canvas.drawLine(Offset(size.width / 2, pos), Offset(size.width / 2, end), paint);
      } else {
        canvas.drawLine(Offset(pos, size.height / 2), Offset(end, size.height / 2), paint);
      }
      pos += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) =>
      old.color != color || old.dash != dash || old.gap != gap || old.vertical != vertical;
}

// ------------------------------------------------------------- painted icons

enum PIconType {
  home,
  shirt,
  transfer,
  calendar,
  podium,
  bell,
  whistle,
  trophy,
  ball,
  star,
  alert,
  clock,
  pin,
  arrowLeft,
  arrowRight,
}

/// Hand-drawn line icon set — one stroke weight, no fills, no libraries.
class PIcon extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  PIcon(this.type, {super.key, this.size = 22, this.color, this.stroke = 1.9});

  final PIconType type;
  final double size;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _PIconPainter(type: type, color: color ?? P.ink, stroke: stroke),
      ),
    );
  }
}

class _PIconPainter extends CustomPainter {
  _PIconPainter({required this.type, required this.color, required this.stroke});

  final PIconType type;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (type) {
      case PIconType.home:
        canvas.drawPath(
          Path()
            ..moveTo(3.5, 11.2)
            ..lineTo(12, 3.8)
            ..lineTo(20.5, 11.2)
            ..moveTo(6, 10.2)
            ..lineTo(6, 20.2)
            ..lineTo(18, 20.2)
            ..lineTo(18, 10.2)
            ..moveTo(10, 20.2)
            ..lineTo(10, 15)
            ..lineTo(14, 15)
            ..lineTo(14, 20.2),
          paint,
        );
      case PIconType.shirt:
        canvas.drawPath(
          Path()
            ..moveTo(9, 3.6)
            ..lineTo(10.8, 5.6)
            ..lineTo(13.2, 5.6)
            ..lineTo(15, 3.6)
            ..lineTo(20, 6.2)
            ..lineTo(18, 10.6)
            ..lineTo(15.5, 9.6)
            ..lineTo(15.5, 20.4)
            ..lineTo(8.5, 20.4)
            ..lineTo(8.5, 9.6)
            ..lineTo(6, 10.6)
            ..lineTo(4, 6.2)
            ..close(),
          paint,
        );
      case PIconType.transfer:
        canvas.drawPath(
          Path()
            ..moveTo(3.5, 8.6)
            ..lineTo(19, 8.6)
            ..moveTo(15.5, 5.2)
            ..lineTo(19, 8.6)
            ..lineTo(15.5, 12)
            ..moveTo(20.5, 15.4)
            ..lineTo(5, 15.4)
            ..moveTo(8.5, 12)
            ..lineTo(5, 15.4)
            ..lineTo(8.5, 18.8),
          paint,
        );
      case PIconType.calendar:
        canvas.drawPath(
          Path()
            ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(3.6, 5.8, 16.8, 14.6),
              const Radius.circular(2),
            ))
            ..moveTo(3.6, 10.4)
            ..lineTo(20.4, 10.4)
            ..moveTo(8.2, 3.4)
            ..lineTo(8.2, 7.2)
            ..moveTo(15.8, 3.4)
            ..lineTo(15.8, 7.2),
          paint,
        );
      case PIconType.podium:
        canvas.drawPath(
          Path()
            ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(9.2, 6.6, 5.6, 13.6),
              const Radius.circular(1),
            ))
            ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(3.4, 11.6, 5.2, 8.6),
              const Radius.circular(1),
            ))
            ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(15.4, 9.6, 5.2, 10.6),
              const Radius.circular(1),
            )),
          paint,
        );
      case PIconType.bell:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.4)
            ..cubicTo(8.4, 3.4, 7, 6.1, 7, 9.6)
            ..lineTo(7, 13.1)
            ..lineTo(4.6, 16.6)
            ..lineTo(19.4, 16.6)
            ..lineTo(17, 13.1)
            ..lineTo(17, 9.6)
            ..cubicTo(17, 6.1, 15.6, 3.4, 12, 3.4)
            ..close()
            ..moveTo(10, 19)
            ..quadraticBezierTo(12, 21.2, 14, 19),
          paint,
        );
      case PIconType.whistle:
        canvas.drawPath(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(10, 14.4), radius: 4.9))
            ..moveTo(14.4, 11.6)
            ..lineTo(20.6, 8.4)
            ..lineTo(21.4, 9.8)
            ..addOval(Rect.fromCircle(center: const Offset(10, 14.4), radius: 1.6)),
          paint,
        );
      case PIconType.trophy:
        canvas.drawPath(
          Path()
            ..moveTo(7, 3.6)
            ..lineTo(17, 3.6)
            ..lineTo(17, 8)
            ..arcToPoint(const Offset(7, 8), radius: const Radius.circular(5), clockwise: false)
            ..moveTo(7, 3.6)
            ..lineTo(7, 8)
            ..moveTo(12, 8)
            ..lineTo(12, 15.2)
            ..moveTo(8.6, 19.6)
            ..lineTo(15.4, 19.6)
            ..moveTo(12, 15.2)
            ..lineTo(12, 19.6)
            ..moveTo(5.6, 5.4)
            ..arcToPoint(const Offset(5.6, 9), radius: const Radius.circular(2.6), clockwise: true)
            ..moveTo(18.4, 5.4)
            ..arcToPoint(const Offset(18.4, 9), radius: const Radius.circular(2.6), clockwise: false),
          paint,
        );
      case PIconType.ball:
        final center = const Offset(12, 12);
        canvas.drawCircle(center, 8.6, paint);
        final pent = <Offset>[];
        for (var i = 0; i < 5; i++) {
          final a = -math.pi / 2 + i * 2 * math.pi / 5;
          pent.add(center + Offset(math.cos(a), math.sin(a)) * 3.4);
        }
        final path = Path()..addPolygon(pent, true);
        for (final p in pent) {
          final dir = (p - center) / (p - center).distance;
          path.addPolygon([p, center + dir * 8.3], false);
        }
        canvas.drawPath(path, paint);
      case PIconType.star:
        final pts = <Offset>[];
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final r = i.isEven ? 8.6 : 3.9;
          pts.add(const Offset(12, 12) + Offset(math.cos(a), math.sin(a)) * r);
        }
        canvas.drawPath(Path()..addPolygon(pts, true), paint);
      case PIconType.alert:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.8)
            ..lineTo(21, 19.6)
            ..lineTo(3, 19.6)
            ..close()
            ..moveTo(12, 9)
            ..lineTo(12, 14.2)
            ..moveTo(12, 16.8)
            ..lineTo(12, 17.2),
          paint,
        );
      case PIconType.clock:
        canvas.drawPath(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 8.6))
            ..moveTo(12, 7)
            ..lineTo(12, 12.2)
            ..lineTo(15.4, 14.2),
          paint,
        );
      case PIconType.arrowLeft:
        canvas.drawPath(
          Path()
            ..moveTo(19, 12)
            ..lineTo(6, 12)
            ..moveTo(12, 5)
            ..lineTo(5, 12)
            ..lineTo(12, 19),
          paint,
        );
      case PIconType.arrowRight:
        canvas.drawPath(
          Path()
            ..moveTo(5, 12)
            ..lineTo(18, 12)
            ..moveTo(12, 5)
            ..lineTo(19, 12)
            ..lineTo(12, 19),
          paint,
        );
      case PIconType.pin:
        canvas.drawPath(
          Path()
            ..moveTo(12, 3.6)
            ..cubicTo(7.6, 3.6, 6, 7.4, 8.2, 10.6)
            ..lineTo(12, 20.4)
            ..lineTo(15.8, 10.6)
            ..cubicTo(18, 7.4, 16.4, 3.6, 12, 3.6)
            ..close()
            ..addOval(Rect.fromCircle(center: const Offset(12, 8.6), radius: 1.6)),
          paint,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PIconPainter old) =>
      old.type != type || old.color != color || old.stroke != stroke;
}

// ------------------------------------------------------------ press feedback

/// Button that physically sinks into the paper on touch: 2px slide + shadow
/// collapse. No ripple, no glow.
class Pressable extends StatefulWidget {
  // ignore: prefer_const_constructors_in_immutables
  Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.radius = 5,
    this.slide = 3,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final double slide;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final shift = _down ? widget.slide : 0.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, shift, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: [
            BoxShadow(
              color: P.ink,
              offset: Offset(0, widget.slide - shift),
              blurRadius: 0,
            ),
          ],
        ),
        child: widget.child,
      ),
    );
  }
}

/// Small rubber stamp (rotated label chip).
class Stamp extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  Stamp({
    super.key,
    required this.label,
    this.color,
    this.fill,
    this.angle = -0.04,
    this.fontSize = 10,
  });

  final String label;
  final Color? color;
  final Color? fill;
  final double angle;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: fill ?? P.paper,
          border: Border.all(color: color ?? P.ink, width: 1.6),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Text(label, style: pLabel(fontSize, color: color ?? P.ink, spacing: 0.6)),
      ),
    );
  }
}
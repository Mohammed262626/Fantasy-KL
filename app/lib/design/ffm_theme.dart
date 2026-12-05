// FFM design language — shared by the squad builder, transfers, standings
// and fixtures.
//
// Borrowed from Fantasy Football Manager Pro: near-black "plates" that carry
// the name, a price band underneath, and a thin status bar at the very bottom.
// The palette is intentionally fixed (not theme tokens) because these plates
// always sit on the painted pitch or on a dark panel — the paper "ink" colour
// flips to cream in the night theme and would vanish there.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class Ffm {
  // ---------------------------------------------------------------- surfaces
  static const plate = Color(0xE6141414);
  static const band = Color(0xE62A2A2A);
  static const panel = Color(0xF21A1A1A);
  static const panelSoft = Color(0xFF232323);
  static const scrim = Color(0xCC0E0E0E);

  // ------------------------------------------------------------------- text
  static const white = Color(0xFFF6F1E7);
  static const dim = Color(0xB3F6F1E7);
  static const faint = Color(0x66F6F1E7);

  // ----------------------------------------------------------------- status
  static const live = Color(0xFF3FBF6A);
  static const injured = Color(0xFFE05A47);
  static const suspended = Color(0xFFE0B755);
  static const idle = Color(0x33000000);

  // ---------------------------------------------------------------- accents
  static const gold = Color(0xFFE0B755);
  static const rust = Color(0xFFBF5520);
  static const green = Color(0xFF3FBF6A);
  static const red = Color(0xFFE05A47);
  static const amber = Color(0xFFE0B755);
  static const blue = Color(0xFF6BA8C8);

  // ------------------------------------------------------------- kit colours
  static const kitPalette = [
    Color(0xFF1D4630),
    Color(0xFFBF5520),
    Color(0xFFC0973C),
    Color(0xFF6B4A2E),
    Color(0xFF3D5C55),
    Color(0xFF8E3B2C),
    Color(0xFF77733A),
  ];

  /// Stable shirt colour for a team / batch short code.
  static Color kit(String short) {
    final s = short.trim();
    if (s.isEmpty) return const Color(0xFF3D5C55);
    final m = RegExp(r'(\d+)').firstMatch(s);
    if (m != null) {
      return kitPalette[int.parse(m.group(1)!) % kitPalette.length];
    }
    final hash = s.codeUnits.fold<int>(0, (a, b) => a + b * 31);
    return kitPalette[hash.abs() % kitPalette.length];
  }

  /// Status colour used by the thin bottom bar.
  static Color statusColor(String status) => switch (status) {
        'available' => live,
        'injured' => injured,
        'suspended' => suspended,
        'postponed' => injured,
        'played' => live,
        'scheduled' => gold,
        _ => const Color(0xFF8A8A8A),
      };

  // ------------------------------------------------------------- text styles
  static TextStyle title(double size, {Color color = white, double height = 1.15}) =>
      GoogleFonts.spaceGrotesk(
        fontSize: size,
        height: height,
        fontWeight: FontWeight.w700,
        color: color,
      );

  static TextStyle label(double size, {Color color = dim, double spacing = 0.3}) =>
      TextStyle(
        fontSize: size,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: spacing,
      );

  /// Digits only: prices, points, minutes.
  static TextStyle num(double size, {Color color = white, FontWeight weight = FontWeight.w700}) =>
      GoogleFonts.jetBrainsMono(
        fontSize: size,
        height: 1.05,
        fontWeight: weight,
        color: color,
      );

  // ---------------------------------------------------------------- surfaces
  static BoxDecoration plateCard({
    Color color = panel,
    BorderRadius? radius,
    Color border = const Color(0x33F6F1E7),
    double width = 1.2,
  }) =>
      BoxDecoration(
        color: color,
        borderRadius: radius ?? BorderRadius.circular(8),
        border: Border.all(color: border, width: width),
      );

  static BoxDecoration get bandTop => const BoxDecoration(
        color: band,
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      );
}

/// Height of the thin status bar under every FFM plate.
const double kFfmBarHeight = 3;
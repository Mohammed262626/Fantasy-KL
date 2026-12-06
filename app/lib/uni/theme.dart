// University Fantasy League — dark theme + design tokens.
//
// A fresh, dark-first identity for the university league app: near-black
// surfaces, a deep green pitch, and a lime accent for actions. Kept separate
// from the paper "Kamsa" theme so the released app stays untouched.

import 'package:flutter/material.dart';

class Uni {
  // surfaces
  static const bg = Color(0xFF080C0A);
  static const surface = Color(0xFF111713);
  static const surface2 = Color(0xFF18211C);
  static const surface3 = Color(0xFF202C25);
  static const line = Color(0xFF2A3A31);

  // pitch
  static const pitch1 = Color(0xFF14532D);
  static const pitch2 = Color(0xFF17663A);
  static const pitchLine = Color(0x66FFFFFF);

  // accents
  static const lime = Color(0xFFB9F227);
  static const green = Color(0xFF34D399);
  static const gold = Color(0xFFE7C65B);
  static const red = Color(0xFFF87171);
  static const amber = Color(0xFFFBBF24);
  static const blue = Color(0xFF60A5FA);

  // text
  static const text = Color(0xFFF3F7F4);
  static const dim = Color(0xFF93A79C);
  static const faint = Color(0xFF5E7268);

  static TextStyle title(double size,
          {Color color = text, FontWeight weight = FontWeight.w700}) =>
      TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.15,
      );

  static TextStyle body(double size,
          {Color color = text, FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.45,
      );

  static TextStyle num(double size,
          {Color color = text, FontWeight weight = FontWeight.w700}) =>
      TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.05,
      );

  static BoxDecoration card({
    Color color = surface,
    BorderRadius? radius,
    Color border = line,
    double width = 1,
  }) =>
      BoxDecoration(
        color: color,
        borderRadius: radius ?? BorderRadius.circular(14),
        border: Border.all(color: border, width: width),
      );

  static const navBarHeight = 66.0;
}

ThemeData buildUniTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: Uni.bg,
    colorScheme: const ColorScheme.dark(
      primary: Uni.lime,
      onPrimary: Color(0xFF10170D),
      secondary: Uni.green,
      onSecondary: Color(0xFF06120C),
      surface: Uni.surface,
      onSurface: Uni.text,
      error: Uni.red,
      outline: Uni.line,
    ),
    fontFamily: 'SpaceGrotesk',
    splashFactory: InkSparkle.splashFactory,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: Uni.text,
      displayColor: Uni.text,
      fontFamily: 'SpaceGrotesk',
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Uni.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      foregroundColor: Uni.text,
      titleTextStyle: Uni.title(18),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Uni.surface2,
      hintStyle: Uni.body(13.5, color: Uni.faint),
      labelStyle: Uni.body(13, color: Uni.dim),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Uni.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Uni.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Uni.lime, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Uni.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Uni.red, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Uni.lime,
        foregroundColor: const Color(0xFF10170D),
        textStyle: Uni.title(14),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Uni.green,
        textStyle: Uni.body(13, weight: FontWeight.w600),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Uni.line, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Uni.surface3,
      contentTextStyle: Uni.body(13),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
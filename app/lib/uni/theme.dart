// University Fantasy League — design tokens + themes.
//
// One source of truth for the app's look, matching the KaMSA design system:
// a light palette (sage/cream + deep-green accent) and a dark palette
// (near-black + lime accent). Colours are exposed through static getters on
// [Uni] so existing call sites keep working; the active palette follows
// [Uni.brightness], which [UniApp] keeps in sync with the chosen theme mode.
//
// A fresh identity for the university league app. Kept separate from the
// paper "Kamsa" theme so the released app stays untouched.

import 'package:flutter/material.dart';

class Uni {
  /// Active brightness. Set by [buildUniTheme]; read by the colour getters.
  static Brightness brightness = Brightness.dark;

  static bool get isDark => brightness == Brightness.dark;

  // ---------- surfaces -----------------------------------------------------
  // Light mode raises cards *above* the page (white on a soft sage page) so
  // every panel, chip and input keeps a clear edge; dark mode keeps the
  // progressively lighter near-black ramp.
  static Color get bg =>
      isDark ? const Color(0xFF0A0F0D) : const Color(0xFFF2F5EC);
  static Color get surface =>
      isDark ? const Color(0xFF17221C) : const Color(0xFFFFFFFF);
  static Color get surface2 =>
      isDark ? const Color(0xFF1E2B23) : const Color(0xFFEDF1E4);
  static Color get surface3 =>
      isDark ? const Color(0xFF26352C) : const Color(0xFFE1E8D5);
  static Color get line => text.withValues(alpha: isDark ? 0.16 : 0.14);

  // ---------- accent -------------------------------------------------------
  static Color get accent =>
      isDark ? const Color(0xFFB8F52A) : const Color(0xFF2D5A00);
  static Color get onAccent =>
      isDark ? const Color(0xFF0A0F0D) : const Color(0xFFFFFFFF);

  /// Back-compat alias for [accent] used across the screens.
  static Color get lime => accent;

  // ---------- text ---------------------------------------------------------
  static Color get text =>
      isDark ? const Color(0xFFEEF3EA) : const Color(0xFF10170F);
  static Color get dim => text.withValues(alpha: 0.62);
  static Color get faint => text.withValues(alpha: 0.42);

  // ---------- status -------------------------------------------------------
  static Color get warn =>
      isDark ? const Color(0xFFFF8A80) : const Color(0xFFB42318);
  static Color get warnDot => const Color(0xFFD92D20);
  static Color get green =>
      isDark ? const Color(0xFF34D399) : const Color(0xFF1F7A4D);
  static Color get gold =>
      isDark ? const Color(0xFFE7C65B) : const Color(0xFF8A6D00);
  static Color get red =>
      isDark ? const Color(0xFFF87171) : const Color(0xFFB42318);
  static Color get amber =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFF9A6700);
  static Color get blue =>
      isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);

  // ---------- pitch --------------------------------------------------------
  // Neutral in dark mode (stripes drawn in code). Light mode tints the pitch
  // with sage so the white/yellow match kits still read against it.
  static Color get pitch1 => isDark ? surface : const Color(0xFFCFDCBC);
  static Color get pitch2 => isDark ? surface2 : const Color(0xFFC2D2AA);
  static Color get pitchLine => line;

  // ---------- batch kits (Ligue 1 inspired) --------------------------------
  static const kit30Body = Color(0xFFF5C400);
  static const kit30Sleeve = Color(0xFFD1001F);
  static const kit30Text = Color(0xFF1A1405);
  static const kit33Body = Color(0xFFFFFFFF);
  static const kit33Sleeve = Color(0xFF2FB4E9);
  static const kit33Text = Color(0xFF0B4F7A);
  static const kit34Body = Color(0xFFE30613);
  static const kit34Sleeve = Color(0xFFFFFFFF);
  static const kit34Text = Color(0xFFFFFFFF);
  static const kit35Body = Color(0xFF0A2A66);
  static const kit35Sleeve = Color(0xFFD0021B);
  static const kit35Text = Color(0xFFFFFFFF);

  /// (body, sleeve, number) colours for a batch number.
  static (Color, Color, Color) kit(int batch) => switch (batch) {
        30 => (kit30Body, kit30Sleeve, kit30Text),
        33 => (kit33Body, kit33Sleeve, kit33Text),
        34 => (kit34Body, kit34Sleeve, kit34Text),
        35 => (kit35Body, kit35Sleeve, kit35Text),
        _ => (surface2, surface3, text),
      };

  // ---------- type ---------------------------------------------------------
  static const _family = 'Cairo';

  static TextStyle title(double size,
          {Color? color, FontWeight weight = FontWeight.w800}) =>
      TextStyle(
        fontFamily: _family,
        fontSize: size,
        fontWeight: weight,
        color: color ?? text,
        height: 1.15,
      );

  static TextStyle body(double size,
          {Color? color, FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: _family,
        fontSize: size,
        fontWeight: weight,
        color: color ?? text,
        height: 1.45,
      );

  static TextStyle num(double size,
          {Color? color, FontWeight weight = FontWeight.w800}) =>
      TextStyle(
        fontFamily: _family,
        fontSize: size,
        fontWeight: weight,
        color: color ?? text,
        height: 1.05,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  // ---------- shapes -------------------------------------------------------
  static const rCard = 16.0;
  static const rCardSm = 14.0;
  static const rPitch = 22.0;
  static const rBtn = 18.0;
  static const rSheet = 26.0;

  static BoxDecoration card({
    Color? color,
    BorderRadius? radius,
    Color? border,
    double width = 1,
  }) =>
      BoxDecoration(
        color: color ?? surface,
        borderRadius: radius ?? BorderRadius.circular(rCard),
        border: Border.all(color: border ?? line, width: width),
      );

  /// Shadow reserved for floating elements (bottom bar, sheets).
  static List<BoxShadow> get floatShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.18),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  /// Motion helper: the same duration, or zero when the platform asks for
  /// reduced motion (accessibility). Use for every Animated* widget.
  static bool get reduceMotion => WidgetsBinding
      .instance.platformDispatcher.accessibilityFeatures.disableAnimations;

  static Duration motion(BuildContext context, [int ms = 220]) =>
      (MediaQuery.maybeOf(context)?.disableAnimations ?? reduceMotion)
          ? Duration.zero
          : Duration(milliseconds: ms);

  static const navBarHeight = 66.0;
}

ThemeData buildUniTheme([Brightness brightness = Brightness.dark]) {
  Uni.brightness = brightness;
  final dark = brightness == Brightness.dark;

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: Uni.bg,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: Uni.accent,
      onPrimary: Uni.onAccent,
      secondary: Uni.green,
      onSecondary: Uni.onAccent,
      error: Uni.warn,
      onError: dark ? const Color(0xFF2B0A08) : Colors.white,
      surface: Uni.surface,
      onSurface: Uni.text,
      surfaceContainerHighest: Uni.surface2,
      outline: Uni.line,
    ),
    fontFamily: 'Cairo',
    splashFactory: InkSparkle.splashFactory,
    focusColor: Uni.accent.withValues(alpha: 0.22),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: Uni.text,
      displayColor: Uni.text,
      fontFamily: 'Cairo',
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
        borderRadius: BorderRadius.circular(Uni.rCardSm),
        borderSide: BorderSide(color: Uni.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Uni.rCardSm),
        borderSide: BorderSide(color: Uni.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Uni.rCardSm),
        borderSide: BorderSide(color: Uni.accent, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Uni.rCardSm),
        borderSide: BorderSide(color: Uni.warn),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Uni.rCardSm),
        borderSide: BorderSide(color: Uni.warn, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Uni.accent,
        foregroundColor: Uni.onAccent,
        textStyle: Uni.title(14),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Uni.rBtn)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Uni.accent,
        textStyle: Uni.body(13, weight: FontWeight.w700),
      ),
    ),
    dividerTheme: DividerThemeData(color: Uni.line, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Uni.surface3,
      contentTextStyle: Uni.body(13),
      behavior: SnackBarBehavior.floating,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(Uni.rCardSm)),
    ),
  );
}

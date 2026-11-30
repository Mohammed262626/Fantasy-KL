import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'paper_theme.dart';

/// KaMSA Fantasy League — shared tokens.
///
/// «ورق كسلا»: cream paper by day, warm night sheet after dark. Every value
/// delegates to [P], which resolves the active brightness, so the older
/// screens follow the theme without touching their call sites.
class K {
  // surfaces
  static Color get canvas => P.paper;
  static Color get navy => P.paperShade;
  static Color get surface => P.paper;
  static Color get row => P.paperShade;
  static Color get rowAlt => P.paperDeep;
  // accents
  static Color get cyan => P.green;
  static Color get primary => P.greenInk;
  static Color get sky => P.greenInk;
  static Color get text => P.ink;
  static Color get textDim => P.muted;
  // status
  static Color get red => P.isDark ? const Color(0xFFD98070) : const Color(0xFF8E3B2C);
  static Color get amber => P.rust;
  static Color get green => P.green;
  // lines
  static Color get outline => P.ink;
  static Color get divider => P.ink.withValues(alpha: 0.14);
  // shared header / panels
  static Color get header => P.paper;
  static Color get lineDark => P.ink;
  static Color get panel => P.paperShade;
  static Color get badgeBg => P.paperDeep;
  static Color get grass1 => P.isDark ? const Color(0xFF2E4A38) : const Color(0xFF35704B);
  static Color get grass2 => P.isDark ? const Color(0xFF24392C) : const Color(0xFF2A5C3C);
  static Color get gold => P.sand;
  static Color get homeTop => P.paper;
  static Color get emerald => P.green;
}

class KRadius {
  static const sm = BorderRadius.all(Radius.circular(4));
  static const lg = BorderRadius.all(Radius.circular(6));
  static const xl = BorderRadius.all(Radius.circular(8));
}

/// Hard offset shadow — the printed-sheet look (no blur).
BoxShadow get kShadow => BoxShadow(color: P.ink, offset: const Offset(0, 4), blurRadius: 0);

/// Card look used everywhere: paper fill, 1.6px ink border, small radius.
BoxDecoration kCard({Color? color, BorderRadius? radius, bool shadow = false}) => BoxDecoration(
      color: color ?? K.navy,
      borderRadius: radius ?? KRadius.lg,
      border: Border.all(color: K.outline, width: 1.6),
      boxShadow: shadow ? [kShadow] : null,
    );

/// Builds the theme for [brightness] and points the shared palette at it.
ThemeData buildKamsaTheme([Brightness brightness = Brightness.light]) {
  P.apply(brightness);
  final dark = brightness == Brightness.dark;
  final text = GoogleFonts.tajawalTextTheme().apply(
    bodyColor: P.ink,
    displayColor: P.ink,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: P.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: P.green,
      brightness: brightness,
    ).copyWith(
      primary: P.green,
      onPrimary: P.paper,
      secondary: P.rust,
      onSecondary: P.paper,
      surface: P.paper,
      onSurface: P.ink,
      onSurfaceVariant: P.muted,
      error: K.red,
      outline: P.ink,
    ),
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: P.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: P.ink,
      shape: Border(bottom: BorderSide(color: P.ink, width: 2)),
      titleTextStyle: text.headlineSmall?.copyWith(color: P.ink, fontWeight: FontWeight.w900),
    ),
    cardTheme: CardThemeData(
      color: P.paperShade,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: KRadius.lg,
      ).copyWith(side: BorderSide(color: P.ink, width: 1.6)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: P.green,
        foregroundColor: P.paper,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: P.ink,
        side: BorderSide(color: P.ink, width: 1.6),
        shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: P.paperShade,
      selectedColor: P.green,
      labelStyle: TextStyle(color: P.ink, fontSize: 12),
      side: BorderSide(color: P.ink, width: 1.4),
      shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: P.paperShade,
      hintStyle: TextStyle(color: P.muted),
      border: OutlineInputBorder(
        borderRadius: KRadius.sm,
        borderSide: BorderSide(color: P.ink, width: 1.6),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: KRadius.sm,
        borderSide: BorderSide(color: P.ink, width: 1.6),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: KRadius.sm,
        borderSide: BorderSide(color: P.green, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: P.paper,
      indicatorColor: P.paperDeep,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(color: states.contains(WidgetState.selected) ? P.green : P.muted);
      }),
      labelTextStyle: WidgetStatePropertyAll(
        text.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: P.ink),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: P.paper,
      modalBackgroundColor: P.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: P.ink,
      contentTextStyle: TextStyle(color: P.paper),
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
    ),
    dividerTheme: DividerThemeData(color: P.ink.withValues(alpha: 0.14), thickness: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: P.green),
    // dark mode keeps the printed feel: no elevation tinting
    splashFactory: dark ? InkSparkle.splashFactory : InkRipple.splashFactory,
  );
}

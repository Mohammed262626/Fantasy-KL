import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// KaMSA Fantasy League — "blue concept" tokens
/// Extracted from the Stitch design system (KaMSA FPL Pitch).
class K {
  // surfaces
  static const canvas = Color(0xFF04132b);
  static const navy = Color(0xFF0c1c38);
  static const surface = Color(0xFF111f38);
  static const row = Color(0xFF0d1b33);
  static const rowAlt = Color(0xFF112240);
  // accents
  static const cyan = Color(0xFF00bcd4);
  static const primary = Color(0xFF44d8f1);
  static const sky = Color(0xFF38bdf8);
  static const text = Color(0xFFd7e2ff);
  static const textDim = Color(0xFF94a8c8);
  // status
  static const red = Color(0xFFf43f5e);
  static const amber = Color(0xFFffb95f);
  static const green = Color(0xFF22c55e);
  // lines
  static const outline = Color(0xFF27354e);
  static const divider = Color(0x14ffffff); // 8% white
  // Stitch header / pitch palette
  static const header = Color(0xFF0b1a33);
  static const lineDark = Color(0xFF1a3666);
  static const panel = Color(0xFF071731);
  static const badgeBg = Color(0xFF0f2347);
  static const grass1 = Color(0xFF1e7e2e);
  static const grass2 = Color(0xFF186926);
  static const gold = Color(0xFFf59e0b);
  // 14-home dashboard
  static const homeTop = Color(0xFF061833);
  static const emerald = Color(0xFF10b981);
}

class KRadius {
  static const sm = BorderRadius.all(Radius.circular(8));
  static const lg = BorderRadius.all(Radius.circular(12));
  static const xl = BorderRadius.all(Radius.circular(16));
}

/// Card look used everywhere (1px white 8% border, navy fill).
BoxDecoration kCard({Color? color, BorderRadius? radius}) => BoxDecoration(
      color: color ?? K.navy,
      borderRadius: radius ?? KRadius.lg,
      border: Border.all(color: K.divider),
    );

ThemeData buildKamsaTheme() {
  final headline = GoogleFonts.spaceGroteskTextTheme();
  final body = GoogleFonts.cairoTextTheme();

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: K.canvas,
    colorScheme: ColorScheme.dark(
      primary: K.cyan,
      onPrimary: K.canvas,
      secondary: K.sky,
      onSecondary: K.canvas,
      surface: K.surface,
      onSurface: K.text,
      onSurfaceVariant: K.textDim,
      error: K.red,
      outline: K.outline,
    ),
    textTheme: body.apply(
      bodyColor: K.text,
      displayColor: K.text,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: K.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: K.text,
      titleTextStyle: headline.headlineSmall?.copyWith(
        color: K.text,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.01,
      ),
    ),
    cardTheme: const CardThemeData(
      color: K.navy,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: KRadius.lg,
        side: BorderSide(color: K.divider),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: K.cyan,
        foregroundColor: K.canvas,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: K.text,
        side: const BorderSide(color: K.outline),
        shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: K.row,
      selectedColor: K.cyan,
      labelStyle: const TextStyle(color: K.text, fontSize: 12),
      side: const BorderSide(color: K.outline),
      shape: const RoundedRectangleBorder(borderRadius: KRadius.sm),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: K.row,
      hintStyle: const TextStyle(color: K.textDim),
      border: OutlineInputBorder(
        borderRadius: KRadius.sm,
        borderSide: const BorderSide(color: K.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: KRadius.sm,
        borderSide: const BorderSide(color: K.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: KRadius.sm,
        borderSide: const BorderSide(color: K.cyan, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: K.navy,
      indicatorColor: K.cyan.withValues(alpha: 0.18),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(
          color: states.contains(WidgetState.selected) ? K.cyan : K.textDim,
        );
      }),
      labelTextStyle: WidgetStatePropertyAll(body.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: K.surface,
      modalBackgroundColor: K.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      showDragHandle: true,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: K.surface,
      contentTextStyle: TextStyle(color: K.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: KRadius.sm),
    ),
    dividerTheme: const DividerThemeData(color: K.divider, thickness: 1),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'palette.dart';

class AppTheme {
  static ThemeData of(AppThemeChoice choice) {
    final p = Palette.of(choice);
    final dark = choice == AppThemeChoice.dark;
    final brightness = dark ? Brightness.dark : Brightness.light;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      textTheme: _inter(ThemeData(brightness: brightness).textTheme),
      colorScheme: ColorScheme.fromSeed(
        seedColor: p.green,
        brightness: brightness,
        primary: p.green,
        surface: p.surface,
      ),
      scaffoldBackgroundColor: p.surface,
      splashFactory: InkRipple.splashFactory,
      extensions: [p],
    );
  }

  // GoogleFonts.interTextTheme cannot be used here: it expects the TextTheme
  // from flutter/material, which is a different type from material_ui's.
  static TextTheme _inter(TextTheme t) {
    TextStyle? f(TextStyle? style) => GoogleFonts.inter(textStyle: style);
    return t.copyWith(
      displayLarge: f(t.displayLarge),
      displayMedium: f(t.displayMedium),
      displaySmall: f(t.displaySmall),
      headlineLarge: f(t.headlineLarge),
      headlineMedium: f(t.headlineMedium),
      headlineSmall: f(t.headlineSmall),
      titleLarge: f(t.titleLarge),
      titleMedium: f(t.titleMedium),
      titleSmall: f(t.titleSmall),
      bodyLarge: f(t.bodyLarge),
      bodyMedium: f(t.bodyMedium),
      bodySmall: f(t.bodySmall),
      labelLarge: f(t.labelLarge),
      labelMedium: f(t.labelMedium),
      labelSmall: f(t.labelSmall),
    );
  }
}

/// Text style shorthand, so screens can use the exact Figma sizes.
TextStyle ts(
  double size,
  FontWeight weight,
  Color color, {
  double? height,
  double spacing = 0,
}) => GoogleFonts.inter(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: spacing,
);

const w4 = FontWeight.w400;
const w5 = FontWeight.w500;
const w6 = FontWeight.w600;
const w7 = FontWeight.w700;
const w8 = FontWeight.w800;

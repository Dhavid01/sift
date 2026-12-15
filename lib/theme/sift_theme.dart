import 'package:flutter/material.dart';

/// Sift's palette: deep ink surfaces with a fresh lime accent.
class SiftColors {
  static const ink = Color(0xFF07090D);
  static const bg = Color(0xFF0B0E14);
  static const surface = Color(0xFF121620);
  static const surfaceHi = Color(0xFF1A1F2B);
  static const stroke = Color(0x17FFFFFF);
  static const text = Color(0xFFF2F4F7);
  static const textDim = Color(0xFF8E97AA);
  static const textFaint = Color(0xFF586074);
  static const lime = Color(0xFFC8F65A);
  static const mint = Color(0xFF5CE1B9);
  static const violet = Color(0xFF9B8CFF);
  static const coral = Color(0xFFFF7A66);
  static const amber = Color(0xFFFFC65C);
  static const sky = Color(0xFF6CC8FF);
  static const pink = Color(0xFFFF8FD1);

  static const limeGradient = LinearGradient(
    colors: [lime, mint],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class SiftText {
  // Naira in assets/fonts only carries the ₦ glyph, so it is a fallback, not a face.
  static const fDisplay = 'Geist';
  static const fallback = ['Naira'];
  static const fBody = 'Geist';
  static const fMono = 'GeistMono';

  static TextStyle hero(double size,
          {Color color = SiftColors.text, FontWeight weight = FontWeight.w600}) =>
      TextStyle(
        fontFamily: fDisplay,
        fontFamilyFallback: fallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.05,
        letterSpacing: -0.035 * size,
      );

  static TextStyle title(double size,
          {Color color = SiftColors.text, FontWeight weight = FontWeight.w600}) =>
      TextStyle(
        fontFamily: fBody,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.25,
        letterSpacing: -0.2,
      );

  static TextStyle body(double size,
          {Color color = SiftColors.textDim, FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: fBody,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.45,
      );

  static TextStyle mono(double size,
          {Color color = SiftColors.text, FontWeight weight = FontWeight.w500}) =>
      TextStyle(
        fontFamily: fMono,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.2,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle eyebrow({Color color = SiftColors.textFaint}) => TextStyle(
        fontFamily: fMono,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: color,
        letterSpacing: 1.6,
      );
}

ThemeData buildSiftTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: SiftText.fBody,
    fontFamilyFallback: SiftText.fallback,
    scaffoldBackgroundColor: SiftColors.bg,
    colorScheme: const ColorScheme.dark(
      primary: SiftColors.lime,
      onPrimary: SiftColors.ink,
      secondary: SiftColors.mint,
      surface: SiftColors.surface,
      onSurface: SiftColors.text,
      error: SiftColors.coral,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: SiftColors.text,
      displayColor: SiftColors.text,
      fontFamily: SiftText.fBody,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: SiftColors.surfaceHi,
      contentTextStyle: SiftText.body(14, color: SiftColors.text),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: SiftColors.lime),
  );
}

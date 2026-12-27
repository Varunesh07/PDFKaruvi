import 'package:flutter/material.dart';

/// Muted PDF-red + neutral utility theme for PDF Karuvi.
/// Avoids heavy gradients, glassmorphism, and oversized rounded cards.
class AppTheme {
  const AppTheme._();

  static const Color pdfRedLight = Color(0xFFB33A3A);
  static const Color pdfRedContainerLight = Color(0xFFF6E3E3);
  static const Color bgLight = Color(0xFFF6F6F7);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceVariantLight = Color(0xFFEFEFF1);
  static const Color borderLight = Color(0xFFDCDCE0);
  static const Color textPrimaryLight = Color(0xFF1A1C1E);
  static const Color textSecondaryLight = Color(0xFF5C6066);

  static const Color pdfRedDark = Color(0xFFD96B6B);
  static const Color pdfRedContainerDark = Color(0xFF4A2323);
  static const Color bgDark = Color(0xFF121315);
  static const Color surfaceDark = Color(0xFF1B1D21);
  static const Color surfaceVariantDark = Color(0xFF24272C);
  static const Color borderDark = Color(0xFF32363D);
  static const Color textPrimaryDark = Color(0xFFECEDEE);
  static const Color textSecondaryDark = Color(0xFFA0A6AE);

  static ThemeData light() => _build(
    brightness: Brightness.light,
    primary: pdfRedLight,
    primaryContainer: pdfRedContainerLight,
    bg: bgLight,
    surface: surfaceLight,
    surfaceVariant: surfaceVariantLight,
    border: borderLight,
    textPrimary: textPrimaryLight,
    textSecondary: textSecondaryLight,
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    primary: pdfRedDark,
    primaryContainer: pdfRedContainerDark,
    bg: bgDark,
    surface: surfaceDark,
    surfaceVariant: surfaceVariantDark,
    border: borderDark,
    textPrimary: textPrimaryDark,
    textSecondary: textSecondaryDark,
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color primaryContainer,
    required Color bg,
    required Color surface,
    required Color surfaceVariant,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: isDark ? const Color(0xFF1B0A0A) : Colors.white,
      primaryContainer: primaryContainer,
      onPrimaryContainer: textPrimary,
      secondary: textSecondary,
      onSecondary: surface,
      secondaryContainer: surfaceVariant,
      onSecondaryContainer: textPrimary,
      error: isDark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E),
      onError: isDark ? const Color(0xFF3E0A08) : Colors.white,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      outline: border,
      outlineVariant: border,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: surfaceVariant,
      surfaceContainerHigh: surfaceVariant,
      surfaceContainerHighest: surfaceVariant,
    );

    final baseRadius = BorderRadius.circular(8);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      dividerColor: border,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        shape: Border(bottom: BorderSide(color: border, width: 1)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: baseRadius,
          side: BorderSide(color: border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceVariant,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: baseRadius,
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: baseRadius,
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: baseRadius,
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: isDark ? const Color(0xFF1B0A0A) : Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 42),
          shape: RoundedRectangleBorder(borderRadius: baseRadius),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: BorderSide(color: border),
          minimumSize: const Size(0, 40),
          shape: RoundedRectangleBorder(borderRadius: baseRadius),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: baseRadius),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: border),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: baseRadius),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      visualDensity: VisualDensity.standard,
    );
  }
}

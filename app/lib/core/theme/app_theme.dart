import 'package:flutter/material.dart';

/// SyncPOS design tokens.
///
/// Solid ink/paper palette, restrained accents, one-pixel borders. No gradients.
class DesignTokens {
  const DesignTokens._();

  static const canvas = Color(0xFFF5F5F2);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF171A18);
  static const textSecondary = Color(0xFF6B716C);
  static const textMuted = Color(0xFF9AA09B);
  static const border = Color(0xFFE2E3DE);
  static const accent = Color(0xFF1F5D4C);
  static const accentSubtle = Color(0xFFE9F0EC);
  static const statusWarning = Color(0xFF9A5B12);
  static const statusDanger = Color(0xFF9F2D2D);
  static const statusSuccess = Color(0xFF356B4A);
}

/// App theme.
class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: DesignTokens.accent,
      onPrimary: Colors.white,
      secondary: DesignTokens.accent,
      onSecondary: Colors.white,
      surface: DesignTokens.surface,
      onSurface: DesignTokens.textPrimary,
      error: DesignTokens.statusDanger,
      onError: Colors.white,
      outline: DesignTokens.border,
      outlineVariant: DesignTokens.border,
      surfaceContainerLowest: DesignTokens.canvas,
      surfaceContainerLow: DesignTokens.canvas,
      surfaceContainer: DesignTokens.surface,
      surfaceContainerHigh: DesignTokens.surface,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: DesignTokens.canvas,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );

    final textTheme = base.textTheme.copyWith(
      displaySmall: const TextStyle(
        fontSize: 30,
        height: 1.15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        color: DesignTokens.textPrimary,
      ),
      headlineSmall: const TextStyle(
        fontSize: 22,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: DesignTokens.textPrimary,
      ),
      titleLarge: const TextStyle(
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: DesignTokens.textPrimary,
      ),
      titleMedium: const TextStyle(
        fontSize: 15,
        height: 1.35,
        fontWeight: FontWeight.w600,
        color: DesignTokens.textPrimary,
      ),
      bodyLarge: const TextStyle(
        fontSize: 15,
        height: 1.55,
        color: DesignTokens.textPrimary,
      ),
      bodyMedium: const TextStyle(
        fontSize: 14,
        height: 1.5,
        color: DesignTokens.textPrimary,
      ),
      bodySmall: const TextStyle(
        fontSize: 13,
        height: 1.45,
        color: DesignTokens.textSecondary,
      ),
      labelLarge: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: DesignTokens.textPrimary,
      ),
      labelMedium: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: DesignTokens.textSecondary,
      ),
      labelSmall: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: DesignTokens.textSecondary,
      ),
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: const AppBarTheme(
        backgroundColor: DesignTokens.surface,
        foregroundColor: DesignTokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: DesignTokens.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: DesignTokens.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: DesignTokens.border),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: DesignTokens.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DesignTokens.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        hintStyle: const TextStyle(color: DesignTokens.textMuted),
        labelStyle: const TextStyle(color: DesignTokens.textSecondary),
        prefixIconColor: DesignTokens.textSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: DesignTokens.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: DesignTokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: DesignTokens.accent, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: DesignTokens.statusDanger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: DesignTokens.statusDanger, width: 1.4),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: DesignTokens.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: DesignTokens.textPrimary,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          side: const BorderSide(color: DesignTokens.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: DesignTokens.accent,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: DesignTokens.surface,
        indicatorColor: DesignTokens.accentSubtle,
        height: 64,
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: DesignTokens.textPrimary,
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

import 'package:flutter/material.dart';

/// SyncPOS design tokens.
///
/// Values come from the root `DESIGN.md`. Feature code references these names
/// only; the raw colour values must stay in this file.
class DesignTokens {
  const DesignTokens._();

  static const bgCanvas = Color(0xFFF4F5F7);
  static const bgSurface = Color(0xFFFFFFFF);
  static const bgSurfaceMuted = Color(0xFFE9ECEF);
  static const borderSubtle = Color(0xFFD1D5DB);
  static const borderStrong = Color(0xFF9CA3AF);
  static const textPrimary = Color(0xFF111827);
  static const textSecondary = Color(0xFF4B5563);
  static const textInverse = Color(0xFFFFFFFF);
  static const accentPrimary = Color(0xFF2563EB);
  static const accentPrimaryPressed = Color(0xFF1D4ED8);
  static const accentSecondary = Color(0xFF06B6D4);
  static const actionCharge = Color(0xFF15803D);
  static const actionChargePressed = Color(0xFF166534);
  static const syncOnline = Color(0xFF15803D);
  static const syncOffline = Color(0xFFB45309);
  static const syncSyncing = Color(0xFF1D4ED8);
  static const syncFailed = Color(0xFFB91C1C);
  static const stockLow = Color(0xFFB45309);
  static const stockOut = Color(0xFFB91C1C);

  // Generic status roles reuse the domain colours. They are aliases, not new
  // values, so a status pill and a stock badge cannot drift apart.
  static const statusWarning = syncOffline;
  static const statusDanger = stockOut;
  static const statusSuccess = syncOnline;

  static const double screenPadding = 12;
  static const double gridGap = 10;
  static const double cardPadding = 12;
  static const double touchTarget = 48;
  static const double primaryCtaHeight = 56;

  static const double radiusSm = 6;
  static const double radiusMd = 8;
  static const double radiusLg = 12;
  static const double radiusPill = 999;
}

/// Text styles that must not be re-created inside widgets.
@immutable
class SyncPosTextStyles extends ThemeExtension<SyncPosTextStyles> {
  const SyncPosTextStyles({
    required this.totalDisplay,
    required this.priceTag,
    required this.barcode,
  });

  final TextStyle totalDisplay;
  final TextStyle priceTag;
  final TextStyle barcode;

  @override
  SyncPosTextStyles copyWith({
    TextStyle? totalDisplay,
    TextStyle? priceTag,
    TextStyle? barcode,
  }) {
    return SyncPosTextStyles(
      totalDisplay: totalDisplay ?? this.totalDisplay,
      priceTag: priceTag ?? this.priceTag,
      barcode: barcode ?? this.barcode,
    );
  }

  @override
  SyncPosTextStyles lerp(SyncPosTextStyles? other, double t) {
    if (other == null) {
      return this;
    }
    return SyncPosTextStyles(
      totalDisplay: TextStyle.lerp(totalDisplay, other.totalDisplay, t)!,
      priceTag: TextStyle.lerp(priceTag, other.priceTag, t)!,
      barcode: TextStyle.lerp(barcode, other.barcode, t)!,
    );
  }
}

extension SyncPosTheme on BuildContext {
  SyncPosTextStyles get syncText =>
      Theme.of(this).extension<SyncPosTextStyles>()!;
}

/// App theme.
class AppTheme {
  const AppTheme._();

  static const _sans = 'PlusJakartaSans';
  static const _mono = 'JetBrainsMono';

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: DesignTokens.accentPrimary,
      onPrimary: DesignTokens.textInverse,
      secondary: DesignTokens.accentSecondary,
      onSecondary: DesignTokens.textInverse,
      surface: DesignTokens.bgSurface,
      onSurface: DesignTokens.textPrimary,
      error: DesignTokens.stockOut,
      onError: DesignTokens.textInverse,
      outline: DesignTokens.borderSubtle,
      outlineVariant: DesignTokens.borderSubtle,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: DesignTokens.bgCanvas,
      surfaceContainerLow: DesignTokens.bgCanvas,
      surfaceContainer: DesignTokens.bgSurface,
      surfaceContainerHigh: DesignTokens.bgSurface,
      surfaceContainerHighest: DesignTokens.bgSurfaceMuted,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: DesignTokens.bgCanvas,
      fontFamily: _sans,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );

    final textTheme = base.textTheme.copyWith(
      displaySmall: const TextStyle(
        fontFamily: _sans,
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: DesignTokens.textPrimary,
      ),
      headlineSmall: const TextStyle(
        fontFamily: _sans,
        fontSize: 18,
        height: 24 / 18,
        fontWeight: FontWeight.w600,
        color: DesignTokens.textPrimary,
      ),
      titleLarge: const TextStyle(
        fontFamily: _sans,
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
        color: DesignTokens.textPrimary,
      ),
      titleMedium: const TextStyle(
        fontFamily: _sans,
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
        color: DesignTokens.textPrimary,
      ),
      bodyLarge: const TextStyle(
        fontFamily: _sans,
        fontSize: 14,
        height: 20 / 14,
        color: DesignTokens.textPrimary,
      ),
      bodyMedium: const TextStyle(
        fontFamily: _sans,
        fontSize: 14,
        height: 20 / 14,
        color: DesignTokens.textPrimary,
      ),
      bodySmall: const TextStyle(
        fontFamily: _sans,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: DesignTokens.textSecondary,
      ),
      labelLarge: const TextStyle(
        fontFamily: _sans,
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w600,
        color: DesignTokens.textPrimary,
      ),
      labelMedium: const TextStyle(
        fontFamily: _sans,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: DesignTokens.textSecondary,
      ),
      labelSmall: const TextStyle(
        fontFamily: _sans,
        fontSize: 11,
        height: 16 / 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: DesignTokens.textSecondary,
      ),
    );

    const monoFeatures = [FontFeature.tabularFigures()];
    const mono = SyncPosTextStyles(
      totalDisplay: TextStyle(
        fontFamily: _mono,
        fontSize: 28,
        height: 34 / 28,
        fontWeight: FontWeight.w700,
        fontFeatures: monoFeatures,
        color: DesignTokens.textPrimary,
      ),
      priceTag: TextStyle(
        fontFamily: _mono,
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
        fontFeatures: monoFeatures,
        color: DesignTokens.textPrimary,
      ),
      barcode: TextStyle(
        fontFamily: _mono,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w400,
        fontFeatures: monoFeatures,
        color: DesignTokens.textSecondary,
      ),
    );

    return base.copyWith(
      textTheme: textTheme,
      extensions: const [mono],
      appBarTheme: const AppBarTheme(
        backgroundColor: DesignTokens.bgSurface,
        foregroundColor: DesignTokens.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: _sans,
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: DesignTokens.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: DesignTokens.bgSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          side: const BorderSide(color: DesignTokens.borderSubtle),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: DesignTokens.bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: DesignTokens.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DesignTokens.bgSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        hintStyle: const TextStyle(color: DesignTokens.textSecondary),
        labelStyle: const TextStyle(color: DesignTokens.textSecondary),
        prefixIconColor: DesignTokens.textSecondary,
        suffixIconColor: DesignTokens.textSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(color: DesignTokens.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(color: DesignTokens.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(
            color: DesignTokens.accentPrimary,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(color: DesignTokens.stockOut),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(
            color: DesignTokens.stockOut,
            width: 1.5,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: DesignTokens.accentPrimary,
          foregroundColor: DesignTokens.textInverse,
          minimumSize: const Size(0, DesignTokens.touchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: _sans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: DesignTokens.textPrimary,
          minimumSize: const Size(0, DesignTokens.touchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          side: const BorderSide(color: DesignTokens.borderSubtle),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
          textStyle: const TextStyle(
            fontFamily: _sans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: DesignTokens.accentPrimary,
          minimumSize: const Size(0, DesignTokens.touchTarget),
          textStyle: const TextStyle(
            fontFamily: _sans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: DesignTokens.bgSurface,
        indicatorColor: DesignTokens.bgSurfaceMuted,
        height: 64,
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(
            fontFamily: _sans,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: DesignTokens.textPrimary,
        contentTextStyle: const TextStyle(
          fontFamily: _sans,
          color: DesignTokens.textInverse,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        ),
      ),
    );
  }
}

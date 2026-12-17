import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Apple-inspired palette (system colours, grouped backgrounds).
class AppColors {
  const AppColors._();

  static const blue = Color(0xFF0A84FF);
  static const green = Color(0xFF30D158);
  static const orange = Color(0xFFFF9F0A);
  static const red = Color(0xFFFF3B30);
  static const pink = Color(0xFFFF375F);
  static const indigo = Color(0xFF5E5CE6);
  static const teal = Color(0xFF40C8E0);

  static const lightGrouped = Color(0xFFF2F2F7);
  static const lightCard = Color(0xFFFFFFFF);
  static const darkGrouped = Color(0xFF000000);
  static const darkCard = Color(0xFF1C1C1E);

  static const secondaryLabelLight = Color(0x993C3C43);
  static const secondaryLabelDark = Color(0x99EBEBF5);
}

/// Tabular figures so PINs, timers and PKR amounts never jitter.
const tabular = [FontFeature.tabularFigures()];

extension TabularText on TextStyle? {
  TextStyle get tabularFigures =>
      (this ?? const TextStyle()).copyWith(fontFeatures: tabular);
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.blue,
      brightness: b,
      primary: AppColors.blue,
      error: AppColors.red,
      surface: isDark ? AppColors.darkCard : AppColors.lightCard,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: b,
      scaffoldBackgroundColor:
          isDark ? AppColors.darkGrouped : AppColors.lightGrouped,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );
    final text = base.textTheme.apply(
      bodyColor: isDark ? Colors.white : Colors.black,
      displayColor: isDark ? Colors.white : Colors.black,
    );
    return base.copyWith(
      textTheme: text.copyWith(
        headlineLarge: text.headlineLarge
            ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6),
        headlineMedium: text.headlineMedium
            ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4),
        titleLarge: text.titleLarge
            ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: isDark ? Colors.white : Colors.black,
        titleTextStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      cardTheme: CardThemeData(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFFFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: BorderSide.none,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      cupertinoOverrideTheme: const CupertinoThemeData(
        primaryColor: AppColors.blue,
      ),
    );
  }
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  TextTheme get text => Theme.of(this).textTheme;
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get secondaryLabel =>
      isDark ? AppColors.secondaryLabelDark : AppColors.secondaryLabelLight;
}

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Apple system palette (the colours used by Apple's own apps).
///
/// The constants are the light-mode system colours; [AppColors.of] returns
/// the dark-mode variant where Apple uses a different shade.
class AppColors {
  const AppColors._();

  static const blue = Color(0xFF007AFF);
  static const green = Color(0xFF34C759);
  static const orange = Color(0xFFFF9500);
  static const red = Color(0xFFFF3B30);
  static const pink = Color(0xFFFF2D55);
  static const indigo = Color(0xFF5856D6);
  static const purple = Color(0xFFAF52DE);
  static const teal = Color(0xFF30B0C7);
  static const yellow = Color(0xFFFFCC00);
  static const gray = Color(0xFF8E8E93);

  // Dark-mode system colours.
  static const blueDark = Color(0xFF0A84FF);
  static const greenDark = Color(0xFF30D158);
  static const orangeDark = Color(0xFFFF9F0A);
  static const redDark = Color(0xFFFF453A);
  static const pinkDark = Color(0xFFFF375F);

  // Grouped backgrounds (Settings-style).
  static const lightGrouped = Color(0xFFF2F2F7);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightTertiary = Color(0xFFF2F2F7);
  static const darkGrouped = Color(0xFF000000);
  static const darkCard = Color(0xFF1C1C1E);
  static const darkTertiary = Color(0xFF2C2C2E);

  static const separatorLight = Color(0x4A3C3C43);
  static const separatorDark = Color(0x99545458);
  static const fillLight = Color(0x1F787880);
  static const fillDark = Color(0x3D787880);

  static const secondaryLabelLight = Color(0x993C3C43);
  static const secondaryLabelDark = Color(0x99EBEBF5);
  static const tertiaryLabelLight = Color(0x4D3C3C43);
  static const tertiaryLabelDark = Color(0x4DEBEBF5);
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
    final primary = isDark ? AppColors.blueDark : AppColors.blue;
    final label = isDark ? Colors.white : Colors.black;
    final secondary =
        isDark ? AppColors.secondaryLabelDark : AppColors.secondaryLabelLight;
    final card = isDark ? AppColors.darkCard : AppColors.lightCard;
    final grouped = isDark ? AppColors.darkGrouped : AppColors.lightGrouped;
    final tertiary = isDark ? AppColors.darkTertiary : AppColors.lightTertiary;
    final separator = isDark ? AppColors.separatorDark : AppColors.separatorLight;

    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: b,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      secondary: primary,
      error: isDark ? AppColors.redDark : AppColors.red,
      surface: card,
      onSurface: label,
      surfaceContainerLowest: grouped,
      surfaceContainerLow: card,
      surfaceContainer: card,
      surfaceContainerHigh: tertiary,
      surfaceContainerHighest: tertiary,
      outlineVariant: separator,
      primaryContainer: primary.withValues(alpha: 0.14),
      onPrimaryContainer: primary,
      secondaryContainer: primary.withValues(alpha: 0.14),
      onSecondaryContainer: primary,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: b,
      scaffoldBackgroundColor: grouped,
      canvasColor: grouped,
      splashFactory: NoSplash.splashFactory,
      highlightColor: label.withValues(alpha: 0.05),
      dividerColor: separator,
      visualDensity: VisualDensity.standard,
    );

    // Apple Dynamic Type sizes (Large Title 34 … Caption 12).
    TextStyle s(double size, FontWeight w, {double spacing = 0, Color? color}) =>
        TextStyle(
          fontSize: size,
          fontWeight: w,
          letterSpacing: spacing,
          color: color ?? label,
          height: 1.25,
        );
    final text = base.textTheme.copyWith(
      displaySmall: s(34, FontWeight.w700, spacing: -0.8),
      headlineLarge: s(34, FontWeight.w700, spacing: -0.8),
      headlineMedium: s(28, FontWeight.w700, spacing: -0.6),
      headlineSmall: s(22, FontWeight.w700, spacing: -0.4),
      titleLarge: s(20, FontWeight.w600, spacing: -0.4),
      titleMedium: s(17, FontWeight.w600, spacing: -0.3),
      titleSmall: s(15, FontWeight.w600, spacing: -0.2),
      bodyLarge: s(17, FontWeight.w400, spacing: -0.3),
      bodyMedium: s(15, FontWeight.w400, spacing: -0.2),
      bodySmall: s(13, FontWeight.w400, color: secondary),
      labelLarge: s(17, FontWeight.w600, spacing: -0.3),
      labelMedium: s(13, FontWeight.w500),
      labelSmall: s(12, FontWeight.w400, color: secondary),
    );

    final shape14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return base.copyWith(
      textTheme: text,
      primaryTextTheme: text,
      iconTheme: IconThemeData(color: primary, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: grouped,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: label,
        iconTheme: IconThemeData(color: primary),
        actionsIconTheme: IconThemeData(color: primary),
        titleTextStyle: text.titleMedium,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: primary,
        tileColor: Colors.transparent,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
      ),
      dividerTheme: DividerThemeData(color: separator, thickness: 0.5, space: 0.5),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkTertiary : AppColors.lightCard,
        hintStyle: TextStyle(color: secondary),
        labelStyle: TextStyle(color: secondary),
        prefixIconColor: secondary,
        suffixIconColor: secondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: label.withValues(alpha: 0.12),
          minimumSize: const Size.fromHeight(52),
          shape: shape14,
          elevation: 0,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          shape: shape14,
          foregroundColor: primary,
          backgroundColor: isDark ? AppColors.fillDark : AppColors.fillLight,
          side: BorderSide.none,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w400, letterSpacing: -0.3),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        backgroundColor: isDark ? AppColors.fillDark : AppColors.fillLight,
        labelStyle: TextStyle(color: label, fontSize: 14, fontWeight: FontWeight.w500),
        iconTheme: IconThemeData(color: label, size: 16),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected)
            ? (isDark ? AppColors.greenDark : AppColors.green)
            : null),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: grouped,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: secondary,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? AppColors.darkTertiary : const Color(0xF2323236),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 0,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: b,
        primaryColor: primary,
        scaffoldBackgroundColor: grouped,
        barBackgroundColor: (isDark ? const Color(0xFF1D1D1D) : const Color(0xFFF9F9F9))
            .withValues(alpha: 0.86),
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
  Color get tertiaryLabel =>
      isDark ? AppColors.tertiaryLabelDark : AppColors.tertiaryLabelLight;
  Color get cardColor => isDark ? AppColors.darkCard : AppColors.lightCard;
  Color get groupedBackground => isDark ? AppColors.darkGrouped : AppColors.lightGrouped;
  Color get fill => isDark ? AppColors.fillDark : AppColors.fillLight;
  Color get separator => isDark ? AppColors.separatorDark : AppColors.separatorLight;

  /// System blue for the current appearance.
  Color get tint => isDark ? AppColors.blueDark : AppColors.blue;
}

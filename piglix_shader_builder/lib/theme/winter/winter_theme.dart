import 'package:flutter/material.dart';
import 'winter_colors.dart';
import 'winter_decorations.dart';

/// Font family identifiers.
/// When local TTF assets for `Nunito` and `JetBrainsMono` are registered in
/// `pubspec.yaml`, Flutter uses them automatically with zero network requests.
/// Until those files are added, `fontFamilyFallback` ensures crisp rendering.
const String kWinterUiFontFamily = 'Nunito';
const List<String> kWinterUiFontFallback = <String>[
  'PixelifySans',
  'sans-serif',
];
const String kWinterMonoFontFamily = 'JetBrainsMono';
const List<String> kWinterMonoFontFallback = <String>['monospace'];

/// Builds complete Material 3 [ThemeData] instances for Winter-Christmas
/// (Dark Winter Night + Light Frosty Day) and Default (Obsidian & Emerald).
abstract final class WinterTheme {
  static ThemeData build({
    required bool isWinter,
    required bool isDark,
  }) {
    final c = WinterColors.resolve(isWinter: isWinter, isDark: isDark);
    return _fromColors(c);
  }

  static ThemeData winterDark() => _fromColors(WinterColors.dark);
  static ThemeData winterLight() => _fromColors(WinterColors.light);
  static ThemeData defaultDark() => _fromColors(WinterColors.defaultDark);
  static ThemeData defaultLight() => _fromColors(WinterColors.defaultLight);

  /// Monospace [TextStyle] for code, GLSL/JSON definitions, and hex readouts.
  static TextStyle codeStyle(
    BuildContext context, {
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double height = 1.45,
  }) {
    final c = WinterColors.of(context);
    return TextStyle(
      fontFamily: kWinterMonoFontFamily,
      fontFamilyFallback: kWinterMonoFontFallback,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color ?? c.codeText,
      height: height,
    );
  }

  static TextTheme _buildTextTheme(WinterColors c) {
    TextStyle style(
      double size,
      FontWeight weight, {
      Color? color,
      double? letterSpacing,
      double? height,
    }) {
      return TextStyle(
        fontFamily: kWinterUiFontFamily,
        fontFamilyFallback: kWinterUiFontFallback,
        fontSize: size,
        fontWeight: weight,
        color: color ?? c.textPrimary,
        letterSpacing: letterSpacing,
        height: height,
      );
    }

    return TextTheme(
      displaySmall: style(28, FontWeight.w800, letterSpacing: -0.4, height: 1.12),
      headlineMedium: style(22, FontWeight.w800, letterSpacing: -0.3, height: 1.2),
      headlineSmall: style(18, FontWeight.w700, letterSpacing: -0.2, height: 1.25),
      titleLarge: style(17, FontWeight.w700, letterSpacing: 0.1),
      titleMedium: style(15, FontWeight.w700, letterSpacing: 0.1),
      titleSmall: style(13.5, FontWeight.w600, letterSpacing: 0.15),
      bodyLarge: style(15, FontWeight.w500, height: 1.45),
      bodyMedium: style(13.5, FontWeight.w500, color: c.textSecondary, height: 1.4),
      bodySmall: style(12, FontWeight.w500, color: c.textSecondary, height: 1.35),
      labelLarge: style(13.5, FontWeight.w700, letterSpacing: 0.4),
      labelMedium: style(11.5, FontWeight.w700, letterSpacing: 0.5),
      labelSmall: style(
        10.5,
        FontWeight.w600,
        color: c.textSecondary,
        letterSpacing: 0.6,
      ),
    );
  }

  static ThemeData _fromColors(WinterColors c) {
    final brightness = c.isDark ? Brightness.dark : Brightness.light;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.primary,
      onPrimary: c.onPrimary,
      primaryContainer: c.primarySurface,
      onPrimaryContainer: c.textPrimary,
      secondary: c.secondary,
      onSecondary: c.onSecondary,
      secondaryContainer: c.secondarySurface,
      onSecondaryContainer: c.textPrimary,
      tertiary: c.accentGold,
      onTertiary: const Color(0xFF1A1200),
      error: c.error,
      onError: Colors.white,
      surface: c.surfaceSolid,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      outline: c.borderStrong,
      outlineVariant: c.border,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: c.textPrimary,
      onInverseSurface: c.backgroundDeep,
      inversePrimary: c.accentGold,
    );

    final textTheme = _buildTextTheme(c);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: kWinterUiFontFamily,
      fontFamilyFallback: kWinterUiFontFallback,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.backgroundDeep,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[c],

      appBarTheme: AppBarTheme(
        backgroundColor: c.appBarStart,
        foregroundColor: c.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: c.textPrimary, size: 22),
      ),

      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: WinterDecorations.cardBorderRadius,
          side: BorderSide(color: c.border, width: 1.0),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: WinterDecorations.buttonBorderRadius,
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textPrimary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: c.borderStrong, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: WinterDecorations.buttonBorderRadius,
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.isWinter ? c.iceHighlight : c.primary,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceSolid,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shape: RoundedRectangleBorder(
          borderRadius: WinterDecorations.dialogBorderRadius,
          side: BorderSide(color: c.borderStrong, width: 1.2),
        ),
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyMedium,
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surfaceSolid,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: WinterDecorations.sheetBorderRadius,
          side: BorderSide(color: c.borderStrong, width: 1.2),
        ),
      ),

      sliderTheme: SliderThemeData(
        activeTrackColor: c.primary,
        inactiveTrackColor: c.isDark
            ? c.iceBlue.withValues(alpha: 0.16)
            : c.border,
        thumbColor: c.isWinter ? c.accentGold : c.primary,
        overlayColor: (c.isWinter ? c.accentGold : c.primary).withValues(
          alpha: 0.18,
        ),
        trackHeight: 5.0,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return c.textMuted;
          }
          if (states.contains(WidgetState.selected)) {
            return c.isWinter ? c.accentGold : c.primary;
          }
          return c.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return (c.isWinter ? c.secondary : c.primary).withValues(
              alpha: 0.55,
            );
          }
          return c.surfaceSolid;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return c.isWinter ? c.secondary : c.primary;
          }
          return c.border;
        }),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.primarySurface,
        labelStyle: textTheme.labelMedium!,
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WinterDecorations.chipRadius),
        ),
      ),

      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(5.0),
        radius: const Radius.circular(8.0),
        thumbColor: WidgetStatePropertyAll(
          c.iceBlue.withValues(alpha: c.isDark ? 0.55 : 0.70),
        ),
        trackColor: WidgetStatePropertyAll(
          c.iceBlue.withValues(alpha: 0.08),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        hintStyle: TextStyle(color: c.textMuted, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: c.isWinter ? c.iceHighlight : c.primary,
            width: 1.5,
          ),
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.surfaceSolid,
        contentTextStyle: TextStyle(
          color: c.textPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: c.borderStrong, width: 1.2),
        ),
      ),

      dividerTheme: DividerThemeData(
        color: c.divider,
        thickness: 1.0,
        space: 1.0,
      ),
    );
  }
}

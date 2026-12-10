import 'package:flutter/material.dart';
import '../../theme_controller.dart';

/// Centralized color tokens for the Winter-Christmas ("Winter Night" &
/// "Frosty Day") and Default ("Obsidian & Emerald") themes.
///
/// All text/background pairings are tuned for WCAG AA contrast (>= 4.5:1 for
/// normal text, >= 3:1 for large headings/UI controls), including the code
/// syntax palette.
@immutable
class WinterColors extends ThemeExtension<WinterColors> {
  final bool isWinter;
  final bool isDark;

  // Core surfaces & backgrounds
  final Color backgroundDeep;
  final Color backgroundGradientEnd;
  final Color surface; // 85% opacity frosted surface in dark winter
  final Color surfaceSolid;
  final Color card;
  final Color cardElevated;
  final Color drawerBg;

  // Brand & accents
  final Color primary; // Christmas red (#D62839) or classic emerald
  final Color primaryHover;
  final Color onPrimary;
  final Color secondary; // Pine green (#2E8B57)
  final Color onSecondary;
  final Color accentGold; // Warm gold (#FFD166)
  final Color accentGoldText; // High-contrast gold for text on light/dark
  final Color iceBlue; // Ice blue accent (#A8DADC)

  // Borders & dividers
  final Color border;
  final Color borderStrong;
  final Color divider;

  // Typography
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  // Semantic states
  final Color error;
  final Color success;
  final Color warning;

  // AppBar & overlays
  final Color appBarStart;
  final Color appBarEnd;
  final Color bannerOverlayTop;
  final Color bannerOverlayBottom;

  // Code / JSON / Hex inspector palette (dark navy high-contrast)
  final Color codeBackground;
  final Color codeBorder;
  final Color codeText;
  final Color codeKeyword;
  final Color codeString;
  final Color codeNumber;
  final Color codeComment;

  const WinterColors({
    required this.isWinter,
    required this.isDark,
    required this.backgroundDeep,
    required this.backgroundGradientEnd,
    required this.surface,
    required this.surfaceSolid,
    required this.card,
    required this.cardElevated,
    required this.drawerBg,
    required this.primary,
    required this.primaryHover,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    required this.accentGold,
    required this.accentGoldText,
    required this.iceBlue,
    required this.border,
    required this.borderStrong,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.error,
    required this.success,
    required this.warning,
    required this.appBarStart,
    required this.appBarEnd,
    required this.bannerOverlayTop,
    required this.bannerOverlayBottom,
    required this.codeBackground,
    required this.codeBorder,
    required this.codeText,
    required this.codeKeyword,
    required this.codeString,
    required this.codeNumber,
    required this.codeComment,
  });

  /// Dark Winter Night palette (default Winter-Christmas theme).
  static const WinterColors dark = WinterColors(
    isWinter: true,
    isDark: true,
    backgroundDeep: Color(0xFF0B1426),
    backgroundGradientEnd: Color(0xFF14233F),
    surface: Color(0xD91A2A47), // #1A2A47 at 85% opacity
    surfaceSolid: Color(0xFF1A2A47),
    card: Color(0xD91A2A47),
    cardElevated: Color(0xEB203457),
    drawerBg: Color(0xFF0E1A30),
    primary: Color(0xFFD62839), // Christmas red
    primaryHover: Color(0xFFE6394A),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFF2E8B57), // Pine green
    onSecondary: Color(0xFFFFFFFF),
    accentGold: Color(0xFFFFD166), // Warm gold
    accentGoldText: Color(0xFFFFD166),
    iceBlue: Color(0xFFA8DADC), // Ice blue
    border: Color(0x4DA8DADC), // Thin 30% ice-blue frosted border
    borderStrong: Color(0x99A8DADC),
    divider: Color(0x33A8DADC),
    textPrimary: Color(0xFFF4F9FF), // Snow white (~15.5:1 on #0B1426)
    textSecondary: Color(0xFF9FB3C8), // Muted slate (~7.2:1 on #0B1426)
    textMuted: Color(0xFF8399B2), // (~5.1:1 on #0B1426)
    error: Color(0xFFFF6B6B),
    success: Color(0xFF4CAF50),
    warning: Color(0xFFFFD166),
    appBarStart: Color(0xFF0B1426),
    appBarEnd: Color(0xFF2D1527), // Midnight -> deep red tint
    bannerOverlayTop: Color(0x590B1426),
    bannerOverlayBottom: Color(0xFF0B1426),
    codeBackground: Color(0xFF091120),
    codeBorder: Color(0x4DA8DADC),
    codeText: Color(0xFFF4F9FF),
    codeKeyword: Color(0xFFFF6B7A), // Crisp readable red on #091120
    codeString: Color(0xFF5CD68D), // Crisp pine/mint green on #091120
    codeNumber: Color(0xFFFFD166), // Warm gold on #091120
    codeComment: Color(0xFF8CA4BE), // Muted blue-gray (~6.5:1 on #091120)
  );

  /// Light "Frosty Day" palette.
  static const WinterColors light = WinterColors(
    isWinter: true,
    isDark: false,
    backgroundDeep: Color(0xFFF2F8FF),
    backgroundGradientEnd: Color(0xFFE3EFFD),
    surface: Color(0xF2FFFFFF),
    surfaceSolid: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardElevated: Color(0xFFF6FAFF),
    drawerBg: Color(0xFFF7FBFF),
    primary: Color(0xFFD62839), // Christmas red (~4.8:1 with white text)
    primaryHover: Color(0xFFB91D2C),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFF2E8B57), // Pine green
    onSecondary: Color(0xFFFFFFFF),
    accentGold: Color(0xFFFFD166),
    accentGoldText: Color(0xFF8A5A00), // High-contrast gold text on white
    iceBlue: Color(0xFF4C8E96), // Deepened ice teal for light-bg AA contrast
    border: Color(0xFFBFD9E6),
    borderStrong: Color(0xFF6BA6B0),
    divider: Color(0xFFD7E6F2),
    textPrimary: Color(0xFF0F1E36), // Deep midnight ink (~15.7:1 on white)
    textSecondary: Color(0xFF334966), // (~8.7:1 on white)
    textMuted: Color(0xFF526884), // (~5.4:1 on white)
    error: Color(0xFFC92A2A),
    success: Color(0xFF237A48),
    warning: Color(0xFF9C6500),
    appBarStart: Color(0xFFEAF3FF),
    appBarEnd: Color(0xFFFBE9EC), // Frosty sky -> soft crimson tint
    bannerOverlayTop: Color(0x330B1426),
    bannerOverlayBottom: Color(0xFFF2F8FF),
    codeBackground: Color(0xFF0B1426), // Keep code area dark navy for readability
    codeBorder: Color(0xFF8BBEC7),
    codeText: Color(0xFFF4F9FF),
    codeKeyword: Color(0xFFFF6B7A),
    codeString: Color(0xFF5CD68D),
    codeNumber: Color(0xFFFFD166),
    codeComment: Color(0xFF8CA4BE),
  );

  /// Original Obsidian & Emerald dark theme (when user switches to Default).
  static const WinterColors defaultDark = WinterColors(
    isWinter: false,
    isDark: true,
    backgroundDeep: Color(0xFF080D14),
    backgroundGradientEnd: Color(0xFF0C1420),
    surface: Color(0xFF0E1722),
    surfaceSolid: Color(0xFF0E1722),
    card: Color(0xFF141F2D),
    cardElevated: Color(0xFF182536),
    drawerBg: Color(0xFF080D14),
    primary: Color(0xFF22C55E),
    primaryHover: Color(0xFF16A34A),
    onPrimary: Color(0xFF04120A),
    secondary: Color(0xFF38BDF8),
    onSecondary: Color(0xFF04131E),
    accentGold: Color(0xFFFBBF24),
    accentGoldText: Color(0xFFFBBF24),
    iceBlue: Color(0xFF60A5FA),
    border: Color(0xFF1E293B),
    borderStrong: Color(0xFF334155),
    divider: Color(0xFF1E293B),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    error: Color(0xFFEF4444),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    appBarStart: Color(0xFF0E1722),
    appBarEnd: Color(0xFF0E1722),
    bannerOverlayTop: Color(0x59000000),
    bannerOverlayBottom: Color(0xFF080D14),
    codeBackground: Color(0xFF060A10),
    codeBorder: Color(0xFF1E293B),
    codeText: Color(0xFFF1F5F9),
    codeKeyword: Color(0xFFF472B6),
    codeString: Color(0xFF4ADE80),
    codeNumber: Color(0xFFFBBF24),
    codeComment: Color(0xFF64748B),
  );

  /// Original clean light theme (when user switches to Default + Light).
  static const WinterColors defaultLight = WinterColors(
    isWinter: false,
    isDark: false,
    backgroundDeep: Color(0xFFF1F5F9),
    backgroundGradientEnd: Color(0xFFE2E8F0),
    surface: Color(0xFFFFFFFF),
    surfaceSolid: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardElevated: Color(0xFFF8FAFC),
    drawerBg: Color(0xFFFFFFFF),
    primary: Color(0xFF16A34A),
    primaryHover: Color(0xFF15803D),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFF0284C7),
    onSecondary: Color(0xFFFFFFFF),
    accentGold: Color(0xFFD97706),
    accentGoldText: Color(0xFF92400E),
    iceBlue: Color(0xFF0284C7),
    border: Color(0xFFCBD5E1),
    borderStrong: Color(0xFF94A3B8),
    divider: Color(0xFFE2E8F0),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    error: Color(0xFFDC2626),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    appBarStart: Color(0xFFFFFFFF),
    appBarEnd: Color(0xFFF8FAFC),
    bannerOverlayTop: Color(0x33000000),
    bannerOverlayBottom: Color(0xFFF1F5F9),
    codeBackground: Color(0xFF0F172A),
    codeBorder: Color(0xFFCBD5E1),
    codeText: Color(0xFFF8FAFC),
    codeKeyword: Color(0xFFF472B6),
    codeString: Color(0xFF4ADE80),
    codeNumber: Color(0xFFFBBF24),
    codeComment: Color(0xFF94A3B8),
  );

  /// Safe lookup from [BuildContext] with fallback for isolated test widgets.
  static WinterColors of(BuildContext context) {
    final ext = Theme.of(context).extension<WinterColors>();
    if (ext != null) return ext;
    final brightness = Theme.of(context).brightness;
    final isWinter = AppThemeController.isWinterTheme.value;
    if (isWinter) {
      return brightness == Brightness.light ? light : dark;
    }
    return brightness == Brightness.light ? defaultLight : defaultDark;
  }

  /// Resolves the active palette directly from mode flags.
  static WinterColors resolve({required bool isWinter, required bool isDark}) {
    if (isWinter) {
      return isDark ? dark : light;
    }
    return isDark ? defaultDark : defaultLight;
  }

  /// Accent color for pine/secondary badges that stays AA-legible on surfaces.
  Color get secondaryText =>
      isDark ? (isWinter ? const Color(0xFF5CD68D) : primary) : secondary;

  /// Accent color for ice-blue highlights/icons.
  Color get iceHighlight =>
      isDark ? iceBlue : (isWinter ? const Color(0xFF2B6E78) : iceBlue);

  /// Primary highlight (subtle tint for selected chips/pills).
  Color get primarySurface =>
      primary.withValues(alpha: isDark ? 0.20 : 0.12);

  /// Secondary highlight tint.
  Color get secondarySurface =>
      secondary.withValues(alpha: isDark ? 0.20 : 0.12);

  @override
  WinterColors copyWith({
    bool? isWinter,
    bool? isDark,
    Color? backgroundDeep,
    Color? backgroundGradientEnd,
    Color? surface,
    Color? surfaceSolid,
    Color? card,
    Color? cardElevated,
    Color? drawerBg,
    Color? primary,
    Color? primaryHover,
    Color? onPrimary,
    Color? secondary,
    Color? onSecondary,
    Color? accentGold,
    Color? accentGoldText,
    Color? iceBlue,
    Color? border,
    Color? borderStrong,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? error,
    Color? success,
    Color? warning,
    Color? appBarStart,
    Color? appBarEnd,
    Color? bannerOverlayTop,
    Color? bannerOverlayBottom,
    Color? codeBackground,
    Color? codeBorder,
    Color? codeText,
    Color? codeKeyword,
    Color? codeString,
    Color? codeNumber,
    Color? codeComment,
  }) {
    return WinterColors(
      isWinter: isWinter ?? this.isWinter,
      isDark: isDark ?? this.isDark,
      backgroundDeep: backgroundDeep ?? this.backgroundDeep,
      backgroundGradientEnd:
          backgroundGradientEnd ?? this.backgroundGradientEnd,
      surface: surface ?? this.surface,
      surfaceSolid: surfaceSolid ?? this.surfaceSolid,
      card: card ?? this.card,
      cardElevated: cardElevated ?? this.cardElevated,
      drawerBg: drawerBg ?? this.drawerBg,
      primary: primary ?? this.primary,
      primaryHover: primaryHover ?? this.primaryHover,
      onPrimary: onPrimary ?? this.onPrimary,
      secondary: secondary ?? this.secondary,
      onSecondary: onSecondary ?? this.onSecondary,
      accentGold: accentGold ?? this.accentGold,
      accentGoldText: accentGoldText ?? this.accentGoldText,
      iceBlue: iceBlue ?? this.iceBlue,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      divider: divider ?? this.divider,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      error: error ?? this.error,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      appBarStart: appBarStart ?? this.appBarStart,
      appBarEnd: appBarEnd ?? this.appBarEnd,
      bannerOverlayTop: bannerOverlayTop ?? this.bannerOverlayTop,
      bannerOverlayBottom: bannerOverlayBottom ?? this.bannerOverlayBottom,
      codeBackground: codeBackground ?? this.codeBackground,
      codeBorder: codeBorder ?? this.codeBorder,
      codeText: codeText ?? this.codeText,
      codeKeyword: codeKeyword ?? this.codeKeyword,
      codeString: codeString ?? this.codeString,
      codeNumber: codeNumber ?? this.codeNumber,
      codeComment: codeComment ?? this.codeComment,
    );
  }

  @override
  WinterColors lerp(covariant ThemeExtension<WinterColors>? other, double t) {
    if (other is! WinterColors) return this;
    return WinterColors(
      isWinter: t < 0.5 ? isWinter : other.isWinter,
      isDark: t < 0.5 ? isDark : other.isDark,
      backgroundDeep: Color.lerp(backgroundDeep, other.backgroundDeep, t)!,
      backgroundGradientEnd: Color.lerp(
        backgroundGradientEnd,
        other.backgroundGradientEnd,
        t,
      )!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSolid: Color.lerp(surfaceSolid, other.surfaceSolid, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardElevated: Color.lerp(cardElevated, other.cardElevated, t)!,
      drawerBg: Color.lerp(drawerBg, other.drawerBg, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryHover: Color.lerp(primaryHover, other.primaryHover, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      accentGold: Color.lerp(accentGold, other.accentGold, t)!,
      accentGoldText: Color.lerp(accentGoldText, other.accentGoldText, t)!,
      iceBlue: Color.lerp(iceBlue, other.iceBlue, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      error: Color.lerp(error, other.error, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      appBarStart: Color.lerp(appBarStart, other.appBarStart, t)!,
      appBarEnd: Color.lerp(appBarEnd, other.appBarEnd, t)!,
      bannerOverlayTop: Color.lerp(
        bannerOverlayTop,
        other.bannerOverlayTop,
        t,
      )!,
      bannerOverlayBottom: Color.lerp(
        bannerOverlayBottom,
        other.bannerOverlayBottom,
        t,
      )!,
      codeBackground: Color.lerp(codeBackground, other.codeBackground, t)!,
      codeBorder: Color.lerp(codeBorder, other.codeBorder, t)!,
      codeText: Color.lerp(codeText, other.codeText, t)!,
      codeKeyword: Color.lerp(codeKeyword, other.codeKeyword, t)!,
      codeString: Color.lerp(codeString, other.codeString, t)!,
      codeNumber: Color.lerp(codeNumber, other.codeNumber, t)!,
      codeComment: Color.lerp(codeComment, other.codeComment, t)!,
    );
  }
}

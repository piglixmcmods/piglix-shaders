import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme/winter/winter_colors.dart';

/// Global application theme & festive effects controller providing instant
/// runtime reactivity across all screens without restarting.
class AppThemeController {
  static const String _kDarkModeKey = 'app_theme_dark';
  static const String _kWinterThemeKey = 'app_theme_winter';
  static const String _kFestiveEffectsKey = 'app_festive_effects';

  static final ValueNotifier<bool> isDarkMode = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> isWinterTheme = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> festiveEffectsEnabled = ValueNotifier<bool>(
    true,
  );

  /// Set true during shader compilation or heavy preview scrubbing so
  /// decorative background animations pause automatically.
  static final ValueNotifier<bool> isShaderBusy = ValueNotifier<bool>(false);

  static bool get isDark => isDarkMode.value;
  static bool get isWinter => isWinterTheme.value;
  static bool get festiveEnabled => festiveEffectsEnabled.value;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedDark = prefs.getBool(_kDarkModeKey);
      if (savedDark != null) {
        isDarkMode.value = savedDark;
      }
      final savedWinter = prefs.getBool(_kWinterThemeKey);
      if (savedWinter != null) {
        isWinterTheme.value = savedWinter;
      }
      final savedFestive = prefs.getBool(_kFestiveEffectsKey);
      if (savedFestive != null) {
        festiveEffectsEnabled.value = savedFestive;
      }
    } catch (_) {}
  }

  static void toggleTheme() {
    isDarkMode.value = !isDarkMode.value;
    unawaited(_persistBool(_kDarkModeKey, isDarkMode.value));
  }

  static void setDark() {
    isDarkMode.value = true;
    unawaited(_persistBool(_kDarkModeKey, true));
  }

  static void setLight() {
    isDarkMode.value = false;
    unawaited(_persistBool(_kDarkModeKey, false));
  }

  static void toggleWinterTheme() {
    setWinterTheme(!isWinterTheme.value);
  }

  static void setWinterTheme(bool enabled) {
    if (isWinterTheme.value == enabled) return;
    isWinterTheme.value = enabled;
    unawaited(_persistBool(_kWinterThemeKey, enabled));
  }

  static void toggleFestiveEffects() {
    setFestiveEffects(!festiveEffectsEnabled.value);
  }

  static void setFestiveEffects(bool enabled) {
    if (festiveEffectsEnabled.value == enabled) return;
    festiveEffectsEnabled.value = enabled;
    unawaited(_persistBool(_kFestiveEffectsKey, enabled));
  }

  static void setShaderBusy(bool busy) {
    if (isShaderBusy.value == busy) return;
    isShaderBusy.value = busy;
  }

  static Future<void> _persistBool(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }
}

/// Dynamic palette adapter preserving compatibility for callers that construct
/// `AppPalette(isDark)` while delegating tokens to [WinterColors].
class AppPalette {
  final bool isDark;
  final bool isWinter;

  AppPalette(this.isDark, {bool? isWinter})
    : isWinter = isWinter ?? AppThemeController.isWinterTheme.value;

  WinterColors get _c =>
      WinterColors.resolve(isWinter: isWinter, isDark: isDark);

  Color get bg => _c.backgroundDeep;
  Color get surface => _c.surface;
  Color get card => _c.card;
  Color get cardElevated => _c.cardElevated;
  Color get border => _c.border;
  Color get borderMuted => _c.divider;
  Color get primary => _c.primary;
  Color get primaryDim => _c.primaryHover;
  Color get primaryGlow =>
      (_c.isWinter ? _c.accentGold : _c.primary).withValues(alpha: 0.35);
  Color get textPrimary => _c.textPrimary;
  Color get textSecondary => _c.textSecondary;
  Color get textMuted => _c.textMuted;
  Color get divider => _c.divider;
  Color get inputBg => _c.surfaceSolid;
  Color get drawerBg => _c.drawerBg;
  Color get bannerOverlayTop => _c.bannerOverlayTop;
  Color get bannerOverlayBottom => _c.bannerOverlayBottom;
}

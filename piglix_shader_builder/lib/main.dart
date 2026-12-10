import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'new_ui.dart';
import 'theme/winter/winter.dart';
import 'theme_controller.dart';
import 'my_shaders_screen.dart';
import 'analytics_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Centralized Framework Error Handling (Prevents uncaught runtime crashes)
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    if (kDebugMode) {
      debugPrint('[Piglix-Error] ${details.exceptionAsString()}');
    }
  };

  // Centralized Platform Asynchronous Error Handling
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) {
      debugPrint('[Piglix-AsyncError] $error\n$stack');
    }
    return true; // Handled gracefully
  };

  // Safe Production Fallback for layout errors (Replaces default gray/red screen)
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final c = WinterColors.resolve(
      isWinter: AppThemeController.isWinter,
      isDark: AppThemeController.isDark,
    );
    return Material(
      color: c.backgroundDeep,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.shield_outlined,
                color: c.primary,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                'SHADER ENGINE NOTICE',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                details.exceptionAsString(),
                style: TextStyle(color: c.textSecondary, fontSize: 11),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  };

  // Render the home screen immediately without blocking on I/O, Firebase, or orientation locks.
  runApp(const PiglixProApp());
  unawaited(_initStartupServices());
}

Future<void> _initStartupServices() async {
  if (!kIsWeb) {
    try {
      final view = PlatformDispatcher.instance.views.firstOrNull;
      final shortestSide = view == null
          ? 0.0
          : view.physicalSize.shortestSide / view.devicePixelRatio;
      if (shortestSide > 0 && shortestSide < 600) {
        unawaited(
          SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
            DeviceOrientation.portraitDown,
          ]),
        );
      }
    } catch (_) {}
  }

  unawaited(AppThemeController.init());
  unawaited(AnalyticsService.init());
  unawaited(UserShaderStore.init());
}

class PiglixProApp extends StatelessWidget {
  const PiglixProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppThemeController.isDarkMode,
        AppThemeController.isWinterTheme,
        AppThemeController.festiveEffectsEnabled,
      ]),
      builder: (context, _) {
        final isDark = AppThemeController.isDarkMode.value;
        final isWinter = AppThemeController.isWinterTheme.value;
        final lightTheme = WinterTheme.build(isWinter: isWinter, isDark: false);
        final darkTheme = WinterTheme.build(isWinter: isWinter, isDark: true);
        final activeTheme = isDark ? darkTheme : lightTheme;

        return MaterialApp(
          title: 'Shader Generator for MCPE',
          debugShowCheckedModeBanner: false,
          navigatorObservers: [
            if (AnalyticsService.observer != null) AnalyticsService.observer!,
          ],
          themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
          theme: lightTheme,
          darkTheme: darkTheme,
          builder: (context, child) {
            final disableAnim =
                MediaQuery.maybeDisableAnimationsOf(context) ?? false;
            return AnimatedTheme(
              data: activeTheme,
              duration: disableAnim
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const PiglixHomeScreen(),
        );
      },
    );
  }
}

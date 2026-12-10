import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/main.dart';
import 'package:piglix_shader_builder/new_ui.dart';
import 'package:piglix_shader_builder/theme/winter/winter.dart';
import 'package:piglix_shader_builder/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppThemeController.isDarkMode.value = true;
    AppThemeController.isWinterTheme.value = true;
    AppThemeController.festiveEffectsEnabled.value = true;
    AppThemeController.setShaderBusy(false);
  });

  group('Winter Theme System & Runtime Toggle Tests', () {
    test('WinterTheme builds Material 3 ThemeData with WinterColors extension', () {
      final dark = WinterTheme.winterDark();
      expect(dark.useMaterial3, isTrue);
      expect(dark.brightness, Brightness.dark);
      final darkExt = dark.extension<WinterColors>();
      expect(darkExt, isNotNull);
      expect(darkExt!.backgroundDeep, const Color(0xFF0B1426));
      expect(darkExt.primary, const Color(0xFFD62839));
      expect(darkExt.secondary, const Color(0xFF2E8B57));
      expect(darkExt.accentGold, const Color(0xFFFFD166));
      expect(darkExt.iceBlue, const Color(0xFFA8DADC));

      final light = WinterTheme.winterLight();
      expect(light.useMaterial3, isTrue);
      expect(light.brightness, Brightness.light);
      final lightExt = light.extension<WinterColors>();
      expect(lightExt, isNotNull);
      expect(lightExt!.backgroundDeep, const Color(0xFFF2F8FF));
      expect(lightExt.surfaceSolid, const Color(0xFFFFFFFF));

      final defDark = WinterTheme.defaultDark();
      expect(defDark.extension<WinterColors>()!.isWinter, isFalse);
    });

    test('AppThemeController persists theme and festive toggles to SharedPreferences', () async {
      AppThemeController.setWinterTheme(false);
      AppThemeController.setLight();
      AppThemeController.setFestiveEffects(false);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Reset in-memory values and reload from SharedPreferences
      AppThemeController.isWinterTheme.value = true;
      AppThemeController.isDarkMode.value = true;
      AppThemeController.festiveEffectsEnabled.value = true;
      await AppThemeController.init();

      expect(AppThemeController.isWinterTheme.value, isFalse);
      expect(AppThemeController.isDarkMode.value, isFalse);
      expect(AppThemeController.festiveEffectsEnabled.value, isFalse);
    });

    testWidgets(
      'PiglixProApp renders Winter snowfall/lights on Home and reacts to runtime toggles',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(const PiglixProApp());
        await tester.pump();

        expect(find.byType(PiglixHomeScreen), findsOneWidget);
        expect(find.byType(WinterSnowfallOverlay), findsOneWidget);
        expect(find.byType(WinterStringLightsBar), findsOneWidget);

        // Toggle Festive Effects off -> snowfall & lights disappear immediately
        AppThemeController.setFestiveEffects(false);
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.descendant(
            of: find.byType(WinterSnowfallOverlay),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(WinterStringLightsBar),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );

        // Toggle back on, switch to Default theme -> Winter overlays removed
        AppThemeController.setFestiveEffects(true);
        AppThemeController.setWinterTheme(false);
        await tester.pumpAndSettle();
        expect(find.byType(WinterSnowfallOverlay), findsNothing);
        expect(find.byType(WinterStringLightsBar), findsNothing);

        // Switch back to Winter Frosty Day (light) -> overlays return cleanly
        AppThemeController.setWinterTheme(true);
        AppThemeController.setLight();
        await tester.pumpAndSettle();
        expect(find.byType(WinterSnowfallOverlay), findsOneWidget);
        expect(find.byType(WinterStringLightsBar), findsOneWidget);
      },
    );

    testWidgets('WinterSnowfallOverlay hides when Reduce Motion is enabled', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(body: WinterSnowfallOverlay(allowInTests: true)),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(WinterSnowfallOverlay),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    });
  });
}

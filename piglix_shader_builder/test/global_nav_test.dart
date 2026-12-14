import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/vv_global_nav_bar.dart';
import 'package:piglix_shader_builder/shader_presets.dart';
import 'package:piglix_shader_builder/my_shaders_screen.dart';
import 'package:piglix_shader_builder/vv_shader_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Shared Global Navigation Bar Tests', () {
    testWidgets(
      'VvGlobalBottomNav renders HOME, BUILDER, AI (center), SAVED, PRESETS without SETTINGS',
      (tester) async {
        var homeTapped = false;
        var builderTapped = false;
        var aiTapped = false;
        var savedTapped = false;
        var presetsTapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: VvGlobalBottomNav(
                currentTab: VvNavTab.home,
                onOpenHome: () => homeTapped = true,
                onOpenBuilder: () => builderTapped = true,
                onOpenAi: () => aiTapped = true,
                onOpenSaved: () => savedTapped = true,
                onOpenPresets: () => presetsTapped = true,
              ),
            ),
          ),
        );

        // Check new 5 labels exist and old GALLERY / SETTINGS do not
        expect(find.text('HOME'), findsOneWidget);
        expect(find.text('BUILDER'), findsOneWidget);
        expect(find.text('AI'), findsOneWidget);
        expect(find.text('SAVED'), findsOneWidget);
        expect(find.text('PRESETS'), findsOneWidget);
        expect(find.text('GALLERY'), findsNothing);
        expect(find.text('SETTINGS'), findsNothing);

        // Verify AI is horizontally centered between BUILDER and SAVED
        final aiCenter = tester.getCenter(find.text('AI')).dx;
        final homeCenter = tester.getCenter(find.text('HOME')).dx;
        final presetsCenter = tester.getCenter(find.text('PRESETS')).dx;
        expect(aiCenter, greaterThan(homeCenter));
        expect(aiCenter, lessThan(presetsCenter));

        // Tap tabs
        await tester.tap(find.text('HOME'));
        expect(homeTapped, isTrue);

        await tester.tap(find.text('BUILDER'));
        expect(builderTapped, isTrue);

        await tester.tap(find.text('AI'));
        expect(aiTapped, isTrue);

        await tester.tap(find.text('SAVED'));
        expect(savedTapped, isTrue);

        await tester.tap(find.text('PRESETS'));
        expect(presetsTapped, isTrue);
      },
    );

    test('FastNavRoute has smooth 220ms forward / 180ms reverse durations', () {
      final route = FastNavRoute(child: const SizedBox());
      expect(route.transitionDuration, const Duration(milliseconds: 220));
      expect(
        route.reverseTransitionDuration,
        const Duration(milliseconds: 180),
      );
    });

    testWidgets('Presets screen contains shared bottom nav and drawer key', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(home: ShaderPresetsScreen(onSelectPreset: (_) {})),
      );
      await tester.pump();

      expect(find.byType(VvGlobalBottomNav), findsOneWidget);
      expect(find.text('AI'), findsOneWidget);
      expect(find.text('SAVED'), findsOneWidget);
      expect(find.text('PRESETS'), findsWidgets);

      // Verify category counters and featured banner are removed
      expect(find.text('CATEGORIES'), findsNothing);
      expect(find.text('★ FEATURED'), findsNothing);

      // Verify filter tabs exist and can be tapped
      expect(find.text('ALL'), findsOneWidget);
      expect(find.text('POPULAR'), findsOneWidget);
      await tester.tap(find.text('POPULAR'));
      await tester.pumpAndSettle();
    });

    testWidgets(
      'Saved screen contains shared bottom nav with SAVED and AI tabs',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pump();

        expect(find.byType(AppBar), findsOneWidget);
        expect(find.text('MY SHADERS'), findsOneWidget);
        expect(find.byType(VvGlobalBottomNav), findsOneWidget);
        expect(find.text('SAVED'), findsWidgets);
        expect(find.text('AI'), findsOneWidget);
        expect(find.text('GALLERY'), findsNothing);
        expect(find.text('SETTINGS'), findsNothing);
      },
    );

    testWidgets(
      'VvGlobalBottomNav uses uniform AI active box width and vibrant HOME/BUILDER/AI icons',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              bottomNavigationBar: VvGlobalBottomNav(currentTab: VvNavTab.ai),
            ),
          ),
        );

        final homeIcon = tester.widget<Icon>(find.byIcon(Icons.home_rounded));
        final builderIcon = tester.widget<Icon>(
          find.byIcon(Icons.inventory_2_rounded),
        );
        final aiIcon = tester.widget<Icon>(
          find.byIcon(Icons.auto_fix_high_rounded),
        );
        expect(homeIcon.color, const Color(0xFF4ADE80));
        expect(builderIcon.color, const Color(0xFFF59E0B));
        expect(aiIcon.color, Colors.black);

        final aiPillClip = find
            .ancestor(of: find.text('AI'), matching: find.byType(ClipPath))
            .first;
        expect(tester.getSize(aiPillClip).width, greaterThanOrEqualTo(62.0));
      },
    );

    testWidgets(
      'Manual ShaderEditorScreen includes shared bottom nav bar and removes top Home button',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Manual Nav Test',
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('vv_home_btn')), findsNothing);
        expect(find.byKey(const Key('vv_ai_studio_btn')), findsNothing);
        expect(find.byType(VvGlobalBottomNav), findsOneWidget);
        expect(find.text('BUILDER'), findsOneWidget);
        expect(find.text('AI'), findsOneWidget);
        expect(find.text('SAVED'), findsOneWidget);
      },
    );

    testWidgets(
      'VvGlobalBottomNav hides cleanly instead of rising when software keyboard opens',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);

        // 1. Scaffold with bottomNavigationBar (ShaderEditorScreen style)
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SizedBox.expand(),
              bottomNavigationBar: VvGlobalBottomNav(currentTab: VvNavTab.home),
            ),
          ),
        );
        expect(find.text('HOME'), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        expect(find.text('HOME'), findsNothing);
        expect(find.text('BUILDER'), findsNothing);
        expect(find.text('AI'), findsNothing);

        tester.view.resetViewInsets();
        await tester.pump();
        expect(find.text('HOME'), findsOneWidget);

        // 2. Body-placed VvGlobalBottomNav inside Scaffold (Saved/Home style where Scaffold strips MediaQuery viewInsets)
        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pump();
        expect(find.text('SAVED'), findsWidgets);
        expect(find.text('AI'), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pump();
        expect(find.text('AI'), findsNothing);

        tester.view.resetViewInsets();
        await tester.pump();
        expect(find.text('AI'), findsOneWidget);
      },
    );
  });
}

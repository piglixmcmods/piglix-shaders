import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/piglix_scenes.dart';
import 'package:piglix_shader_builder/preview_motion_controller.dart';
import 'package:piglix_shader_builder/vv_config.dart';
import 'package:piglix_shader_builder/vv_draft_store.dart';
import 'package:piglix_shader_builder/vv_generator.dart';
import 'package:piglix_shader_builder/vv_shader_editor.dart';
import 'package:piglix_shader_builder/vv_tab_previews.dart';

void main() {
  group('PreviewMotionController unit tests', () {
    test(
      'pauses on drag until 500ms idle, off-screen tab, tab swipe, background, reduce-motion, and low tier',
      () async {
        final ctrl = PreviewMotionController(uiTier: PreviewUiTier.high);
        addTearDown(ctrl.dispose);

        expect(ctrl.shouldAnimateForTab(0), isTrue);
        expect(ctrl.shouldAnimateForTab(1), isFalse); // off-screen tab

        ctrl.beginDrag();
        expect(ctrl.shouldAnimateForTab(0), isFalse);

        ctrl.endDrag();
        expect(ctrl.shouldAnimateForTab(0), isFalse); // cooling down

        await Future<void>.delayed(const Duration(milliseconds: 560));
        expect(ctrl.shouldAnimateForTab(0), isTrue);

        ctrl.setTabAnimating(true);
        expect(ctrl.shouldAnimateForTab(0), isFalse);
        ctrl.setTabAnimating(false);
        expect(ctrl.shouldAnimateForTab(0), isTrue);

        ctrl.setAppResumed(false);
        expect(ctrl.shouldAnimateForTab(0), isFalse);
        ctrl.setAppResumed(true);
        expect(ctrl.shouldAnimateForTab(0), isTrue);

        ctrl.setReduceMotion(true);
        expect(ctrl.shouldAnimateForTab(0), isFalse);
        ctrl.setReduceMotion(false);
        expect(ctrl.shouldAnimateForTab(0), isTrue);

        ctrl.setUiTier(PreviewUiTier.mid);
        expect(ctrl.minFrameIntervalMs, 33); // 30fps cap
        expect(ctrl.shouldAnimateForTab(0), isTrue);

        ctrl.setUiTier(PreviewUiTier.low);
        expect(ctrl.shouldAnimateForTab(0), isFalse); // static on low tier
      },
    );
  });

  group('Preview ticker pause/resume integration tests', () {
    testWidgets(
      'VVSkyPreviewBanner ticker ticks when idle, stops during drag, and resumes after 500ms idle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(640, 1150);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Motion Test',
              previewUiTier: PreviewUiTier.high,
              allowPreviewTickerInTests: true,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final bannerFinder = find.byType(VVSkyPreviewBanner);
        expect(bannerFinder, findsOneWidget);
        final scope = tester.widget<PreviewMotionScope>(
          find.byType(PreviewMotionScope),
        );
        expect(scope.controller.shouldAnimateForTab(0), isTrue);

        // Helper reading current CustomPaint painter motion phase
        double readSkyMotion() {
          final cp = tester.widget<CustomPaint>(
            find
                .descendant(
                  of: bannerFinder,
                  matching: find.byWidgetPredicate(
                    (w) =>
                        w is CustomPaint &&
                        w.painter != null &&
                        w.painter is! VVPixelatedCardPainter,
                  ),
                )
                .first,
          );
          return (cp.painter as dynamic).motion as double;
        }

        final m0 = readSkyMotion();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 120));
        final m1 = readSkyMotion();
        expect(m1, greaterThan(m0)); // actively animating when idle

        // Start slider drag -> pauses immediately
        final sliderFinder = find.byType(Slider).first;
        await tester.ensureVisible(sliderFinder);
        await tester.pump();
        final box = tester.getRect(sliderFinder);
        final gesture = await tester.startGesture(
          Offset(box.left + box.width * 0.25, box.center.dy),
        );
        await tester.pump();
        await gesture.moveBy(const Offset(32, 0));
        await tester.pump();
        expect(scope.controller.isDragging, isTrue);
        expect(scope.controller.shouldAnimateForTab(0), isFalse);

        final mDragStart = readSkyMotion();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 150));
        final mDragDuring = readSkyMotion();
        expect(mDragDuring, equals(mDragStart)); // stopped while dragging

        // Release slider -> still paused during 500ms cooldown
        await gesture.up();
        await tester.pump();
        expect(scope.controller.isDragCoolingDown, isTrue);
        expect(scope.controller.shouldAnimateForTab(0), isFalse);

        // Wait past 500ms idle -> resumes animating
        await tester.pump(const Duration(milliseconds: 550));
        expect(scope.controller.isDragCoolingDown, isFalse);
        expect(scope.controller.shouldAnimateForTab(0), isTrue);

        await tester.pump(const Duration(milliseconds: 150));
        await tester.pump(const Duration(milliseconds: 150));
        final mResumed = readSkyMotion();
        expect(mResumed, greaterThan(mDragDuring));
      },
    );

    testWidgets(
      'PiglixSceneView ticker pauses during drag and resumes after 500ms idle on Tab 6',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(640, 1150);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Motion Test Tab 6',
              initialTabIndex: 6,
              previewUiTier: PreviewUiTier.high,
              allowPreviewTickerInTests: true,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final scope = tester.widget<PreviewMotionScope>(
          find.byType(PreviewMotionScope),
        );
        expect(scope.controller.shouldAnimateForTab(6), isTrue);
        expect(find.byType(PiglixSceneView), findsOneWidget);

        final sliderFinder = find.byType(Slider).first;
        final box = tester.getRect(sliderFinder);
        final gesture = await tester.startGesture(
          Offset(box.left + box.width * 0.2, box.center.dy),
        );
        await tester.pump();
        await gesture.moveBy(const Offset(24, 0));
        await tester.pump();
        expect(scope.controller.shouldAnimateForTab(6), isFalse);

        await gesture.up();
        await tester.pump();
        expect(scope.controller.shouldAnimateForTab(6), isFalse);

        await tester.pump(const Duration(milliseconds: 550));
        expect(scope.controller.shouldAnimateForTab(6), isTrue);
      },
    );

    testWidgets(
      'Step 4: PiglixSceneView throttles 60 drag ticks to <= 16 compiles & runs final compile on drag end',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(640, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Compile Throttle Test',
              initialTabIndex: 6,
            ),
          ),
        );
        await tester.pumpAndSettle();

        PiglixSceneView.debugCompileCount = 0;

        final sliderFinder = find.byType(Slider).first;
        final box = tester.getRect(sliderFinder);
        final gesture = await tester.startGesture(
          Offset(box.left + box.width * 0.10, box.center.dy),
        );
        await tester.pump();
        final sweepDx = (box.width * 0.80) / 60.0;
        for (var i = 0; i < 60; i++) {
          await gesture.moveBy(Offset(sweepDx, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        final midDragCompiles = PiglixSceneView.debugCompileCount;
        expect(midDragCompiles, lessThanOrEqualTo(16));

        await gesture.up();
        await tester.pumpAndSettle();
        final finalCompiles = PiglixSceneView.debugCompileCount;
        expect(finalCompiles, greaterThanOrEqualTo(midDragCompiles));
        expect(finalCompiles, lessThanOrEqualTo(17));
      },
    );

    testWidgets(
      'Step 6: 360x800 bottom bar zero overflow, no-op drag skips undo, Block Lights avoids translucent Opacity, validation/export parity',
      (WidgetTester tester) async {
        // 1. 360x800 bottom bar overflow check on Tab 8 (Back + GENERATE .MCPACK)
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Step 6 BottomBar 360px',
              initialTabIndex: 8,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('GENERATE .MCPACK'), findsOneWidget);
        expect(find.text('Back'), findsOneWidget);

        // Switch to wider Ahem-safe size for body content tests on Tabs 1 & 6
        tester.view.physicalSize = const Size(640, 900);
        await tester.pumpAndSettle();

        // 2. Tab 1 Block Lights has zero translucent Opacity widgets (no saveLayer)
        final tab1 = find.byKey(const Key('vv_tab_1'));
        await tester.ensureVisible(tab1);
        await tester.tap(tab1);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Block Lights'));
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity > 0.0 && w.opacity < 1.0,
          ),
          findsNothing,
        );

        // 3. No-op drag release does not push to _undoHistory
        final tab6 = find.byKey(const Key('vv_tab_6'));
        await tester.ensureVisible(tab6);
        await tester.tap(tab6);
        await tester.pumpAndSettle();

        final undoBtn = tester.widget<IconButton>(
          find.byKey(const Key('vv_undo_btn')),
        );
        expect(undoBtn.onPressed, isNull);

        final slider = find.byType(Slider).first;
        final box = tester.getRect(slider);
        final start = Offset(box.left + 24, box.center.dy);
        final g = await tester.startGesture(start);
        await tester.pump();
        await g.moveBy(const Offset(60, 0));
        await tester.pump();
        // Drag back past min -> snaps to initial value (0.0 -> no-op release)
        await g.moveBy(const Offset(-300, 0));
        await tester.pump();
        await g.up();
        await tester.pumpAndSettle();

        final undoAfterNoOp = tester.widget<IconButton>(
          find.byKey(const Key('vv_undo_btn')),
        );
        expect(undoAfterNoOp.onPressed, isNull);

        // 4. configsEqual & validation deterministic check
        const baseCfg = VVShaderConfig(packName: 'Parity Pack');
        final sameCfg = baseCfg.copyWith(packName: 'Parity Pack');
        final diffCfg = baseCfg.copyWith(activeMood: 'vibrant');
        expect(EditorDraftStore.configsEqual(baseCfg, sameCfg), isTrue);
        expect(EditorDraftStore.configsEqual(baseCfg, diffCfg), isFalse);
        expect(validateConfig(baseCfg).isValid, isTrue);
      },
    );
  });
}

// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/piglix_scenes.dart';
import 'package:piglix_shader_builder/vv_editor_widgets.dart';
import 'package:piglix_shader_builder/vv_shader_editor.dart';
import 'package:piglix_shader_builder/vv_tab_previews.dart';

void main() {
  Future<void> pumpPhoneEditor(
    WidgetTester tester, {
    Size size = const Size(480, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: ShaderEditorScreen(
          uploadedShaderBytes: null,
          uploadedShaderName: null,
          uploadedLogoBytes: null,
          shaderName: 'Perf Probe Pack',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> selectTab(WidgetTester tester, int index) async {
    final tab = find.byKey(Key('vv_tab_$index'));
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();
  }

  Set<Element> snapshotElements(WidgetTester tester) {
    final set = <Element>{};
    void visit(Element e) {
      set.add(e);
      e.visitChildren(visit);
    }

    final root = tester.binding.rootElement;
    if (root != null) visit(root);
    return set;
  }

  Map<String, int> countWidgetTypes(Iterable<Element> elements) {
    final counts = <String, int>{};
    for (final el in elements) {
      final name = el.widget.runtimeType.toString();
      counts[name] = (counts[name] ?? 0) + 1;
    }
    return counts;
  }

  testWidgets(
    'Probe 1 & 2: 60 slider drag ticks rebuild counts (Tab 0 & Tab 6)',
    (WidgetTester tester) async {
      await pumpPhoneEditor(tester);

      final prevHook = debugOnRebuildDirtyWidget;
      addTearDown(() => debugOnRebuildDirtyWidget = prevHook);

      Future<({int total, Map<String, int> byType})> run60TickDrag(
        String label,
      ) async {
        // Pick a continuous slider (divisions == null) if present, else first
        final allSliders = find.byType(Slider).evaluate().toList();
        Finder sliderFinder = find.byType(Slider).first;
        for (final el in allSliders) {
          final s = el.widget as Slider;
          if (s.divisions == null || s.divisions! >= 100) {
            sliderFinder = find.byWidget(s);
            break;
          }
        }

        await tester.ensureVisible(sliderFinder);
        await tester.pumpAndSettle();

        final baseline = snapshotElements(tester);
        var totalBuilds = 0;
        var freshMounts = 0;
        final byType = <String, int>{};

        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          totalBuilds++;
          if (!baseline.contains(e)) {
            freshMounts++;
            baseline.add(e);
          }
          final t = e.widget.runtimeType.toString();
          byType[t] = (byType[t] ?? 0) + 1;
        };

        final box = tester.getRect(sliderFinder);
        final start = Offset(box.left + box.width * 0.12, box.center.dy);
        final sweepDx = (box.width * 0.76) / 60.0;
        final gesture = await tester.startGesture(start);
        await tester.pump();

        for (var i = 0; i < 60; i++) {
          await gesture.moveBy(Offset(sweepDx, 0));
          await tester.pump();
        }
        await gesture.up();
        await tester.pumpAndSettle();

        debugOnRebuildDirtyWidget = prevHook;

        print('=== 60-TICK DRAG ($label) ===');
        print(
          'totalElementBuilds=$totalBuilds freshMounts=$freshMounts '
          'rebuildsInPlace=${totalBuilds - freshMounts}',
        );
        for (final key in [
          'ShaderEditorScreen',
          'Scaffold',
          'AppBar',
          'TabBar',
          'Tab',
          'VVPixelBox',
          'ClipPath',
          'VVSkyTimeTab',
          'VVSurfaceTab',
          'VVSectionCard',
          'VVSliderRow',
          'Slider',
          'VVSkyPreviewBanner',
          'VVSurfacePreviewBanner',
          'PiglixSceneView',
          'CustomPaint',
        ]) {
          if (byType.containsKey(key)) {
            print('  $key: ${byType[key]}');
          }
        }
        return (total: totalBuilds, byType: byType);
      }

      final r0 = await run60TickDrag('Tab 0 - VVSkyTimeTab');
      expect(r0.total, lessThanOrEqualTo(2100));
      expect(r0.byType['ShaderEditorScreen'] ?? 0, 0);
      expect(r0.byType['Scaffold'] ?? 0, 0);
      expect(r0.byType['AppBar'] ?? 0, 0);
      expect(r0.byType['TabBar'] ?? 0, 0);
      expect(r0.byType['Tab'] ?? 0, 0);

      await selectTab(tester, 6);
      final r6 = await run60TickDrag('Tab 6 - VVSurfaceTab');
      expect(r6.total, lessThanOrEqualTo(1950));
      expect(r6.byType['ShaderEditorScreen'] ?? 0, 0);
      expect(r6.byType['Scaffold'] ?? 0, 0);
      expect(r6.byType['AppBar'] ?? 0, 0);
      expect(r6.byType['TabBar'] ?? 0, 0);
      expect(r6.byType['Tab'] ?? 0, 0);
    },
  );

  testWidgets(
    'Probe 3 & 4: Tab tap, multi-tab jump, and swipe teardown/rebuild',
    (WidgetTester tester) async {
      await pumpPhoneEditor(tester);

      final prevHook = debugOnRebuildDirtyWidget;
      addTearDown(() => debugOnRebuildDirtyWidget = prevHook);

      Future<({int total, Map<String, int> byType})> measureAction(
        String label,
        Future<void> Function() action,
      ) async {
        final baseline = snapshotElements(tester);
        var totalBuilds = 0;
        var freshMounts = 0;
        final byType = <String, int>{};

        debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
          totalBuilds++;
          if (!baseline.contains(e)) {
            freshMounts++;
            baseline.add(e);
          }
          final t = e.widget.runtimeType.toString();
          byType[t] = (byType[t] ?? 0) + 1;
        };

        await action();
        debugOnRebuildDirtyWidget = prevHook;

        print('=== $label ===');
        print(
          'totalElementBuilds=$totalBuilds freshMounts=$freshMounts '
          'rebuildsInPlace=${totalBuilds - freshMounts}',
        );
        for (final key in [
          'ShaderEditorScreen',
          'Tab',
          'VVPixelBox',
          'ClipPath',
          'VVSkyTimeTab',
          'VVLightShadowsTab',
          'VVFogAirTab',
          'VVWaterTab',
          'VVColorMoodTab',
          'VVSectionCard',
          'VVSliderRow',
          'PiglixSceneView',
          'CustomPaint',
        ]) {
          if (byType.containsKey(key)) {
            print('  $key: ${byType[key]}');
          }
        }
        return (total: totalBuilds, byType: byType);
      }

      final tap01 = await measureAction(
        'Tab Tap: 0 -> 1',
        () => selectTab(tester, 1),
      );
      expect(tap01.total, lessThanOrEqualTo(800));
      expect(tap01.byType['ShaderEditorScreen'] ?? 0, 0);
      expect(tap01.byType['Scaffold'] ?? 0, 0);
      expect(tap01.byType['AppBar'] ?? 0, 0);
      expect(tap01.byType['VVLightShadowsTab'] ?? 0, 1);

      final tap10 = await measureAction(
        'Tab Tap Back: 1 -> 0',
        () => selectTab(tester, 0),
      );
      expect(tap10.total, lessThanOrEqualTo(750));
      expect(tap10.byType['ShaderEditorScreen'] ?? 0, 0);

      final jump04 = await measureAction(
        'Multi-Tab Jump: 0 -> 4',
        () => selectTab(tester, 4),
      );
      expect(jump04.total, lessThanOrEqualTo(850));
      expect(jump04.byType['ShaderEditorScreen'] ?? 0, 0);

      final swipe43 = await measureAction('Tab Swipe: 4 -> 3', () async {
        await tester.drag(find.byType(TabBarView), const Offset(300, 0));
        await tester.pumpAndSettle();
      });
      expect(swipe43.total, lessThanOrEqualTo(780));
      expect(swipe43.byType['ShaderEditorScreen'] ?? 0, 0);
      expect(swipe43.byType['VVColorMoodTab'] ?? 0, 0);
      expect(swipe43.byType['VVWaterTab'] ?? 0, 1);
    },
  );

  testWidgets('Probe 5: Per-tab cost audit across all 9 tabs', (
    WidgetTester tester,
  ) async {
    await pumpPhoneEditor(tester, size: const Size(640, 900));

    print('=== PER-TAB COST AUDIT (640x900) ===');
    for (var i = 0; i < 9; i++) {
      if (i > 0) {
        await selectTab(tester, i);
      }

      final tabViewDesc = find.descendant(
        of: find.byType(TabBarView),
        matching: find.byWidgetPredicate((_) => true),
      );
      final allScreenDesc = find.descendant(
        of: find.byType(ShaderEditorScreen),
        matching: find.byWidgetPredicate((_) => true),
      );

      final tabElements = tabViewDesc.evaluate().toList();
      final screenElements = allScreenDesc.evaluate().toList();

      int pixelBoxesTab = 0;
      int clipPathsTab = 0;
      int pixelShadowsTab = 0;
      int boxShadowsTab = 0;
      int opacityWidgetsTab = 0;
      int opacityTranslucentTab = 0;
      int backdropFiltersTab = 0;
      int shaderMasksTab = 0;
      int colorFilteredTab = 0;
      int piglixScenesAnimate = 0;
      int piglixScenesStatic = 0;
      int skyBanners = 0;
      int sceneArtwork = 0;
      int listViewsTab = 0;

      for (final el in tabElements) {
        final w = el.widget;
        if (w is VVPixelBox) {
          pixelBoxesTab++;
          if (w.hasShadow) pixelShadowsTab++;
        } else if (w is ClipPath) {
          clipPathsTab++;
        } else if (w is Container && w.decoration is BoxDecoration) {
          final dec = w.decoration! as BoxDecoration;
          if (dec.boxShadow != null && dec.boxShadow!.isNotEmpty) {
            boxShadowsTab++;
          }
        } else if (w is DecoratedBox && w.decoration is BoxDecoration) {
          final dec = w.decoration as BoxDecoration;
          if (dec.boxShadow != null && dec.boxShadow!.isNotEmpty) {
            boxShadowsTab++;
          }
        } else if (w is Opacity) {
          opacityWidgetsTab++;
          if (w.opacity > 0.0 && w.opacity < 1.0) {
            opacityTranslucentTab++;
          }
        } else if (w is BackdropFilter) {
          backdropFiltersTab++;
        } else if (w is ShaderMask) {
          shaderMasksTab++;
        } else if (w is ColorFiltered) {
          colorFilteredTab++;
        } else if (w is PiglixSceneView) {
          if (w.animate) {
            piglixScenesAnimate++;
          } else {
            piglixScenesStatic++;
          }
        } else if (w is VVSkyPreviewBanner) {
          skyBanners++;
        } else if (w is VVSceneArtwork) {
          sceneArtwork++;
        } else if (w is ListView) {
          listViewsTab++;
        }
      }

      final screenCounts = countWidgetTypes(screenElements);
      final totalScreenPixelBoxes = screenCounts['VVPixelBox'] ?? 0;
      final totalScreenClipPaths = screenCounts['ClipPath'] ?? 0;

      expect(tabElements.isNotEmpty, isTrue);
      print(
        'Tab $i (${kVVTabMetas[i].label}): '
        'elements=${tabElements.length}, '
        'VVPixelBox=$pixelBoxesTab (screen=$totalScreenPixelBoxes), '
        'ClipPath=$clipPathsTab (screen=$totalScreenClipPaths), '
        'shadows=${pixelShadowsTab + boxShadowsTab} (pixel=$pixelShadowsTab, box=$boxShadowsTab), '
        'Opacity=$opacityWidgetsTab (translucent=$opacityTranslucentTab), '
        'Backdrop=$backdropFiltersTab, ShaderMask=$shaderMasksTab, ColorFiltered=$colorFilteredTab, '
        'SkyBanner=$skyBanners, PiglixScene(anim=$piglixScenesAnimate, static=$piglixScenesStatic), '
        'SceneArt=$sceneArtwork, ListViews=$listViewsTab',
      );
    }
  });
}

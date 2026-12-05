import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/piglix_scenes.dart';
import 'package:piglix_shader_builder/vv_config.dart';
import 'package:piglix_shader_builder/vv_shader_editor.dart';

void main() {
  group('PiglixScenes rendering & animation tests', () {
    testWidgets(
      'All PiglixSceneSpec variants render on hero and square sizes',
      (WidgetTester tester) async {
        final specs = <PiglixSceneSpec>[
          const PiglixSceneSpec.sunlight(),
          const PiglixSceneSpec.sunlight(sunPhase: 1),
          const PiglixSceneSpec.sunlight(sunPhase: 2),
          const PiglixSceneSpec.sunlight(sunPhase: 3),
          const PiglixSceneSpec.cave(),
          const PiglixSceneSpec.blocklights(),
          const PiglixSceneSpec.airfog(),
          const PiglixSceneSpec.weather(),
          const PiglixSceneSpec.underwater(),
          const PiglixSceneSpec.water(
            type: 'tropical',
            clarity: 0.85,
            waveHeight: 0.5,
          ),
          const PiglixSceneSpec.water(
            type: 'ocean',
            clarity: 0.65,
            waveHeight: 0.8,
          ),
          const PiglixSceneSpec.water(
            type: 'deep',
            clarity: 0.4,
            waveHeight: 0.3,
          ),
          const PiglixSceneSpec.water(
            type: 'river',
            clarity: 0.9,
            waveHeight: 0.2,
          ),
          const PiglixSceneSpec.water(
            type: 'swamp',
            clarity: 0.3,
            waveHeight: 0.4,
          ),
          const PiglixSceneSpec.color(mood: 'dynamic'),
          const PiglixSceneSpec.color(
            mood: 'vibrant',
            saturation: 1.4,
            kelvin: 5200,
          ),
          const PiglixSceneSpec.color(mood: 'savanna'),
          const PiglixSceneSpec.color(mood: 'frost', kelvin: 8500),
          const PiglixSceneSpec.color(mood: 'moody'),
          const PiglixSceneSpec.biomes(),
          const PiglixSceneSpec.biomes(focus: 'snowy'),
          const PiglixSceneSpec.biomes(focus: 'plains'),
          const PiglixSceneSpec.biomes(focus: 'desert'),
          const PiglixSceneSpec.biomes(focus: 'jungle'),
          const PiglixSceneSpec.biomes(focus: 'ocean'),
          const PiglixSceneSpec.surface(shininess: 0.0),
          const PiglixSceneSpec.surface(shininess: 0.6),
          const PiglixSceneSpec.surface(shininess: 1.0),
        ];

        for (final spec in specs) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    SizedBox(
                      width: 380,
                      height: 160,
                      child: PiglixSceneView(spec: spec),
                    ),
                    SizedBox(
                      width: 90,
                      height: 99,
                      child: PiglixSceneView(spec: spec, animate: false),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.byType(PiglixSceneView), findsNWidgets(2));
        }
      },
    );

    testWidgets(
      'Reduce motion disables ticker cleanly and spec updates dispose safely',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                width: 360,
                height: 160,
                child: PiglixSceneView(
                  spec: PiglixSceneSpec.water(type: 'swamp'),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                width: 360,
                height: 160,
                child: PiglixSceneView(
                  spec: PiglixSceneSpec.surface(shininess: 0.85),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PiglixSceneView), findsOneWidget);
      },
    );

    testWidgets(
      'ShaderEditorScreen tabs 1..6 render PiglixSceneView previews',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Test VV Pack',
              initialVVConfig: VVShaderConfig(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (int tabIdx = 1; tabIdx <= 6; tabIdx++) {
          final tab = find.byKey(Key('vv_tab_$tabIdx'));
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pumpAndSettle();
          expect(find.byType(PiglixSceneView), findsWidgets);
        }
      },
    );
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/my_shaders_screen.dart';
import 'package:piglix_shader_builder/new_ui.dart';
import 'package:piglix_shader_builder/vv_biomes.dart';
import 'package:piglix_shader_builder/vv_config.dart';
import 'package:piglix_shader_builder/vv_draft_store.dart';
import 'package:piglix_shader_builder/vv_shader_editor.dart'
    show VVCompileProgressDialog;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

  group('EditorDraftStore & Autosave Recovery Tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('piglix_draft_test_');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (call) async {
            if (call.method == 'getApplicationDocumentsDirectory') {
              return '${tempDir.path}/docs';
            }
            if (call.method == 'getTemporaryDirectory') {
              return '${tempDir.path}/tmp';
            }
            return tempDir.path;
          });
      UserShaderStore.resetForTesting();
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, null);
      UserShaderStore.resetForTesting();
      try {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    test(
      'saveDraft and loadDraft roundtrip settings cleanly without pack bytes',
      () async {
        final cfg = VVShaderConfig(
          packName: 'Autosaved Horizon',
          packDescription: 'Draft test pack',
          packVersion: const [2, 1, 0],
          exportTarget: VVExportTarget.modern,
          activeMood: 'vibrant',
          atmosphere: const AtmosphereConfig(rayleighNoon: 4.5, moonGlow: 2.2),
          lighting: const LightingConfig(
            orbitalOffsetDegrees: 145.0,
            shadowStyle: 'blocky_shadows',
          ),
          performance: const PerformanceTierConfig(
            activeTier: PerformanceTier.ultra,
            styleIntensityLite: true,
          ),
          biomeOverrides: const BiomeOverridesConfig(
            groupOverrides: {
              BiomeGroup.ocean: BiomeAppearanceOverride(
                skyColor: Color(0xFF112233),
              ),
            },
          ),
        );

        await EditorDraftStore.saveDraft(cfg, tabIndex: 3);

        final draftFile = File(
          '${tempDir.path}/docs/piglix_saved_shaders/editor_draft.json',
        );
        expect(draftFile.existsSync(), isTrue);
        final rawText = draftFile.readAsStringSync();
        expect(rawText, isNot(contains('baseZipBytes')));

        final loaded = await EditorDraftStore.loadDraft();
        expect(loaded, isNotNull);
        expect(loaded!.tabIndex, 3);
        expect(loaded.config.packName, 'Autosaved Horizon');
        expect(loaded.config.packVersion, [2, 1, 0]);
        expect(loaded.config.exportTarget, VVExportTarget.modern);
        expect(loaded.config.activeMood, 'vibrant');
        expect(loaded.config.atmosphere.rayleighNoon, 4.5);
        expect(loaded.config.lighting.orbitalOffsetDegrees, 145.0);
        expect(loaded.config.lighting.shadowStyle, 'blocky_shadows');
        expect(loaded.config.performance.activeTier, PerformanceTier.ultra);
        expect(loaded.config.performance.styleIntensityLite, isTrue);
        expect(
          loaded
              .config
              .biomeOverrides
              .groupOverrides[BiomeGroup.ocean]
              ?.skyColor
              ?.toARGB32(),
          0xFF112233,
        );

        await EditorDraftStore.clearDraft();
        expect(draftFile.existsSync(), isFalse);
        expect(await EditorDraftStore.loadDraft(), isNull);
      },
    );

    test(
      'loadDraft discards corrupt or mismatched schema versions safely',
      () async {
        final savedDir = Directory('${tempDir.path}/docs/piglix_saved_shaders')
          ..createSync(recursive: true);
        final draftFile = File('${savedDir.path}/editor_draft.json');

        // 1. Corrupt non-JSON payload
        draftFile.writeAsStringSync('{not valid json!!!');
        expect(await EditorDraftStore.loadDraft(), isNull);
        expect(draftFile.existsSync(), isFalse);

        // 2. Legacy / incompatible draftVersion
        draftFile.writeAsStringSync(
          jsonEncode({
            'draftVersion': 999,
            'configVersion': VVShaderConfig.currentVersion,
            'config': {'packName': 'Old Pack'},
          }),
        );
        expect(await EditorDraftStore.loadDraft(), isNull);
        expect(draftFile.existsSync(), isFalse);

        // 3. Incompatible configVersion
        draftFile.writeAsStringSync(
          jsonEncode({
            'draftVersion': EditorDraftStore.currentDraftSchemaVersion,
            'configVersion': 0,
            'config': {'packName': 'Incompatible'},
          }),
        );
        expect(await EditorDraftStore.loadDraft(), isNull);
        expect(draftFile.existsSync(), isFalse);
      },
    );

    testWidgets(
      'Debounced autosave persists edits, PiglixHomeScreen prompts restore, and export cleans up draft',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final savedDir = Directory('${tempDir.path}/docs/piglix_saved_shaders')
          ..createSync(recursive: true);
        File('${savedDir.path}/shaders_manifest.json').writeAsStringSync('[]');

        final manifest = jsonEncode({
          'format_version': 2,
          'header': {
            'name': 'Draft Base',
            'description': 'Draft test',
            'uuid': '4054afec-8939-4586-bdab-e6dc56be1bbd',
            'version': [1, 0, 0],
            'min_engine_version': [1, 21, 0],
          },
          'modules': [
            {
              'type': 'resources',
              'uuid': '7c89f5bc-2234-45e8-9abc-f01234567890',
              'version': [1, 0, 0],
            },
          ],
        });
        final baseBytes = Uint8List.fromList(
          ZipEncoder().encode(
            Archive()..addFile(ArchiveFile.string('manifest.json', manifest)),
          ),
        );

        // 1. Open editor, rename pack to trigger debounced autosave
        await tester.pumpWidget(
          MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: baseBytes,
              uploadedShaderName: 'Draft Base.mcpack',
              uploadedLogoBytes: null,
              shaderName: 'Draft Base',
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byKey(const Key('vv_pack_name_btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          'Crash Recovered Shader',
        );
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        // Advance debounce timer (650ms) and pump real async file write
        final draftFile = File('${savedDir.path}/editor_draft.json');
        await tester.pump(const Duration(milliseconds: 700));
        for (var i = 0; i < 40 && !draftFile.existsSync(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        expect(draftFile.existsSync(), isTrue);

        // 2. Simulate next launch on PiglixHomeScreen -> restore prompt appears
        await tester.pumpWidget(const MaterialApp(home: PiglixHomeScreen()));
        await tester.pump();
        for (
          var i = 0;
          i < 30 && find.text('Restore Unsaved Draft?').evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(find.text('Restore Unsaved Draft?'), findsOneWidget);
        expect(find.textContaining('Crash Recovered Shader'), findsOneWidget);

        await tester.tap(find.text('Restore Draft'));
        await tester.pumpAndSettle();
        expect(find.byType(ShaderEditorScreen), findsOneWidget);
        expect(find.text('Crash Recovered Shader'), findsOneWidget);

        // 3. Successful export cleans up the draft file
        final exportTab = find.byKey(const Key('vv_tab_8'));
        await tester.ensureVisible(exportTab);
        await tester.pump();
        await tester.tap(exportTab);
        await tester.pumpAndSettle();

        await tester.tap(find.text('GENERATE .MCPACK'));
        await tester.pump();
        for (
          var i = 0;
          i < 120 && find.byType(VVCompileProgressDialog).evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();

        expect(find.text('OPEN WITH MINECRAFT'), findsOneWidget);
        expect(draftFile.existsSync(), isFalse);
      },
    );
  });
}

import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/main.dart';
import 'package:piglix_shader_builder/my_shaders_screen.dart';
import 'package:piglix_shader_builder/new_ui.dart';
import 'package:piglix_shader_builder/shader_presets.dart';
import 'package:piglix_shader_builder/vv_config.dart';
import 'package:piglix_shader_builder/vv_generator.dart';
import 'package:piglix_shader_builder/vv_import.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Security & Regression Gate Tests', () {
    test(
      'sanitizeMcpackFileName strips path traversal and unsafe characters',
      () {
        expect(sanitizeMcpackFileName('../../etc/passwd'), 'etc_passwd.mcpack');
        expect(
          sanitizeMcpackFileName(r'..\..\evil\pack.mcpack'),
          'evil_pack.mcpack',
        );
        expect(sanitizeMcpackFileName('   ...   '), 'piglix_shader.mcpack');
        expect(
          sanitizeMcpackFileName('My Shader Pack 1.0'),
          'My Shader Pack 1.0.mcpack',
        );
      },
    );

    test(
      'decodeAndValidateZipBytes rejects traversal paths and oversized payloads',
      () {
        final traversalArchive = Archive()
          ..addFile(ArchiveFile('../escape.txt', 4, utf8.encode('evil')));
        final traversalBytes = ZipEncoder().encode(traversalArchive);
        expect(
          () => decodeAndValidateZipBytes(traversalBytes),
          throwsA(isA<FormatException>()),
        );

        final absArchive = Archive()
          ..addFile(ArchiveFile('/abs/escape.txt', 4, utf8.encode('evil')));
        final absBytes = ZipEncoder().encode(absArchive);
        expect(
          () => decodeAndValidateZipBytes(absBytes),
          throwsA(isA<FormatException>()),
        );

        expect(
          () => decodeAndValidateZipBytes(const <int>[]),
          throwsA(isA<FormatException>()),
        );

        final oversized = Uint8List(kMaxImportZipBytes + 1);
        expect(
          () => decodeAndValidateZipBytes(oversized),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'stripJsonc strips comments and trailing commas without breaking URLs',
      () {
        const raw = '''
      {
        // line comment
        "url": "https://example.com/a//b", /* block comment */
        "arr": [1, 2,],
      }
      ''';
        final decoded = jsonDecode(stripJsonc(raw)) as Map<String, dynamic>;
        expect(decoded['url'], 'https://example.com/a//b');
        expect(decoded['arr'], [1, 2]);
      },
    );

    test(
      'generateLighting & generateDimensionLighting align orbitalOffsetDegrees > 90',
      () {
        const cfg = VVShaderConfig(
          lighting: LightingConfig(orbitalOffsetDegrees: 180.0),
        );
        final compiled = buildArchive(
          Archive(),
          cfg,
          packIconBytes: [0x89, 0x50, 0x4E, 0x47],
          packUuid: '4054afec-8939-4586-bdab-e6dc56be1bbd',
          moduleUuid: '7c89f5bc-2234-45e8-9abc-f01234567890',
        );
        final report = validateArchive(compiled, cfg);
        expect(report.errors, isEmpty);
      },
    );

    test('parseVVPackFromArchive handles malformed JSONC gracefully', () {
      final malformed = Archive()
        ..addFile(ArchiveFile('manifest.json', 4, utf8.encode('{bad')))
        ..addFile(
          ArchiveFile(
            'atmospherics/atmospherics.json',
            5,
            utf8.encode('{nope'),
          ),
        );
      final res = parseVVPackFromArchive(malformed, fallbackName: 'Fallback');
      expect(res.config.packName, 'Fallback');
      expect(res.wasNativeVVPack, isTrue);
    });

    test(
      'UserShaderStore persists atomically and enforces kMaxSavedShaders quota',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'piglix_store_test_',
        );
        const channel = MethodChannel('plugins.flutter.io/path_provider');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'getApplicationDocumentsDirectory') {
                return tempDir.path;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        UserShaderStore.shaders.clear();
        for (var i = 0; i < UserShaderStore.kMaxSavedShaders + 3; i++) {
          await UserShaderStore.addShader(
            name: 'Pack $i',
            bytes: [1, 2, 3, i],
            previewColor: const Color(0xFF22C55E),
          );
        }

        expect(
          UserShaderStore.shaders.length,
          UserShaderStore.kMaxSavedShaders,
        );
        final savedDir = Directory('${tempDir.path}/piglix_saved_shaders');
        final manifestFile = File('${savedDir.path}/shaders_manifest.json');
        expect(manifestFile.existsSync(), isTrue);
        final mcpacks = savedDir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.mcpack'))
            .toList();
        expect(mcpacks.length, UserShaderStore.kMaxSavedShaders);
      },
    );

    testWidgets('Switching Gallery -> Presets preserves Home as root route', (
      tester,
    ) async {
      await tester.pumpWidget(const PiglixProApp());
      await tester.pump();

      expect(
        find.text(
          'Not an official Minecraft product. Not affiliated with Mojang or Microsoft.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('MY SHADERS'));
      await tester.pumpAndSettle();
      expect(find.byType(MyShadersScreen), findsOneWidget);

      await tester.tap(find.text('PRESETS'));
      await tester.pumpAndSettle();
      expect(find.byType(ShaderPresetsScreen), findsOneWidget);

      await tester.tap(find.text('HOME'));
      await tester.pumpAndSettle();
      expect(find.byType(PiglixHomeScreen), findsOneWidget);
    });
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/io_real.dart';
import 'package:piglix_shader_builder/my_shaders_screen.dart';
import 'package:piglix_shader_builder/vv_config.dart';
import 'package:piglix_shader_builder/vv_import.dart';
import 'package:piglix_shader_builder/vv_pack_exporter.dart';
import 'package:piglix_shader_builder/vv_shader_editor.dart';

final class _FakePlatformFile extends PlatformFile {
  @override
  final String name;
  final Uint8List bytes;
  final int? knownLength;
  bool streamReadStarted = false;

  _FakePlatformFile({
    required this.name,
    required this.bytes,
    this.knownLength,
  });

  @override
  Uri get uri => Uri.file('/tmp/$name');

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => knownLength;

  @override
  Future<int?> length() async => knownLength ?? bytes.length;

  @override
  Future<Uint8List> readAsBytes() async {
    streamReadStarted = true;
    return bytes;
  }

  @override
  Stream<Uint8List> readAsByteStream() async* {
    streamReadStarted = true;
    yield bytes;
  }
}

class _FakeFilePickerPlatform extends FilePickerPlatform {
  PlatformFile? nextFile;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    return nextFile;
  }
}

Uint8List _buildMinimalValidMcpack({String packName = 'Test Pack'}) {
  final manifest = jsonEncode({
    'format_version': 2,
    'header': {
      'name': packName,
      'description': 'Test description',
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
  final archive = Archive()
    ..addFile(ArchiveFile.string('manifest.json', manifest));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  const launcherChannel = MethodChannel('com.piglix.shader/launcher');

  group('Streaming Zip & Storage Edge-Case Tests', () {
    test(
      'decodeAndValidateZipBytes blocks forged-header zip bombs mid-decompression',
      () {
        final payload = Uint8List(32768); // highly compressible 32 KB zeros
        final archive = Archive()
          ..addFile(
            ArchiveFile('atmospherics/big.json', payload.length, payload),
          );
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

        // Corrupt uncompressedSize in both Local File Header (offset 22..25)
        // and Central Directory Header to claim only 4 uncompressed bytes.
        final patched = Uint8List.fromList(zipBytes);
        final bd = ByteData.sublistView(patched);
        bd.setUint32(22, 4, Endian.little);
        // Locate Central Directory signature 0x02014b50 and patch its uncompressedSize (+24)
        for (var i = 0; i <= patched.length - 30; i++) {
          if (patched[i] == 0x50 &&
              patched[i + 1] == 0x4b &&
              patched[i + 2] == 0x01 &&
              patched[i + 3] == 0x02) {
            bd.setUint32(i + 24, 4, Endian.little);
            break;
          }
        }

        expect(
          () => decodeAndValidateZipBytes(patched, maxUncompressedBytes: 2048),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'decodeAndValidateZipBytes rejects UNIX symlink entries before decompressing',
      () {
        final archive = Archive()
          ..addFile(ArchiveFile.string('link.txt', '/etc/passwd'));
        final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));
        final patched = Uint8List.fromList(zipBytes);
        final bd = ByteData.sublistView(patched);
        // Ensure versionMadeBy has UNIX creator (3 << 8) and mode >= 0xa000 << 16
        for (var i = 0; i <= patched.length - 46; i++) {
          if (patched[i] == 0x50 &&
              patched[i + 1] == 0x4b &&
              patched[i + 2] == 0x01 &&
              patched[i + 3] == 0x02) {
            bd.setUint16(i + 4, (3 << 8) | 20, Endian.little);
            bd.setUint32(i + 38, 0xa1ff << 16, Endian.little);
            break;
          }
        }

        expect(
          () => decodeAndValidateZipBytes(patched),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('symlink'),
            ),
          ),
        );
      },
    );

    test(
      'readStreamWithLimit rejects oversized knownLength without buffering stream',
      () async {
        var readCalled = false;
        final stream = (() async* {
          readCalled = true;
          yield Uint8List.fromList([1, 2, 3]);
        })();

        await expectLater(
          readStreamWithLimit(
            stream,
            knownLength: 200,
            maxBytes: 100,
            label: 'Archive',
          ),
          throwsA(isA<FormatException>()),
        );
        expect(readCalled, isFalse);

        final chunkedStream = Stream<List<int>>.fromIterable([
          Uint8List(60),
          Uint8List(60),
        ]);
        await expectLater(
          readStreamWithLimit(
            chunkedStream,
            knownLength: null,
            maxBytes: 100,
            label: 'Archive',
          ),
          throwsA(isA<FormatException>()),
        );
      },
    );

    test(
      'writeNativeFile cleans up orphaned .tmp file when rename fails',
      () async {
        final dir = Directory.systemTemp.createTempSync('piglix_atomic_test_');
        try {
          final conflictDir = Directory('${dir.path}/blocked_target.mcpack')
            ..createSync();
          await expectLater(
            writeNativeFile(conflictDir.path, [1, 2, 3, 4]),
            throwsA(isA<FileSystemException>()),
          );
          final leftovers = dir
              .listSync()
              .where((e) => e.path.contains('.tmp.'))
              .toList();
          expect(leftovers, isEmpty);
        } finally {
          if (dir.existsSync()) dir.deleteSync(recursive: true);
        }
      },
    );
  });

  group('Import, Export & Share Widget Flow Tests', () {
    late Directory tempRoot;
    late _FakeFilePickerPlatform fakePicker;
    late FilePickerPlatform originalPicker;
    late List<MethodCall> launcherCalls;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('piglix_flow_test_');
      launcherCalls = [];
      originalPicker = FilePickerPlatform.instance;
      fakePicker = _FakeFilePickerPlatform();
      FilePickerPlatform.instance = fakePicker;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, (call) async {
            if (call.method == 'getApplicationDocumentsDirectory') {
              return '${tempRoot.path}/docs';
            }
            if (call.method == 'getTemporaryDirectory') {
              return '${tempRoot.path}/tmp';
            }
            if (call.method == 'getExternalStorageDirectory') {
              return '${tempRoot.path}/ext';
            }
            if (call.method == 'getDownloadsDirectory') {
              final dl = Directory('${tempRoot.path}/downloads')
                ..createSync(recursive: true);
              return dl.path;
            }
            return tempRoot.path;
          });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcherChannel, (call) async {
            launcherCalls.add(call);
            if (call.method == 'openWithMinecraft' ||
                call.method == 'shareFile') {
              return true;
            }
            return null;
          });

      final savedDir = Directory('${tempRoot.path}/docs/piglix_saved_shaders')
        ..createSync(recursive: true);
      File('${savedDir.path}/shaders_manifest.json').writeAsStringSync('[]');
      UserShaderStore.resetForTesting();

      final downloadsDir = Directory('${tempRoot.path}/downloads')
        ..createSync(recursive: true);
      debugSaveToDownloadsOverride =
          ({
            required String name,
            required Uint8List bytes,
            required String fileExtension,
            required dynamic mimeType,
          }) async {
            final outFile = File('${downloadsDir.path}/$name.$fileExtension');
            await outFile.writeAsBytes(bytes, flush: true);
            return outFile.path;
          };
    });

    tearDown(() async {
      debugSaveToDownloadsOverride = null;
      FilePickerPlatform.instance = originalPicker;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcherChannel, null);
      UserShaderStore.resetForTesting();
      try {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        try {
          if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    testWidgets(
      'MyShadersScreen imports valid .mcpack, opens in Minecraft, downloads, and deletes',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final packBytes = _buildMinimalValidMcpack(packName: 'Emerald Pack');
        fakePicker.nextFile = _FakePlatformFile(
          name: 'Emerald_Pack.mcpack',
          bytes: packBytes,
          knownLength: packBytes.length,
        );

        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pump();

        // Tap IMPORT -> triggers mocked FilePicker + compute zip validation + disk save + UI rebuild
        await tester.tap(find.text('IMPORT'));
        await tester.pump();
        for (
          var i = 0;
          i < 60 && find.text('Emerald_Pack').evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(UserShaderStore.shaders.length, 1);
        expect(find.text('Emerald_Pack'), findsOneWidget);

        // Tap OPEN IN MINECRAFT -> writes sanitized temp file under piglix_share/ and calls channel
        await tester.tap(find.text('OPEN IN MINECRAFT'));
        await tester.pump();
        for (
          var i = 0;
          i < 30 &&
              launcherCalls
                  .where((c) => c.method == 'openWithMinecraft')
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(
          launcherCalls.where((c) => c.method == 'openWithMinecraft').length,
          1,
        );
        final mcCall = launcherCalls.firstWhere(
          (c) => c.method == 'openWithMinecraft',
        );
        final mcPath = (mcCall.arguments as Map)['filePath'] as String;
        expect(mcPath, contains('piglix_share'));
        expect(mcPath, endsWith('Emerald_Pack.mcpack'));
        expect(File(mcPath).existsSync(), isTrue);

        // Tap Download button -> triggers FileSaver or native temp fallback cleanly
        await tester.tap(find.byIcon(Icons.download_rounded));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        // Tap Delete button -> confirm deletion
        await tester.tap(find.byTooltip('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Shader?'), findsOneWidget);

        await tester.tap(find.text('Delete'));
        await tester.pump();
        for (var i = 0; i < 30 && UserShaderStore.shaders.isNotEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(UserShaderStore.shaders, isEmpty);
      },
    );

    testWidgets(
      'MyShadersScreen rejects traversal zip and oversized file before buffering',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 1. Oversized file rejected via knownLength before readAsByteStream runs
        final bigFile = _FakePlatformFile(
          name: 'huge.mcpack',
          bytes: Uint8List(10),
          knownLength: kMaxImportZipBytes + 1,
        );
        fakePicker.nextFile = bigFile;

        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pump();

        await tester.tap(find.text('IMPORT'));
        await tester.pumpAndSettle();

        expect(bigFile.streamReadStarted, isFalse);
        expect(UserShaderStore.shaders, isEmpty);
        expect(find.textContaining('Import error:'), findsOneWidget);

        // 2. Path traversal zip rejected
        final badArchive = Archive()
          ..addFile(ArchiveFile('../escape.txt', 4, utf8.encode('evil')));
        fakePicker.nextFile = _FakePlatformFile(
          name: 'evil.mcpack',
          bytes: Uint8List.fromList(ZipEncoder().encode(badArchive)),
        );

        await tester.tap(find.text('IMPORT'));
        await tester.pumpAndSettle();
        expect(UserShaderStore.shaders, isEmpty);
      },
    );

    testWidgets(
      'ShaderEditorScreen export compiles .mcpack and triggers Open With Minecraft, Download, and Share',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final baseBytes = _buildMinimalValidMcpack(packName: 'Studio Shader');

        await tester.pumpWidget(
          MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: baseBytes,
              uploadedShaderName: 'Studio Shader.mcpack',
              uploadedLogoBytes: null,
              shaderName: 'Studio Shader',
              initialVVConfig: const VVShaderConfig(packName: 'Studio Shader'),
            ),
          ),
        );
        await tester.pump();

        // Jump to Export tab (index 8)
        final exportTab = find.byKey(const Key('vv_tab_8'));
        await tester.ensureVisible(exportTab);
        await tester.pump();
        await tester.tap(exportTab);
        await tester.pumpAndSettle();

        expect(find.text('GENERATE .MCPACK'), findsOneWidget);

        // Tap GENERATE .MCPACK and wait for compute worker + dialog close
        await tester.tap(find.text('GENERATE .MCPACK'));
        await tester.pump();
        // Progress dialog uses PopScope(canPop: false)
        expect(find.byType(VVCompileProgressDialog), findsOneWidget);

        // Wait for normalizePackIconPng + compute isolate + disk write + 140ms dialog pop
        for (
          var i = 0;
          i < 100 && find.byType(VVCompileProgressDialog).evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();

        // Generated state switches bottom bar to action buttons
        expect(find.text('OPEN WITH MINECRAFT'), findsOneWidget);
        expect(find.byTooltip('Download .mcpack'), findsOneWidget);
        expect(find.byTooltip('Share .mcpack'), findsOneWidget);
        expect(UserShaderStore.shaders.length, 1);

        // Trigger OPEN WITH MINECRAFT
        await tester.tap(find.text('OPEN WITH MINECRAFT'));
        await tester.pump();
        for (
          var i = 0;
          i < 30 &&
              launcherCalls
                  .where((c) => c.method == 'openWithMinecraft')
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(
          launcherCalls.where((c) => c.method == 'openWithMinecraft').length,
          1,
        );

        // Trigger Share .mcpack
        await tester.tap(find.byTooltip('Share .mcpack'));
        await tester.pump();
        for (
          var i = 0;
          i < 30 && launcherCalls.where((c) => c.method == 'shareFile').isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        final shareCall = launcherCalls.firstWhere(
          (c) => c.method == 'shareFile',
        );
        final shareArgs = shareCall.arguments as Map;
        expect(shareArgs['filePath'] as String, contains('piglix_share'));
        expect(shareArgs['title'], 'Share Studio Shader.mcpack');
        expect(File(shareArgs['filePath'] as String).existsSync(), isTrue);

        // Trigger Download .mcpack -> saves directly into Downloads folder
        await tester.tap(find.byTooltip('Download .mcpack'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();
        final exportedDownload = File(
          '${tempRoot.path}/downloads/Studio Shader.mcpack',
        );
        expect(exportedDownload.existsSync(), isTrue);
        expect(exportedDownload.lengthSync(), greaterThan(0));
      },
    );

    test(
      'downloadMcpackBytes saves AI/manual .mcpack directly to Downloads directory',
      () async {
        final msg = await downloadMcpackBytes(
          bytes: _buildMinimalValidMcpack(packName: 'AI Sunset'),
          fileName: 'AI Sunset.mcpack',
        );
        expect(msg, 'Saved to Downloads: AI Sunset.mcpack');
        final downloadedFile = File(
          '${tempRoot.path}/downloads/AI Sunset.mcpack',
        );
        expect(downloadedFile.existsSync(), isTrue);
        expect(downloadedFile.lengthSync(), greaterThan(0));
      },
    );
  });
}

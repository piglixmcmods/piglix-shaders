import 'dart:async';
import 'package:archive/archive.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, compute, debugPrint, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:universal_html/html.dart' as html;
import 'package:uuid/uuid.dart';

import 'analytics_service.dart';
import 'io_stub.dart' if (dart.library.io) 'io_real.dart';
import 'piglix_logo_data.dart';
import 'vv_config.dart';
import 'vv_editor_widgets.dart' show normalizePackIconPng;
import 'vv_generator.dart';
import 'vv_import.dart';

typedef CompileMcpackWorkerArgs = ({
  List<int> baseZipBytes,
  VVShaderConfig config,
  List<int> iconBytes,
  String packUuid,
  String moduleUuid,
});

/// Runs archive generation and structural validation in a background isolate.
({List<int> bytes, String? error}) compileAndValidateMcpackWorker(
  CompileMcpackWorkerArgs args,
) {
  final sourceArchive = decodeAndValidateZipBytes(args.baseZipBytes);
  final compiledArchive = buildArchive(
    sourceArchive,
    args.config,
    packIconBytes: args.iconBytes,
    packUuid: args.packUuid,
    moduleUuid: args.moduleUuid,
  );
  final archiveReport = validateArchive(compiledArchive, args.config);
  if (!archiveReport.isValid) {
    return (bytes: const <int>[], error: archiveReport.errors.first);
  }
  return (bytes: ZipEncoder().encode(compiledArchive), error: null);
}

/// Result of compiling a [VVShaderConfig] into a validated `.mcpack` archive.
class CompiledMcpackResult {
  final Uint8List bytes;
  final String fileName;

  const CompiledMcpackResult({required this.bytes, required this.fileName});
}

const MethodChannel _launcherChannel = MethodChannel(
  'com.piglix.shader/launcher',
);

/// Compiles [config] using the local Vibrant Visuals shader pipeline and
/// validates the resulting `.mcpack` archive before returning its bytes.
Future<CompiledMcpackResult> compileMcpackFromConfig({
  required VVShaderConfig config,
  List<int>? uploadedShaderBytes,
  Uint8List? uploadedLogoBytes,
}) async {
  final configReport = validateConfig(config);
  if (!configReport.isValid) {
    throw StateError(configReport.errors.first);
  }

  final List<int> baseZipBytes;
  if (uploadedShaderBytes != null && uploadedShaderBytes.isNotEmpty) {
    baseZipBytes = uploadedShaderBytes;
  } else {
    final byteData = await rootBundle.load('assets/base_shader.zip');
    baseZipBytes = byteData.buffer.asUint8List();
  }

  final iconBytes = uploadedLogoBytes ?? kPiglixLogoBytes;
  final normalizedIcon = await normalizePackIconPng(iconBytes);
  final packUuid = const Uuid().v4();
  final moduleUuid = const Uuid().v4();

  final result = await compute(compileAndValidateMcpackWorker, (
    baseZipBytes: baseZipBytes,
    config: config,
    iconBytes: normalizedIcon,
    packUuid: packUuid,
    moduleUuid: moduleUuid,
  ));

  if (result.error != null) {
    throw StateError(result.error!);
  }

  final pName = config.packName.trim().isEmpty
      ? 'Piglix Shader'
      : config.packName.trim();
  return CompiledMcpackResult(
    bytes: Uint8List.fromList(result.bytes),
    fileName: sanitizeMcpackFileName(pName),
  );
}

@visibleForTesting
Future<String?> Function({
  required String name,
  required Uint8List bytes,
  required String fileExtension,
  required MimeType mimeType,
})?
debugSaveToDownloadsOverride;

/// Saves [bytes] as a `.mcpack` download on Web, directly into the device's
/// public Downloads folder on Android 10+ and desktop, or via the system
/// Save As / Files picker on legacy Android and iOS.
Future<String> downloadMcpackBytes({
  required List<int> bytes,
  required String fileName,
}) async {
  final safeName = sanitizeMcpackFileName(fileName);
  unawaited(
    AnalyticsService.logShaderExport(
      packName: safeName,
      format: 'mcpack',
      byteSize: bytes.length,
    ),
  );
  if (kIsWeb) {
    final blob = html.Blob([
      Uint8List.fromList(bytes),
    ], 'application/octet-stream');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', safeName)
      ..click();
    html.Url.revokeObjectUrl(url);
    return '$safeName downloaded!';
  }

  final baseName = safeName.endsWith('.mcpack')
      ? safeName.substring(0, safeName.length - '.mcpack'.length)
      : safeName;
  final payload = Uint8List.fromList(bytes);

  final override = debugSaveToDownloadsOverride;
  if (override != null) {
    final saved = await override(
      name: baseName,
      bytes: payload,
      fileExtension: 'mcpack',
      mimeType: MimeType.other,
    );
    if (saved != null && saved.isNotEmpty) {
      return 'Saved to Downloads: $safeName';
    }
    return 'Download cancelled.';
  }

  try {
    final saved = await FileSaver.instance.saveToDownloads(
      name: baseName,
      bytes: payload,
      fileExtension: 'mcpack',
      mimeType: MimeType.other,
    );
    if (saved != null && saved.isNotEmpty) {
      return 'Saved to Downloads: $safeName';
    }
  } on UnsupportedError {
    // Platforms without a shared Downloads directory (e.g. iOS) fall back below.
  } catch (e) {
    debugPrint('[PackExporter] saveToDownloads fallback: $e');
  }

  // Fallback for iOS and Android <= 9 without legacy storage permission.
  try {
    final picked = await FileSaver.instance.saveAs(
      name: baseName,
      bytes: payload,
      fileExtension: 'mcpack',
      mimeType: MimeType.other,
    );
    if (picked == null || picked.isEmpty) {
      return 'Download cancelled.';
    }
    return 'Saved: $safeName';
  } catch (_) {
    await FileSaver.instance.saveFile(
      name: baseName,
      bytes: payload,
      fileExtension: 'mcpack',
      mimeType: MimeType.other,
    );
    return 'Saved to App Files: $safeName';
  }
}

/// Launches [bytes] in Minecraft Bedrock on native platforms, or triggers a
/// browser `.mcpack` download on Web.
Future<String> launchMcpackInMinecraft({
  required List<int> bytes,
  required String fileName,
}) async {
  final safeName = sanitizeMcpackFileName(fileName);
  unawaited(AnalyticsService.logOpenWithMinecraft(packName: safeName));
  if (kIsWeb) {
    await downloadMcpackBytes(bytes: bytes, fileName: safeName);
    return '$safeName downloaded! Open from Downloads to install in Minecraft.';
  }

  await cleanupStaleShareTempFiles();
  final tp = await getShareTempDirPath();
  final path = '$tp/$safeName';
  await writeNativeFile(path, bytes);
  await _launcherChannel.invokeMethod('openWithMinecraft', {'filePath': path});
  return 'Opening $safeName in Minecraft...';
}

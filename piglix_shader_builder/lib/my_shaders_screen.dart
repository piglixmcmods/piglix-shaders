import 'dart:convert';
import 'package:flutter/foundation.dart'
    show compute, kDebugMode, kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:universal_html/html.dart' as html;
import 'package:file_saver/file_saver.dart';
import 'package:file_picker/file_picker.dart';
import 'package:uuid/uuid.dart';
import 'minecraft_icons.dart';
import 'theme/winter/winter.dart';
import 'vv_global_nav_bar.dart';
import 'vv_import.dart'
    show
        decodeAndValidateZipBytes,
        kMaxImportZipBytes,
        readStreamWithLimit,
        sanitizeMcpackFileName;
import 'io_stub.dart' if (dart.library.io) 'io_real.dart';

/// Model for a saved or generated shader
class UserShaderItem {
  final String id;
  final String name;
  final DateTime date;
  final int byteSize;
  final String? localFilePath;
  List<int>? _cachedBytes;
  final Color previewColor;
  final String engine;

  UserShaderItem({
    required this.id,
    required this.name,
    required this.date,
    required this.byteSize,
    this.localFilePath,
    List<int>? bytes,
    required this.previewColor,
    this.engine = 'Vibrant Engine',
  }) : _cachedBytes = bytes;

  Future<List<int>?> loadBytes() async {
    if (_cachedBytes != null && _cachedBytes!.isNotEmpty) {
      return _cachedBytes;
    }
    if (localFilePath != null) {
      return await readNativeFile(localFilePath!);
    }
    return null;
  }

  List<int>? get bytes {
    if (_cachedBytes != null && _cachedBytes!.isNotEmpty) {
      return _cachedBytes;
    }
    if (localFilePath != null) {
      return readNativeFileSync(localFilePath!);
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'date': date.toIso8601String(),
    'byteSize': byteSize,
    'localFilePath': localFilePath,
    'previewColor': previewColor.toARGB32(),
    'engine': engine,
  };

  factory UserShaderItem.fromJson(Map<String, dynamic> json) {
    return UserShaderItem(
      id:
          json['id'] as String? ??
          'shader_${DateTime.now().millisecondsSinceEpoch}',
      name: json['name'] as String? ?? 'Piglix Shader',
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      byteSize: json['byteSize'] as int? ?? 0,
      localFilePath: json['localFilePath'] as String?,
      previewColor: Color(json['previewColor'] as int? ?? 0xFF22C55E),
      engine: json['engine'] as String? ?? 'Vibrant Engine',
    );
  }
}

/// Persistent store holding previously generated / saved shaders on disk
class UserShaderStore {
  static const int kMaxSavedShaders = 40;
  static final List<UserShaderItem> shaders = [];
  static bool _initialized = false;
  static Future<void>? _inFlightInit;

  @visibleForTesting
  static void resetForTesting() {
    _initialized = false;
    _inFlightInit = null;
    shaders.clear();
  }

  static Future<void> init() async {
    if (_initialized) return;
    if (_inFlightInit != null) return _inFlightInit;
    _inFlightInit = _initInternal();
    try {
      await _inFlightInit;
      _initialized = true;
    } finally {
      _inFlightInit = null;
    }
  }

  static Future<void> _initInternal() async {
    try {
      final dirPath = await getShadersDirectoryPath();
      final manifestJson = await readNativeString(
        '$dirPath/shaders_manifest.json',
      );
      if (manifestJson != null && manifestJson.isNotEmpty) {
        try {
          final List<dynamic> list = jsonDecode(manifestJson) as List<dynamic>;
          shaders.clear();
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              shaders.add(UserShaderItem.fromJson(item));
            }
          }
        } on FormatException catch (e) {
          if (kDebugMode) {
            debugPrint(
              '[Piglix] Corrupt shaders_manifest.json, repairing from disk: $e',
            );
          }
          await _repairManifestFromDisk(dirPath);
        }
      } else {
        if (kIsWeb) {
          // On Web, seed immediately in memory without blocking or downloading 6.1MB base_shader.zip
          shaders.clear();
          shaders.add(
            UserShaderItem(
              id: 'shader_vibrant_default',
              name: 'Piglix Vibrant Horizon',
              date: DateTime.now().subtract(const Duration(hours: 2)),
              byteSize: 6051246,
              localFilePath: null,
              previewColor: const Color(0xFF22C55E),
              engine: 'Vibrant Engine (JSON Deferred)',
            ),
          );
          return;
        }
        // Seed default shaders with real base shader template bytes
        await _seedDefaultShaders(dirPath);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Piglix] UserShaderStore init warning: $e');
      }
    }
  }

  static Future<void> _repairManifestFromDisk(String dirPath) async {
    try {
      final packs = await listNativePacks(dirPath);
      shaders.clear();
      if (packs.isNotEmpty) {
        for (final p in packs) {
          shaders.add(
            UserShaderItem(
              id: 'shader_${p.modified.millisecondsSinceEpoch}',
              name: p.name,
              date: p.modified,
              byteSize: p.byteSize,
              localFilePath: p.path,
              previewColor: const Color(0xFF22C55E),
              engine: 'Vibrant Engine (JSON Deferred)',
            ),
          );
        }
        await _saveManifest(dirPath);
      } else {
        await _seedDefaultShaders(dirPath);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Piglix] Manifest recovery fallback: $e');
      await _seedDefaultShaders(dirPath);
    }
  }

  static Future<void> _seedDefaultShaders(String dirPath) async {
    try {
      final byteData = await rootBundle.load('assets/base_shader.zip');
      final defaultBytes = byteData.buffer.asUint8List();
      final defaultPath = '$dirPath/shader_vibrant_default.mcpack';
      await writeNativeFile(defaultPath, defaultBytes);

      if (shaders.isEmpty) {
        shaders.add(
          UserShaderItem(
            id: 'shader_vibrant_default',
            name: 'Piglix Vibrant Horizon',
            date: DateTime.now().subtract(const Duration(hours: 2)),
            byteSize: defaultBytes.length,
            localFilePath: defaultPath,
            previewColor: const Color(0xFF22C55E),
            engine: 'Vibrant Engine (JSON Deferred)',
          ),
        );
      }
      await _saveManifest(dirPath);
    } catch (e) {
      if (kDebugMode) debugPrint('[Piglix] Error seeding default shader: $e');
    }
  }

  static Future<void> _saveManifest([
    String? dirPath,
    bool throwOnError = false,
  ]) async {
    try {
      final path = dirPath ?? await getShadersDirectoryPath();
      final jsonList = shaders.map((e) => e.toJson()).toList();
      await writeNativeString(
        '$path/shaders_manifest.json',
        jsonEncode(jsonList),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Piglix] Error saving shaders_manifest.json: $e');
      }
      if (throwOnError) rethrow;
    }
  }

  /// Returns true if [error] represents a disk-full / out-of-space failure.
  static bool isStorageFullError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('no space left') ||
        msg.contains('enospc') ||
        msg.contains('disk full') ||
        msg.contains('not enough space') ||
        msg.contains('errno = 28') ||
        msg.contains('errno = 112');
  }

  /// Formats persistence/download exceptions without hiding storage-full states.
  static String formatStorageError(
    Object error, {
    String prefix = 'Storage error',
  }) {
    if (isStorageFullError(error)) {
      return 'Storage full — free up device space and try again.';
    }
    return '$prefix: $error';
  }

  static Future<void> addShader({
    required String name,
    required List<int> bytes,
    required Color previewColor,
    String engine = 'Vibrant Engine',
  }) async {
    final cleanName = name.trim().isEmpty ? 'Piglix Shader' : name.trim();
    final id =
        'shader_${const Uuid().v4().substring(0, 8)}_${DateTime.now().microsecondsSinceEpoch}';
    String? localPath;

    if (!kIsWeb) {
      final dirPath = await getShadersDirectoryPath();
      localPath = '$dirPath/$id.mcpack';
      await writeNativeFile(localPath, bytes);
    }

    final entry = UserShaderItem(
      id: id,
      name: cleanName,
      date: DateTime.now(),
      byteSize: bytes.length,
      localFilePath: localPath,
      bytes: kIsWeb ? bytes : null,
      previewColor: previewColor,
      engine: engine,
    );
    shaders.insert(0, entry);

    while (shaders.length > kMaxSavedShaders) {
      final evicted = shaders.removeLast();
      if (evicted.localFilePath != null && evicted.localFilePath!.isNotEmpty) {
        await deleteNativeFile(evicted.localFilePath!);
      }
    }

    if (!kIsWeb) {
      try {
        await _saveManifest(null, true);
      } catch (e) {
        shaders.removeWhere((s) => s.id == id);
        if (localPath != null) {
          await deleteNativeFile(localPath);
        }
        rethrow;
      }
    }
  }

  static Future<void> removeShader(String id) async {
    final item = shaders.firstWhere(
      (item) => item.id == id,
      orElse: () => UserShaderItem(
        id: '',
        name: '',
        date: DateTime.now(),
        byteSize: 0,
        previewColor: Colors.transparent,
      ),
    );

    if (item.localFilePath != null && item.localFilePath!.isNotEmpty) {
      await deleteNativeFile(item.localFilePath!);
    }

    shaders.removeWhere((item) => item.id == id);
    await _saveManifest();
  }
}

/// Screen displaying the user's previously generated shaders
class MyShadersScreen extends StatefulWidget {
  final Function(String shaderName)? onEditShader;
  final void Function(UserShaderItem item)? onEditShaderItem;
  final VoidCallback? onStartNew;
  final VoidCallback? onOpenPresets;
  final WidgetBuilder? presetsPageBuilder;
  final VoidCallback? onOpenSettings;

  const MyShadersScreen({
    super.key,
    this.onEditShader,
    this.onEditShaderItem,
    this.onStartNew,
    this.onOpenPresets,
    this.presetsPageBuilder,
    this.onOpenSettings,
  });

  @override
  State<MyShadersScreen> createState() => _MyShadersScreenState();
}

class _MyShadersScreenState extends State<MyShadersScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    UserShaderStore.init().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _snack(String msg, {bool isError = false}) {
    final c = WinterColors.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        backgroundColor: isError
            ? c.error.withValues(alpha: 0.22)
            : c.surfaceSolid,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isError ? c.error : c.borderStrong,
            width: 1.5,
          ),
        ),
        elevation: 8,
      ),
    );
  }

  Future<void> _downloadPack(UserShaderItem item) async {
    final pName = sanitizeMcpackFileName(item.name);
    final bytes = await item.loadBytes();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _snack('❌ Shader file data is empty or missing.', isError: true);
      return;
    }

    try {
      if (kIsWeb) {
        final blob = html.Blob([Uint8List.fromList(bytes)], 'application/zip');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)
          ..setAttribute('download', pName)
          ..click();
        html.Url.revokeObjectUrl(url);
        _snack('⬇ $pName downloaded!');
      } else {
        try {
          await FileSaver.instance.saveFile(
            name: pName.replaceAll('.mcpack', ''),
            bytes: Uint8List.fromList(bytes),
            fileExtension: 'mcpack',
            mimeType: MimeType.other,
          );
          _snack('⬇ Saved: $pName');
        } catch (e) {
          _snack(
            UserShaderStore.formatStorageError(
              e,
              prefix: 'Could not save to Downloads — use Share instead',
            ),
            isError: true,
          );
        }
      }
    } catch (e) {
      _snack('❌ Download error: $e', isError: true);
    }
  }

  Future<void> _openWithMinecraft(UserShaderItem item) async {
    final pName = sanitizeMcpackFileName(item.name);
    final bytes = await item.loadBytes();
    if (!mounted) return;
    if (kIsWeb) {
      if (bytes != null && bytes.isNotEmpty) {
        final blob = html.Blob([
          Uint8List.fromList(bytes),
        ], 'application/octet-stream');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)
          ..setAttribute('download', pName)
          ..click();
        html.Url.revokeObjectUrl(url);
      }
      _snack(
        '📦 .mcpack downloaded! Open from Downloads to install in Minecraft.',
      );
    } else {
      if (bytes != null && bytes.isNotEmpty) {
        try {
          await cleanupStaleShareTempFiles();
          final tp = await getShareTempDirPath();
          final path = '$tp/$pName';
          await writeNativeFile(path, bytes);
          const platform = MethodChannel('com.piglix.shader/launcher');
          await platform.invokeMethod('openWithMinecraft', {'filePath': path});
          _snack('✅ Opening $pName in Minecraft...');
          return;
        } catch (e) {
          _snack('❌ Failed to launch Minecraft: $e', isError: true);
          return;
        }
      }
      _snack('❌ Shader file data is empty or missing.', isError: true);
    }
  }

  Future<void> _importPack() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mcpack', 'zip'],
      );
      if (f != null) {
        final bytes = await readStreamWithLimit(
          f.readAsByteStream(),
          knownLength: f.lengthSync(),
          maxBytes: kMaxImportZipBytes,
          label: 'Archive',
        );
        if (bytes.isNotEmpty) {
          await compute(decodeAndValidateZipBytes, bytes);
          final name = f.name.replaceAll(
            RegExp(r'\.(mcpack|zip)$', caseSensitive: false),
            '',
          );
          await UserShaderStore.addShader(
            name: name,
            bytes: bytes,
            previewColor: const Color(0xFF4CAF50),
          );
          if (mounted) {
            setState(() {});
            _snack('Imported "${f.name}" to My Shaders!');
          }
        }
      }
    } catch (e) {
      _snack(
        UserShaderStore.formatStorageError(e, prefix: 'Import error'),
        isError: true,
      );
    }
  }

  void _deleteShader(UserShaderItem item) {
    final c = WinterColors.of(context);
    showWinterDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceSolid,
        shape: RoundedRectangleBorder(
          borderRadius: WinterDecorations.dialogBorderRadius,
          side: BorderSide(color: c.borderStrong, width: 1.2),
        ),
        title: Text(
          'Delete Shader?',
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Are you sure you want to delete "${item.name}"?',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(color: c.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await UserShaderStore.removeShader(item.id);
              if (mounted) {
                setState(() {});
                _snack('Deleted "${item.name}"');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes <= 1 ? 1 : diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final items = UserShaderStore.shaders;
    final c = WinterColors.of(context);

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: c.backgroundDeep,
      drawerScrimColor: Colors.black.withValues(alpha: 0.72),
      drawerEdgeDragWidth: 36,
      drawer: VvGlobalDrawer(
        currentTab: VvNavTab.gallery,
        onOpenEditor: () {
          widget.onStartNew?.call();
        },
        onOpenMyShaders: () {},
        onOpenPresets: () {
          if (widget.presetsPageBuilder != null) {
            fastPushReplacement(context, widget.presetsPageBuilder!(context));
          } else {
            widget.onOpenPresets?.call();
          }
        },
        onOpenUpload: _importPack,
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: WinterDecorations.backgroundGradient(c),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WinterHeaderSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (c.isWinter) ...[
                      WinterSnowflakeIcon(size: 18, color: c.accentGold),
                      const SizedBox(width: 10),
                    ] else ...[
                      Container(
                        width: 3.5,
                        height: 22,
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(2),
                          boxShadow: [
                            BoxShadow(
                              color: c.primary.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      'My Shaders',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _importPack,
                      icon: Icon(
                        Icons.file_upload_outlined,
                        color: c.isWinter ? c.iceHighlight : c.primary,
                        size: 18,
                      ),
                      label: Text(
                        'IMPORT',
                        style: TextStyle(
                          color: c.isWinter ? c.iceHighlight : c.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? _buildEmptyState(c)
                    : Scrollbar(
                        child: ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return RepaintBoundary(
                              child: WinterStaggeredEntrance(
                                index: index,
                                child: _buildShaderCard(item, c),
                              ),
                            );
                          },
                        ),
                      ),
              ),
              VvGlobalBottomNav(
                currentTab: VvNavTab.gallery,
                onOpenHome: () => Navigator.popUntil(context, (r) => r.isFirst),
                onOpenBuilder: () => widget.onStartNew?.call(),
                onOpenGallery: () {},
                onOpenPresets: () {
                  if (widget.presetsPageBuilder != null) {
                    fastPushReplacement(
                      context,
                      widget.presetsPageBuilder!(context),
                    );
                  } else {
                    widget.onOpenPresets?.call();
                  }
                },
                onOpenSettings: () => _scaffoldKey.currentState?.openDrawer(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShaderCard(UserShaderItem item, WinterColors c) {
    final sizeKb = (item.byteSize / 1024).toStringAsFixed(0);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: WinterDecorations.frostedCard(c, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const SizedBox(
                  width: 38,
                  height: 38,
                  child: Center(
                    child: AnimatedMinecraftIcon(
                      type: VoxelIconType.chest,
                      size: 36,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          letterSpacing: 0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: c.secondarySurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: c.secondary.withValues(alpha: 0.55),
                                width: 0.9,
                              ),
                            ),
                            child: Text(
                              'VIBRANT',
                              style: TextStyle(
                                color: c.secondaryText,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$sizeKb KB • ${_formatDate(item.date)}',
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: c.textMuted,
                    size: 20,
                  ),
                  tooltip: 'Delete',
                  onPressed: () => _deleteShader(item),
                ),
              ],
            ),
          ),
          Container(height: 1, color: c.divider),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: c.cardElevated.withValues(alpha: 0.65),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(15),
                bottomRight: Radius.circular(15),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: WinterPressButton(
                    height: 48,
                    radius: 14,
                    isPrimary: true,
                    onTap: () => _openWithMinecraft(item),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.play_arrow_rounded,
                          size: 18,
                          color: c.onPrimary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'OPEN IN MINECRAFT',
                              style: TextStyle(
                                color: c.onPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  width: 48,
                  child: ElevatedButton(
                    onPressed: () => _downloadPack(item),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.surfaceSolid,
                      foregroundColor: c.secondaryText,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: c.borderStrong),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: Icon(
                      Icons.download_rounded,
                      size: 19,
                      color: c.secondaryText,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  width: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      if (widget.onEditShaderItem != null) {
                        widget.onEditShaderItem!(item);
                      } else if (widget.onEditShader != null) {
                        widget.onEditShader!(item.name);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.surfaceSolid,
                      foregroundColor: c.textPrimary,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: c.borderStrong),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(WinterColors c) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: WinterDecorations.frostedCard(
                c,
                highlighted: c.isWinter,
                radius: 22,
              ),
              child: Center(
                child: c.isWinter
                    ? WinterLoadingSnowflake(size: 46, color: c.accentGold)
                    : const AnimatedMinecraftIcon(
                        type: VoxelIconType.chest,
                        size: 48,
                      ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No Saved Shaders Yet',
              style: TextStyle(
                color: c.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Build and compile your custom MCPE shaders to see them here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 240,
              child: WinterPressButton(
                height: 48,
                radius: 15,
                isPrimary: true,
                onTap: () {
                  Navigator.pop(context);
                  widget.onStartNew?.call();
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: c.onPrimary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'START BUILDING',
                          style: TextStyle(
                            color: c.onPrimary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

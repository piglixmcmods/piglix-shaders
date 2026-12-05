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
import 'vv_global_nav_bar.dart';
import 'vv_import.dart'
    show
        decodeAndValidateZipBytes,
        kMaxImportZipBytes,
        readStreamWithLimit,
        sanitizeMcpackFileName;
import 'io_stub.dart' if (dart.library.io) 'io_real.dart';

// ─── OBSIDIAN & EMERALD PALETTE (MATCHING HOME SCREEN) ────────────────────────
const _bg = Color(0xFF080D14); // Deep obsidian dark
const _surface = Color(0xFF0E1722); // Deep midnight slate surface
const _card = Color(0xFF0E1722); // Card background
const _border = Color(0xFF1E293B); // Crisp slate border
const _green = Color(0xFF22C55E); // Vibrant emerald green accent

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            color: Color(0xFFF2EFE9),
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        backgroundColor: isError
            ? const Color(0xFF5D1E1E)
            : const Color(0xFF262422),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: isError ? const Color(0xFFE57373) : const Color(0xFF5A524A),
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _border),
        ),
        title: const Text(
          'Delete Shader?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Are you sure you want to delete "${item.name}"?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white54),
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
              backgroundColor: Colors.red.shade900,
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

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: _bg,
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
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header: Green vertical line + Title + Import button (No top home, no mini line below) ──
            Container(
              color: _surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 3.5,
                    height: 22,
                    decoration: BoxDecoration(
                      color: _green,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [
                        BoxShadow(
                          color: _green.withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'My Shaders',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _importPack,
                    icon: const Icon(
                      Icons.file_upload_outlined,
                      color: _green,
                      size: 18,
                    ),
                    label: const Text(
                      'IMPORT',
                      style: TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // ── Content ──
            Expanded(
              child: items.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return RepaintBoundary(child: _buildShaderCard(item));
                      },
                    ),
            ),
            // ── Bottom Navigation Bar (Shared Component: VvGlobalBottomNav) ──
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
    );
  }

  Widget _buildShaderCard(UserShaderItem item) {
    final sizeKb = (item.byteSize / 1024).toStringAsFixed(0);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header of card
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Chest Icon (Clean balanced view size without green padding box)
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

                // Name & Meta
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          letterSpacing: 0.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: _green.withValues(alpha: 0.5),
                                width: 0.8,
                              ),
                            ),
                            child: const Text(
                              'VIBRANT',
                              style: TextStyle(
                                color: _green,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$sizeKb KB • ${_formatDate(item.date)}',
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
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

                // Delete Button
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.white30,
                    size: 20,
                  ),
                  tooltip: 'Delete',
                  onPressed: () => _deleteShader(item),
                ),
              ],
            ),
          ),

          // Divider
          Container(height: 1, color: _border.withValues(alpha: 0.5)),

          // Action Buttons Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF141A16),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(13),
                bottomRight: Radius.circular(13),
              ),
            ),
            child: Row(
              children: [
                // Open With Minecraft
                Expanded(
                  flex: 5,
                  child: SizedBox(
                    height: 38,
                    child: ElevatedButton.icon(
                      onPressed: () => _openWithMinecraft(item),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text(
                        'OPEN IN MINECRAFT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Download Button
                SizedBox(
                  height: 38,
                  width: 38,
                  child: ElevatedButton(
                    onPressed: () => _downloadPack(item),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _surface,
                      foregroundColor: _green,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: _border),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(
                      Icons.download_rounded,
                      size: 18,
                      color: _green,
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Edit Button
                SizedBox(
                  height: 38,
                  width: 38,
                  child: ElevatedButton(
                    onPressed: () {
                      if (widget.onEditShaderItem != null) {
                        widget.onEditShaderItem!(item);
                      } else if (widget.onEditShader != null) {
                        widget.onEditShader!(item.name);
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _surface,
                      foregroundColor: Colors.white70,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: _border),
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      size: 17,
                      color: Colors.white70,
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

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _border),
              ),
              child: const Center(
                child: AnimatedMinecraftIcon(
                  type: VoxelIconType.chest,
                  size: 48,
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No Saved Shaders Yet',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Build and compile your custom MCPE shaders to see them here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                if (widget.onStartNew != null) widget.onStartNew!();
              },
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text('START BUILDING'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _green,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

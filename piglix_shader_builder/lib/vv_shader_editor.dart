// vv_shader_editor.dart — 9-Tab Vibrant Visuals Shader Editor Screen
import 'dart:async';
import 'dart:math' as math;
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart' show kIsWeb, compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:universal_html/html.dart' as html;
import 'package:uuid/uuid.dart';

import 'io_stub.dart' if (dart.library.io) 'io_real.dart';
import 'my_shaders_screen.dart';
import 'piglix_logo_data.dart';
import 'preview_motion_controller.dart';
import 'shader_presets.dart';
import 'theme/winter/winter.dart';
import 'theme_controller.dart';
import 'vv_biomes.dart';
import 'vv_config.dart';
import 'vv_draft_store.dart';
import 'vv_editor_widgets.dart';
import 'vv_generator.dart';
import 'vv_import.dart';
import 'vv_tab_previews.dart';
import 'vv_tabs_visual.dart';
import 'vv_tabs_world.dart';
import 'vv_guide_modal.dart';
import 'analytics_service.dart';

typedef _CompileWorkerArgs = ({
  List<int> baseZipBytes,
  VVShaderConfig config,
  List<int> iconBytes,
  String packUuid,
  String moduleUuid,
});

({List<int> bytes, String? error}) _compileAndValidateWorker(
  _CompileWorkerArgs args,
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

/// 9-Tab Minecraft Bedrock Vibrant Visuals (.mcpack) Shader Builder screen.
class ShaderEditorScreen extends StatefulWidget {
  final List<int>? uploadedShaderBytes;
  final String? uploadedShaderName;
  final Uint8List? uploadedLogoBytes;
  final String shaderName;
  final ShaderPresetConfig? presetConfig;
  final VVShaderConfig? initialVVConfig;
  final String? migrationNotice;
  final int initialTabIndex;
  final PreviewUiTier? previewUiTier;
  final bool allowPreviewTickerInTests;

  const ShaderEditorScreen({
    super.key,
    required this.uploadedShaderBytes,
    required this.uploadedShaderName,
    required this.uploadedLogoBytes,
    required this.shaderName,
    this.presetConfig,
    this.initialVVConfig,
    this.migrationNotice,
    this.initialTabIndex = 0,
    this.previewUiTier,
    this.allowPreviewTickerInTests = false,
  });

  @override
  State<ShaderEditorScreen> createState() => _ShaderEditorScreenState();
}

class _ShaderEditorScreenState extends State<ShaderEditorScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;
  late final ValueNotifier<int> _tabIndexNotifier;
  late final PreviewMotionController _motionController;
  late final ValueNotifier<VVShaderConfig> _configNotifier;
  late VVShaderConfig _baselineConfig;
  final VVUndoHistory<VVShaderConfig> _undoHistory =
      VVUndoHistory<VVShaderConfig>();
  VVShaderConfig? _dragStartSnapshot;

  Uint8List? _activeLogoBytes;
  List<int>? _generatedPackBytes;
  String? _generatedPackName;
  final ValueNotifier<bool> _isGeneratedNotifier = ValueNotifier<bool>(false);
  bool _isCompiling = false;
  int _lastTabIndex = 0;
  late final ValueNotifier<ValidationReport> _validationNotifier;
  final ValueNotifier<int> _discreteRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _undoRevision = ValueNotifier<int>(0);
  late final ValueNotifier<String> _packNameNotifier;
  Timer? _draftSaveTimer;

  static const Duration _draftDebounce = Duration(milliseconds: 650);

  VVShaderConfig get _config => _configNotifier.value;
  bool get _isGenerated => _isGeneratedNotifier.value;

  void _scheduleDraftSave() {
    if (_isCompiling) return;
    _draftSaveTimer?.cancel();
    _draftSaveTimer = Timer(_draftDebounce, () {
      if (!mounted || _isCompiling) return;
      unawaited(
        EditorDraftStore.saveDraft(
          _config,
          tabIndex: _tabController.index,
        ).catchError((_) {}),
      );
    });
  }

  ValidationReport get _validationReport => _validationNotifier.value;

  void _refreshValidation([VVShaderConfig? target]) {
    _validationNotifier.value = validateConfig(target ?? _config);
  }

  void _syncTabMotionState() {
    if (!mounted) return;
    final isSliding =
        _tabController.indexIsChanging || _tabController.offset.abs() > 0.001;
    _motionController.setTabAnimating(isSliding);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final safeTabIndex = widget.initialTabIndex.clamp(
      0,
      kVVTabMetas.length - 1,
    );
    _lastTabIndex = safeTabIndex;
    _tabIndexNotifier = ValueNotifier<int>(safeTabIndex);
    _motionController = PreviewMotionController(
      uiTier: widget.previewUiTier ?? PreviewUiTier.high,
      initialTab: safeTabIndex,
      allowInTests: widget.allowPreviewTickerInTests,
    );
    _tabController = TabController(
      length: kVVTabMetas.length,
      vsync: this,
      initialIndex: safeTabIndex,
    );
    _tabController.animation?.addListener(_syncTabMotionState);
    _tabController.addListener(() {
      if (!mounted) return;
      final nextIdx = _tabController.index;
      _motionController.setActiveTab(nextIdx);
      _syncTabMotionState();
      if (nextIdx != _lastTabIndex) {
        _lastTabIndex = nextIdx;
        _tabIndexNotifier.value = nextIdx;
        if (nextIdx == kVVTabMetas.length - 1 ||
            !_tabController.indexIsChanging) {
          _refreshValidation();
        }
        _scheduleDraftSave();
      } else if (!_tabController.indexIsChanging) {
        _refreshValidation();
      }
    });

    _activeLogoBytes = widget.uploadedLogoBytes;
    String? noticeToShow = widget.migrationNotice;

    final safeName = widget.shaderName.trim().isEmpty
        ? 'Piglix Shader'
        : widget.shaderName.trim();

    final VVShaderConfig initialConfig;
    if (widget.initialVVConfig != null) {
      initialConfig = widget.initialVVConfig!.copyWith(packName: safeName);
    } else if (widget.presetConfig != null) {
      final res = migrateFromShaderPreset(widget.presetConfig!);
      initialConfig = res.config.copyWith(packName: safeName);
      noticeToShow ??= res.userNotice;
    } else {
      initialConfig = VVShaderConfig(packName: safeName);
    }

    _configNotifier = ValueNotifier<VVShaderConfig>(initialConfig);
    _packNameNotifier = ValueNotifier<String>(initialConfig.packName);
    _validationNotifier = ValueNotifier<ValidationReport>(
      validateConfig(initialConfig),
    );
    _baselineConfig = initialConfig;

    if (noticeToShow != null && noticeToShow.isNotEmpty) {
      final msg = noticeToShow;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _snack(msg);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionController.setUiTier(
      widget.previewUiTier ?? detectPreviewUiTier(context),
    );
    _motionController.setReduceMotion(
      MediaQuery.maybeDisableAnimationsOf(context) ?? false,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _motionController.setAppResumed(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    AppThemeController.setShaderBusy(false);
    WidgetsBinding.instance.removeObserver(this);
    _tabController.animation?.removeListener(_syncTabMotionState);
    _draftSaveTimer?.cancel();
    _tabController.dispose();
    _tabIndexNotifier.dispose();
    _motionController.dispose();
    _configNotifier.dispose();
    _isGeneratedNotifier.dispose();
    _validationNotifier.dispose();
    _discreteRevision.dispose();
    _undoRevision.dispose();
    _packNameNotifier.dispose();
    super.dispose();
  }

  void _updateConfig(VVShaderConfig next, {bool recordUndo = true}) {
    final prev = _config;
    if (!recordUndo) {
      _dragStartSnapshot ??= prev;
      _configNotifier.value = next;
      _isGeneratedNotifier.value = false;
      if (next.packName != _packNameNotifier.value) {
        _packNameNotifier.value = next.packName;
      }
      _scheduleDraftSave();
      return;
    }

    final snapshot = _dragStartSnapshot ?? prev;
    _dragStartSnapshot = null;
    if (!EditorDraftStore.configsEqual(snapshot, next)) {
      _undoHistory.record(snapshot);
      _undoRevision.value++;
    }
    _configNotifier.value = next;
    _isGeneratedNotifier.value = false;
    if (next.packName != _packNameNotifier.value) {
      _packNameNotifier.value = next.packName;
    }
    _refreshValidation(next);
    _discreteRevision.value++;
    _scheduleDraftSave();
  }

  void _undo() {
    _dragStartSnapshot = null;
    final prev = _undoHistory.undo(_config);
    if (prev == null) return;
    _configNotifier.value = prev;
    _isGeneratedNotifier.value = false;
    if (prev.packName != _packNameNotifier.value) {
      _packNameNotifier.value = prev.packName;
    }
    _undoRevision.value++;
    _refreshValidation(prev);
    _discreteRevision.value++;
    _scheduleDraftSave();
  }

  void _redo() {
    _dragStartSnapshot = null;
    final next = _undoHistory.redo(_config);
    if (next == null) return;
    _configNotifier.value = next;
    _isGeneratedNotifier.value = false;
    if (next.packName != _packNameNotifier.value) {
      _packNameNotifier.value = next.packName;
    }
    _undoRevision.value++;
    _refreshValidation(next);
    _discreteRevision.value++;
    _scheduleDraftSave();
  }

  void _resetTab(int tabIdx) {
    _dragStartSnapshot = null;
    const defaults = VVShaderConfig();
    final VVShaderConfig next = switch (tabIdx) {
      0 => _config.copyWith(atmosphere: defaults.atmosphere),
      1 => _config.copyWith(lighting: defaults.lighting),
      2 => _config.copyWith(fog: defaults.fog),
      3 => _config.copyWith(
        waterGlobal: defaults.waterGlobal,
        waterTropical: defaults.waterTropical,
        waterOcean: defaults.waterOcean,
        waterDeepOcean: defaults.waterDeepOcean,
        waterRiver: defaults.waterRiver,
        waterSwamp: defaults.waterSwamp,
      ),
      4 => _config.copyWith(
        colorGrading: defaults.colorGrading,
        activeMood: defaults.activeMood,
      ),
      5 => _config.copyWith(biomeOverrides: const BiomeOverridesConfig()),
      6 => _config.copyWith(surface: defaults.surface),
      7 => _config.copyWith(performance: defaults.performance),
      8 => _config.copyWith(
        packName: _baselineConfig.packName,
        packDescription: defaults.packDescription,
        packVersion: defaults.packVersion,
        performance: _config.performance.copyWith(
          exportAllTiers: defaults.performance.exportAllTiers,
        ),
      ),
      _ => _config,
    };

    _undoHistory.record(_config);
    _configNotifier.value = next;
    _isGeneratedNotifier.value = false;
    if (next.packName != _packNameNotifier.value) {
      _packNameNotifier.value = next.packName;
    }
    _undoRevision.value++;
    _refreshValidation(next);
    _discreteRevision.value++;
    if (tabIdx == 8) {
      setState(() {
        _activeLogoBytes = widget.uploadedLogoBytes;
      });
    }
    _scheduleDraftSave();
    _snack('Reset ${kVVTabMetas[tabIdx].label} to defaults');
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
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
      ),
    );
  }

  Future<void> _pickEditorLogo() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg'],
      );
      if (f == null) return;
      final bytes = await readStreamWithLimit(
        f.readAsByteStream(),
        knownLength: f.lengthSync(),
        maxBytes: kMaxImportIconBytes,
        label: 'Pack icon',
      );
      if (bytes.isEmpty) return;
      final normalized = await normalizePackIconPng(bytes);
      if (!mounted) return;
      setState(() {
        _activeLogoBytes = normalized;
      });
      _isGeneratedNotifier.value = false;
      _snack('Pack icon normalized to 1:1 PNG');
    } catch (e) {
      _snack('Could not load icon: $e', isError: true);
    }
  }

  void _showRenameDialog() {
    showWinterDialog<void>(
      context: context,
      builder: (ctx) => _RenameShaderDialog(
        initialName: _config.packName,
        onSave: (next) {
          _updateConfig(_config.copyWith(packName: next));
        },
      ),
    );
  }

  Future<bool> _confirmDiscardEdits() async {
    if (_isGenerated) {
      return true;
    }

    final hasActiveSession =
        widget.presetConfig != null ||
        widget.initialVVConfig != null ||
        (widget.uploadedShaderBytes != null &&
            widget.uploadedShaderBytes!.isNotEmpty) ||
        _undoHistory.canUndo ||
        _config != _baselineConfig ||
        _activeLogoBytes != widget.uploadedLogoBytes ||
        _config.packName != 'Piglix Shader';

    if (!hasActiveSession) {
      return true;
    }

    final effectiveIcon =
        _activeLogoBytes ?? widget.uploadedLogoBytes ?? kPiglixLogoBytes;

    final result = await showWinterDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => _DiscardEditsDialog(
        packName: _config.packName,
        packIconBytes: effectiveIcon,
      ),
    );
    if (result == true) {
      _draftSaveTimer?.cancel();
      unawaited(EditorDraftStore.clearDraft());
    }
    return result ?? false;
  }

  void _showActivationGuide() {
    showMinecraftGuideModal(context);
  }

  // ── COMPILATION & EXPORT ─────────────────────────────────────────────────

  void _generatePack() {
    if (_isCompiling) return;
    final report = _validationReport;
    if (!report.isValid) {
      _snack('Cannot export: ${report.errors.first}', isError: true);
      _tabController.animateTo(kVVTabMetas.length - 1);
      return;
    }

    _isCompiling = true;
    AppThemeController.setShaderBusy(true);
    showWinterDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          VVCompileProgressDialog(onCompile: (p, s) => _doCompile(p, s)),
    ).whenComplete(() {
      _isCompiling = false;
      AppThemeController.setShaderBusy(false);
    });
  }

  Future<void> _doCompile(
    ValueNotifier<double> progressN,
    ValueNotifier<String> statusN,
  ) async {
    try {
      progressN.value = 0.08;
      statusN.value = 'Loading Vibrant Visuals base assets...';

      final List<int> baseZipBytes;
      if (widget.uploadedShaderBytes != null &&
          widget.uploadedShaderBytes!.isNotEmpty) {
        baseZipBytes = widget.uploadedShaderBytes!;
      } else {
        final byteData = await rootBundle.load('assets/base_shader.zip');
        baseZipBytes = byteData.buffer.asUint8List();
      }

      progressN.value = 0.20;
      statusN.value = 'Preparing pack icon & metadata...';
      final iconBytes =
          _activeLogoBytes ?? widget.uploadedLogoBytes ?? kPiglixLogoBytes;
      final normalizedIcon = await normalizePackIconPng(iconBytes);
      final packUuid = const Uuid().v4();
      final moduleUuid = const Uuid().v4();

      progressN.value = 0.42;
      statusN.value = 'Compiling 87 biomes & compressing .mcpack...';
      final result = await compute(_compileAndValidateWorker, (
        baseZipBytes: baseZipBytes,
        config: _config,
        iconBytes: normalizedIcon,
        packUuid: packUuid,
        moduleUuid: moduleUuid,
      ));

      if (result.error != null) {
        throw StateError(result.error!);
      }

      final pName = _config.packName.trim().isEmpty
          ? 'Piglix Shader'
          : _config.packName.trim();
      final safeFileName = sanitizeMcpackFileName(pName);

      progressN.value = 0.88;
      statusN.value = 'Saving pack to device storage...';

      await UserShaderStore.addShader(
        name: pName,
        bytes: result.bytes,
        previewColor: _config.atmosphere.noonHorizon,
      );

      _draftSaveTimer?.cancel();
      await EditorDraftStore.clearDraft();

      progressN.value = 1.0;
      statusN.value = 'Pack ready!';

      if (mounted) {
        setState(() {
          _generatedPackBytes = result.bytes;
          _generatedPackName = safeFileName;
        });
        _isGeneratedNotifier.value = true;
      }

      await Future.delayed(const Duration(milliseconds: 140));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _snack(
        UserShaderStore.formatStorageError(e, prefix: 'Export failed'),
        isError: true,
      );
    } finally {
      _isCompiling = false;
    }
  }

  Future<void> _downloadPack() async {
    if (_generatedPackBytes == null) return;
    final pName = sanitizeMcpackFileName(
      _generatedPackName ?? _config.packName,
    );
    unawaited(
      AnalyticsService.logShaderExport(
        packName: pName,
        format: 'mcpack',
        byteSize: _generatedPackBytes?.length,
      ),
    );
    try {
      if (kIsWeb) {
        final blob = html.Blob([
          Uint8List.fromList(_generatedPackBytes!),
        ], 'application/zip');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)
          ..setAttribute('download', pName)
          ..click();
        html.Url.revokeObjectUrl(url);
        _snack('$pName downloaded!');
      } else {
        try {
          await FileSaver.instance.saveFile(
            name: pName.replaceAll('.mcpack', ''),
            bytes: Uint8List.fromList(_generatedPackBytes!),
            fileExtension: 'mcpack',
            mimeType: MimeType.other,
          );
          _snack('Saved: $pName');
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
      _snack('Download error: $e', isError: true);
    }
  }

  Future<void> _openWithMinecraft() async {
    if (_generatedPackBytes == null) return;
    final pName = sanitizeMcpackFileName(
      _generatedPackName ?? _config.packName,
    );
    unawaited(AnalyticsService.logOpenWithMinecraft(packName: pName));
    if (kIsWeb) {
      await _downloadPack();
      return;
    }
    try {
      await cleanupStaleShareTempFiles();
      final tp = await getShareTempDirPath();
      final path = '$tp/$pName';
      await writeNativeFile(path, _generatedPackBytes!);
      const platform = MethodChannel('com.piglix.shader/launcher');
      await platform.invokeMethod('openWithMinecraft', {'filePath': path});
      _snack('Opening $pName in Minecraft...');
    } catch (e) {
      _snack('Error opening Minecraft: $e', isError: true);
    }
  }

  Future<void> _sharePack() async {
    if (_generatedPackBytes == null) return;
    final pName = sanitizeMcpackFileName(
      _generatedPackName ?? _config.packName,
    );
    if (kIsWeb) {
      await _downloadPack();
      return;
    }
    try {
      await cleanupStaleShareTempFiles();
      final tp = await getShareTempDirPath();
      final path = '$tp/$pName';
      await writeNativeFile(path, _generatedPackBytes!);
      const platform = MethodChannel('com.piglix.shader/launcher');
      await platform.invokeMethod('shareFile', {
        'filePath': path,
        'title': 'Share $pName',
      });
    } catch (e) {
      _snack('Share error: $e', isError: true);
    }
  }

  // ── UI BUILD ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    final effectiveIcon =
        _activeLogoBytes ?? widget.uploadedLogoBytes ?? kPiglixLogoBytes;

    Widget wrapBox(
      Widget child, {
      double radius = 10,
      Color? borderColor,
      Color? fillColor,
    }) {
      if (c.isWinter) {
        return Container(
          decoration: BoxDecoration(
            color: fillColor ?? c.card,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: borderColor ?? c.border,
              width: 1.1,
            ),
          ),
          child: child,
        );
      }
      return VVPixelBox(
        fillColor: fillColor ?? c.card,
        borderColor: borderColor ?? c.border,
        borderWidth: 1.2,
        step: 2.0,
        hasShadow: false,
        child: child,
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _confirmDiscardEdits();
        if (ok && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: c.backgroundDeep,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          flexibleSpace: Container(
            decoration: BoxDecoration(
              gradient: WinterDecorations.appBarGradient(c),
              boxShadow: c.isWinter
                  ? WinterDecorations.appBarBottomGlow(c)
                  : null,
            ),
          ),
          elevation: 0,
          toolbarHeight: 52,
          titleSpacing: 6,
          leadingWidth: 46,
          leading: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Center(
              child: wrapBox(
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton(
                    key: const Key('vv_home_btn'),
                    tooltip: 'Home',
                    icon: Icon(
                      Icons.home_rounded,
                      color: c.textPrimary,
                      size: 18,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () async {
                      final ok = await _confirmDiscardEdits();
                      if (ok && context.mounted) {
                        Navigator.of(
                          context,
                        ).popUntil((route) => route.isFirst);
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
          centerTitle: false,
          title: Row(
            children: [
              wrapBox(
                SizedBox(
                  width: 36,
                  height: 36,
                  child: GestureDetector(
                    key: const Key('vv_pack_icon_btn'),
                    onTap: _pickEditorLogo,
                    behavior: HitTestBehavior.opaque,
                    child: Tooltip(
                      message: 'Pack Icon (Tap to change)',
                      child: Center(
                        child: Container(
                          width: 26,
                          height: 26,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color:
                                  _activeLogoBytes != null ||
                                      widget.uploadedLogoBytes != null
                                  ? accent
                                  : c.border,
                              width: 1.0,
                            ),
                          ),
                          child: Image.memory(
                            effectiveIcon,
                            cacheWidth: 96,
                            cacheHeight: 96,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: wrapBox(
                  SizedBox(
                    height: 36,
                    child: GestureDetector(
                      key: const Key('vv_pack_name_btn'),
                      onTap: _showRenameDialog,
                      behavior: HitTestBehavior.opaque,
                      child: Tooltip(
                        message: 'Tap to rename',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              if (c.isWinter) ...[
                                WinterSnowflakeIcon(
                                  size: 13,
                                  color: c.accentGold,
                                ),
                                const SizedBox(width: 5),
                              ],
                              Expanded(
                                child: ValueListenableBuilder<String>(
                                  valueListenable: _packNameNotifier,
                                  builder: (_, name, _) => Text(
                                    name,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.edit_rounded,
                                color: (c.isWinter ? c.accentGoldText : accent)
                                    .withValues(alpha: 0.9),
                                size: 13,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            ValueListenableBuilder<int>(
              valueListenable: _undoRevision,
              builder: (_, _, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 32,
                    height: 36,
                    child: IconButton(
                      key: const Key('vv_undo_btn'),
                      tooltip: 'Undo',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.undo_rounded,
                        color: _undoHistory.canUndo
                            ? c.textPrimary
                            : c.textMuted.withValues(alpha: 0.4),
                        size: 18,
                      ),
                      onPressed: _undoHistory.canUndo ? _undo : null,
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    height: 36,
                    child: IconButton(
                      key: const Key('vv_redo_btn'),
                      tooltip: 'Redo',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.redo_rounded,
                        color: _undoHistory.canRedo
                            ? c.textPrimary
                            : c.textMuted.withValues(alpha: 0.4),
                        size: 18,
                      ),
                      onPressed: _undoHistory.canRedo ? _redo : null,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 32,
              height: 36,
              child: IconButton(
                key: const Key('vv_reset_tab_btn'),
                tooltip: 'Reset current tab',
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.restart_alt_rounded,
                  color: c.textSecondary,
                  size: 18,
                ),
                onPressed: () => _resetTab(_tabController.index),
              ),
            ),
            SizedBox(
              width: 32,
              height: 36,
              child: IconButton(
                tooltip: 'How to use in Minecraft',
                padding: EdgeInsets.zero,
                icon: Icon(
                  Icons.help_outline_rounded,
                  color: c.isWinter ? c.accentGoldText : c.textSecondary,
                  size: 18,
                ),
                onPressed: _showActivationGuide,
              ),
            ),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: c.surfaceSolid.withValues(alpha: 0.92),
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicator: c.isWinter
                    ? WinterCandyCaneIndicator(
                        primaryColor: c.primary,
                        stripeColor: const Color(0xFFF4F9FF),
                        thickness: 3.0,
                      )
                    : const BoxDecoration(),
                indicatorWeight: 0.1,
                dividerColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                onTap: (idx) => _tabController.animateTo(idx),
                tabs: List.generate(kVVTabMetas.length, (idx) {
                  final meta = kVVTabMetas[idx];
                  return Tab(
                    key: Key('vv_tab_$idx'),
                    height: 36,
                    child: ValueListenableBuilder<int>(
                      valueListenable: _tabIndexNotifier,
                      builder: (_, selectedIdx, _) {
                        final isSel = selectedIdx == idx;
                        if (c.isWinter) {
                          return Container(
                            height: 34,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? c.primary.withValues(alpha: 0.24)
                                  : c.cardElevated,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: isSel ? c.primary : c.border,
                                width: isSel ? 1.4 : 1.0,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                meta.label,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: isSel ? c.textPrimary : c.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: isSel
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                          );
                        }

                        return VVPixelBox(
                          fillColor: isSel
                              ? accent.withValues(alpha: 0.22)
                              : c.card,
                          borderColor: isSel ? accent : c.border,
                          borderWidth: isSel ? 1.6 : 1.1,
                          step: 2.5,
                          hasShadow: isSel,
                          clipContents: false,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: SizedBox(
                            height: 34,
                            child: Center(
                              child: Text(
                                meta.label,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: isSel ? c.textPrimary : c.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: isSel
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: WinterDecorations.backgroundGradient(c),
          ),
          child: PreviewMotionScope(
            controller: _motionController,
            child: TabBarView(
              controller: _tabController,
            children: [
              PreviewMotionTabScope(
                tabIndex: 0,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVSkyTimeTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 1,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVLightShadowsTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 2,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVFogAirTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 3,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVWaterTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 4,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVColorMoodTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 5,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVBiomesTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 6,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVSurfaceTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 7,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVPerformanceTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                  ),
                ),
              ),
              PreviewMotionTabScope(
                tabIndex: 8,
                child: ValueListenableBuilder<int>(
                  valueListenable: _discreteRevision,
                  builder: (_, _, _) => VVExportTab(
                    config: _config,
                    configListenable: _configNotifier,
                    onConfigChanged: _updateConfig,
                    packIconBytes: effectiveIcon,
                    onPickIcon: _pickEditorLogo,
                    validationReport: _validationReport,
                    validationListenable: _validationNotifier,
                    generatedPackBytes: _generatedPackBytes,
                    generatedPackName: _generatedPackName,
                    onExportPack: _generatePack,
                    onDownloadPack: _generatedPackBytes != null
                        ? _downloadPack
                        : null,
                    onOpenInMinecraft: _generatedPackBytes != null
                        ? _openWithMinecraft
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
        bottomNavigationBar: _buildBottomBar(c, accent),
      ),
    );
  }

  Widget _buildBottomBar(WinterColors c, Color accent) {
    Widget wrapAction(
      Widget child, {
      required VoidCallback? onTap,
      double radius = 14,
    }) {
      if (c.isWinter) {
        return WinterPressButton(
          onTap: onTap,
          height: 48,
          radius: radius,
          isPrimary: false,
          fillColor: c.card,
          borderColor: c.borderStrong,
          padding: EdgeInsets.zero,
          child: child,
        );
      }
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: VVPixelBox(
          fillColor: c.card,
          borderColor: accent,
          borderWidth: 1.4,
          step: 2.5,
          hasShadow: false,
          child: SizedBox(height: 48, width: 48, child: child),
        ),
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: _tabIndexNotifier,
      builder: (context, tabIdx, _) {
        final isFirstTab = tabIdx == 0;
        final isLastTab = tabIdx == kVVTabMetas.length - 1;
        return ValueListenableBuilder<bool>(
          valueListenable: _isGeneratedNotifier,
          builder: (context, isGenerated, _) {
            return Container(
              decoration: BoxDecoration(
                color: c.surfaceSolid,
                border: Border(top: BorderSide(color: c.border)),
              ),
              padding: EdgeInsets.only(
                left: 14,
                right: 14,
                top: 10,
                bottom: 10 + MediaQuery.of(context).padding.bottom,
              ),
              child: (isGenerated && _generatedPackBytes != null)
                  ? Row(
                      children: [
                        Expanded(
                          child: c.isWinter
                              ? WinterPressButton(
                                  onTap: _openWithMinecraft,
                                  height: 48,
                                  radius: 15,
                                  isPrimary: true,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.play_arrow_rounded,
                                        color: c.onPrimary,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'OPEN WITH MINECRAFT',
                                            style: TextStyle(
                                              color: c.onPrimary,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : GestureDetector(
                                  onTap: _openWithMinecraft,
                                  behavior: HitTestBehavior.opaque,
                                  child: VVPixelBox(
                                    fillColor: c.primary,
                                    borderColor: c.primaryHover,
                                    borderWidth: 1.5,
                                    step: 3.0,
                                    hasShadow: true,
                                    child: SizedBox(
                                      height: 48,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.play_arrow_rounded,
                                            color: c.onPrimary,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'OPEN WITH MINECRAFT',
                                                style: TextStyle(
                                                  color: c.onPrimary,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Download .mcpack',
                          child: SizedBox(
                            width: 48,
                            child: wrapAction(
                              onTap: _downloadPack,
                              Icon(
                                Icons.download_rounded,
                                color: c.isWinter ? c.iceHighlight : accent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Share .mcpack',
                          child: SizedBox(
                            width: 48,
                            child: wrapAction(
                              onTap: _sharePack,
                              Icon(
                                Icons.share_rounded,
                                color: c.isWinter ? c.iceHighlight : accent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        if (!isFirstTab) ...[
                          c.isWinter
                              ? WinterPressButton(
                                  onTap: () => _tabController.animateTo(
                                    _tabController.index - 1,
                                  ),
                                  height: 48,
                                  radius: 14,
                                  isPrimary: false,
                                  fillColor: c.card,
                                  borderColor: c.borderStrong,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.arrow_back_rounded,
                                        size: 16,
                                        color: c.textSecondary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Back',
                                        style: TextStyle(
                                          color: c.textPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : GestureDetector(
                                  onTap: () => _tabController.animateTo(
                                    _tabController.index - 1,
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  child: VVPixelBox(
                                    fillColor: c.card,
                                    borderColor: c.border,
                                    borderWidth: 1.4,
                                    step: 2.5,
                                    hasShadow: false,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    child: SizedBox(
                                      height: 48,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.arrow_back_rounded,
                                            size: 16,
                                            color: c.textSecondary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Back',
                                            style: TextStyle(
                                              color: c.textSecondary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: isLastTab
                              ? ValueListenableBuilder<ValidationReport>(
                                  valueListenable: _validationNotifier,
                                  builder: (_, validation, _) =>
                                      _buildBottomForwardButton(
                                        colors: c,
                                        accent: accent,
                                        isLastTab: true,
                                        canExport: validation.isValid,
                                      ),
                                )
                              : _buildBottomForwardButton(
                                  colors: c,
                                  accent: accent,
                                  isLastTab: false,
                                  canExport: true,
                                ),
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }

  Widget _buildBottomForwardButton({
    required WinterColors colors,
    required Color accent,
    required bool isLastTab,
    required bool canExport,
  }) {
    final active = !isLastTab || canExport;
    final onTap = isLastTab
        ? (canExport ? _generatePack : null)
        : () => _tabController.animateTo(_tabController.index + 1);

    final innerRow = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isLastTab ? Icons.auto_awesome_rounded : Icons.arrow_forward_rounded,
            size: 18,
            color: active ? colors.onPrimary : colors.textMuted,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isLastTab ? 'GENERATE .MCPACK' : 'NEXT TAB',
                style: TextStyle(
                  color: active ? colors.onPrimary : colors.textMuted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (colors.isWinter) {
      return WinterPressButton(
        onTap: onTap,
        height: 48,
        radius: 15,
        isPrimary: true,
        child: innerRow,
      );
    }

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: VVPixelBox(
        fillColor: active ? accent : colors.surface,
        borderColor: active ? colors.primaryHover : colors.border,
        borderWidth: 1.5,
        step: 3.0,
        hasShadow: active,
        clipContents: false,
        child: SizedBox(height: 48, child: innerRow),
      ),
    );
  }
}

class VVCompileProgressDialog extends StatefulWidget {
  final Future<void> Function(
    ValueNotifier<double> progressN,
    ValueNotifier<String> statusN,
  )
  onCompile;

  const VVCompileProgressDialog({super.key, required this.onCompile});

  @override
  State<VVCompileProgressDialog> createState() =>
      _VVCompileProgressDialogState();
}

class _VVCompileProgressDialogState extends State<VVCompileProgressDialog>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> progressN = ValueNotifier<double>(0.05);
  final ValueNotifier<String> statusN = ValueNotifier<String>(
    'Preparing Vibrant Visuals pack...',
  );
  late final AnimationController _animCtrl;
  late final List<int> _tileRank = _buildShuffledRank();
  double _visualProgress = 0.05;
  bool _disableAnimations = false;

  static const int _gridSize = 16;

  static List<int> _buildShuffledRank() {
    final total = _gridSize * _gridSize;
    final order = List<int>.generate(total, (i) => i);
    order.shuffle(math.Random(DateTime.now().microsecondsSinceEpoch));
    final rank = List<int>.filled(total, 0);
    for (var r = 0; r < total; r++) {
      rank[order[r]] = r;
    }
    return rank;
  }

  void _syncVisualProgress() {
    final target = progressN.value.clamp(0.0, 1.0);
    if (target >= 1.0) {
      _visualProgress = 1.0;
      return;
    }
    if (_disableAnimations) {
      _visualProgress = target;
      return;
    }
    final ceiling = math.max(target, math.min(0.92, target + 0.16));
    if (_visualProgress < target) {
      _visualProgress =
          (_visualProgress + (target - _visualProgress) * 0.25 + 0.008).clamp(
            0.0,
            ceiling,
          );
    } else if (_visualProgress < ceiling) {
      _visualProgress = (_visualProgress + 0.0045).clamp(0.0, ceiling);
    }
  }

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..addListener(_onTick);
    progressN.addListener(_onProgressChanged);

    widget.onCompile(progressN, statusN);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disable != _disableAnimations || (!_animCtrl.isAnimating && !disable)) {
      _disableAnimations = disable;
      if (_disableAnimations) {
        _animCtrl.stop();
        _visualProgress = progressN.value.clamp(0.0, 1.0);
      } else if (!_animCtrl.isAnimating) {
        _animCtrl.repeat();
      }
    }
  }

  void _onTick() {
    _syncVisualProgress();
  }

  void _onProgressChanged() {
    final target = progressN.value.clamp(0.0, 1.0);
    if (target >= 1.0 || _disableAnimations) {
      _visualProgress = target;
    } else if (target > _visualProgress) {
      _visualProgress = target;
    }
  }

  @override
  void dispose() {
    progressN.removeListener(_onProgressChanged);
    _animCtrl.dispose();
    progressN.dispose();
    statusN.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final dialogContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 156,
            height: 156,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.backgroundDeep,
              borderRadius: c.isWinter ? BorderRadius.circular(14) : null,
              border: Border.all(color: c.borderStrong, width: 2),
              boxShadow: [
                BoxShadow(
                  color: c.primary.withValues(alpha: 0.16),
                  blurRadius: 14,
                ),
              ],
            ),
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: Listenable.merge([_animCtrl, progressN]),
                builder: (context, _) {
                  final effective = _disableAnimations
                      ? progressN.value.clamp(0.0, 1.0)
                      : _visualProgress;
                  return CustomPaint(
                    painter: _CreeperMosaicPainter(
                      progress: effective,
                      tileRank: _tileRank,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (c.isWinter) ...[
              WinterLoadingSnowflake(size: 16, color: c.accentGold),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                'BUILDING SHADER PACK',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.textPrimary,
                  fontFamily: 'PixelifySans',
                  fontWeight: FontWeight.w700,
                  fontSize: 15.5,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Center(
          child: Container(
            width: 52,
            height: 3,
            decoration: BoxDecoration(
              color: c.primary,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: Listenable.merge([_animCtrl, progressN]),
            builder: (context, _) {
              final effective = _disableAnimations
                  ? progressN.value.clamp(0.0, 1.0)
                  : _visualProgress;
              return _MinecraftProgressBar(progress: effective);
            },
          ),
        ),
        const SizedBox(height: 10),
        AnimatedBuilder(
          animation: Listenable.merge([_animCtrl, progressN, statusN]),
          builder: (context, _) {
            final effective = _disableAnimations
                ? progressN.value.clamp(0.0, 1.0)
                : _visualProgress;
            final pct = (effective.clamp(0.0, 1.0) * 100).floor();
            final cleanStatus = statusN.value.replaceAll(RegExp(r'\.+$'), '');
            final displayStatus = effective >= 1.0 ? 'Done!' : cleanStatus;
            return Row(
              children: [
                Expanded(
                  child: Text(
                    '$displayStatus…',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontFamily: 'PixelifySans',
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      letterSpacing: 0.4,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$pct%',
                  style: TextStyle(
                    color: c.isWinter ? c.accentGoldText : c.primary,
                    fontFamily: 'PixelifySans',
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 348),
            child: c.isWinter
                ? Container(
                    decoration: WinterDecorations.frostedCard(
                      c,
                      elevated: true,
                      highlighted: true,
                      radius: 24,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                    child: dialogContent,
                  )
                : VVPixelBox(
                    fillColor: c.surfaceSolid,
                    borderColor: c.primary,
                    borderWidth: 2.0,
                    step: 3.0,
                    hasShadow: true,
                    innerHighlightAlpha: 0.14,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                    child: dialogContent,
                  ),
          ),
        ),
      ),
    );
  }
}

/// 16x16 pixel-tile Creeper mosaic reveal matching the Piglix obsidian & emerald theme.
class _CreeperMosaicPainter extends CustomPainter {
  final double progress;
  final List<int> tileRank;

  const _CreeperMosaicPainter({required this.progress, required this.tileRank});

  static const int _n = 16;
  static const List<String> _face = [
    '........',
    '........',
    '.XX..XX.',
    '.XX..XX.',
    '...XX...',
    '..XXXX..',
    '..XXXX..',
    '..X..X..',
  ];

  // Emerald shades matching Piglix Shader Maker's primary palette (#22C55E).
  static const List<Color> _emeralds = [
    Color(0xFF22C55E),
    Color(0xFF16A34A),
    Color(0xFF4ADE80),
    Color(0xFF15803D),
    Color(0xFF34D399),
  ];

  static bool _isFace(int x, int y) => _face[y >> 1][x >> 1] == 'X';

  static double _hash(int i) {
    final s = math.sin(i * 127.1) * 43758.5453;
    return s - s.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF060A10),
    );

    final cellW = size.width / _n;
    final cellH = size.height / _n;
    final done = (progress.clamp(0.0, 1.0) * (_n * _n)).floor();

    final tilePaint = Paint()..style = PaintingStyle.fill;
    final shadePaint = Paint()..color = Colors.black.withValues(alpha: 0.16);
    final gridPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (var y = 0; y < _n; y++) {
      for (var x = 0; x < _n; x++) {
        final i = y * _n + x;
        final px = x * cellW;
        final py = y * cellH;
        final rect = Rect.fromLTWH(px, py, cellW, cellH);
        final r = tileRank[i];
        final isFace = _isFace(x, y);

        if (r < done) {
          if (isFace) {
            tilePaint.color = const Color(0xFF05080D);
            canvas.drawRect(rect, tilePaint);
          } else {
            final shadeIdx = (_hash(i) * _emeralds.length).floor();
            tilePaint.color = _emeralds[shadeIdx];
            canvas.drawRect(rect, tilePaint);
            canvas.drawRect(
              Rect.fromLTWH(
                px,
                py + cellH - math.max(2.0, cellH * 0.16),
                cellW,
                math.max(2.0, cellH * 0.16),
              ),
              shadePaint,
            );
          }
          final delta = done - r;
          if (delta < 6) {
            final flashAlpha = (0.50 - delta * 0.08).clamp(0.0, 0.50);
            tilePaint.color = Colors.white.withValues(alpha: flashAlpha);
            canvas.drawRect(rect, tilePaint);
          }
        } else {
          tilePaint.color = isFace
              ? const Color(0xFF0A1019)
              : const Color(0xFF131D2B);
          canvas.drawRect(rect, tilePaint);
        }

        canvas.drawRect(
          Rect.fromLTWH(px + 0.4, py + 0.4, cellW - 0.8, cellH - 0.8),
          gridPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CreeperMosaicPainter oldDelegate) {
    final oldDone = (oldDelegate.progress.clamp(0.0, 1.0) * (_n * _n)).floor();
    final newDone = (progress.clamp(0.0, 1.0) * (_n * _n)).floor();
    return oldDone != newDone || !identical(oldDelegate.tileRank, tileRank);
  }
}

/// 20-segment beveled emerald pixel loading bar matching the app theme.
class _MinecraftProgressBar extends StatelessWidget {
  final double progress;

  const _MinecraftProgressBar({required this.progress});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      width: double.infinity,
      child: CustomPaint(
        painter: _MinecraftProgressBarPainter(progress: progress),
      ),
    );
  }
}

class _MinecraftProgressBarPainter extends CustomPainter {
  final double progress;

  const _MinecraftProgressBarPainter({required this.progress});

  static const int _segments = 20;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Dark frame + slate pixel border
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF060A10),
    );
    canvas.drawRect(
      Rect.fromLTWH(1, 1, size.width - 2, size.height - 2),
      Paint()
        ..color = kVVBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    const pad = 3.5;
    const gap = 2.0;
    final innerW = size.width - pad * 2;
    final segW = (innerW - gap * (_segments - 1)) / _segments;
    final segH = size.height - pad * 2;
    final litCount = (progress.clamp(0.0, 1.0) * _segments).floor();

    final unlitPaint = Paint()..color = const Color(0xFF131D2B);
    final bodyPaint = Paint()..color = kVVPrimary;
    final hiPaint = Paint()..color = const Color(0xFF86EFAC);
    final loPaint = Paint()..color = const Color(0xFF15803D);

    for (var i = 0; i < _segments; i++) {
      final x = pad + i * (segW + gap);
      final segRect = Rect.fromLTWH(x, pad, segW, segH);
      if (i < litCount) {
        canvas.drawRect(segRect, bodyPaint);
        canvas.drawRect(Rect.fromLTWH(x, pad, segW, 2.5), hiPaint);
        canvas.drawRect(Rect.fromLTWH(x, pad + segH - 2.5, segW, 2.5), loPaint);
      } else {
        canvas.drawRect(segRect, unlitPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MinecraftProgressBarPainter oldDelegate) {
    final oldLit = (oldDelegate.progress.clamp(0.0, 1.0) * _segments).floor();
    final newLit = (progress.clamp(0.0, 1.0) * _segments).floor();
    return oldLit != newLit;
  }
}

class _RenameShaderDialog extends StatefulWidget {
  final String initialName;
  final ValueChanged<String> onSave;

  const _RenameShaderDialog({required this.initialName, required this.onSave});

  @override
  State<_RenameShaderDialog> createState() => _RenameShaderDialogState();
}

class _RenameShaderDialogState extends State<_RenameShaderDialog> {
  late final TextEditingController _ctrl;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialName);
    _ctrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _ctrl.text.length,
    );
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final accent = c.primary;
    return AlertDialog(
      backgroundColor: c.surfaceSolid,
      shape: RoundedRectangleBorder(
        borderRadius: WinterDecorations.dialogBorderRadius,
        side: BorderSide(color: c.borderStrong, width: 1.2),
      ),
      title: Text(
        'Pack Shader Name',
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: TextField(
        controller: _ctrl,
        focusNode: _focusNode,
        autofocus: true,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
        enableInteractiveSelection: true,
        cursorColor: accent,
        onSubmitted: (next) {
          final trimmed = next.trim();
          if (trimmed.isNotEmpty) {
            widget.onSave(trimmed);
          }
          Navigator.pop(context);
        },
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          hintText: 'Enter shader name',
          hintStyle: TextStyle(color: c.textMuted),
          filled: true,
          fillColor: c.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: c.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: accent, width: 1.5),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: c.onPrimary,
          ),
          onPressed: () {
            final next = _ctrl.text.trim();
            if (next.isNotEmpty) {
              widget.onSave(next);
            }
            Navigator.pop(context);
          },
          child: const Text(
            'Save',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _DiscardEditsDialog extends StatelessWidget {
  final String packName;
  final Uint8List packIconBytes;

  const _DiscardEditsDialog({
    required this.packName,
    required this.packIconBytes,
  });

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final warnColor = c.warning;
    final bodyColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
          decoration: BoxDecoration(
            color: c.appBarStart,
            borderRadius: c.isWinter
                ? const BorderRadius.vertical(top: Radius.circular(23))
                : null,
            border: Border(bottom: BorderSide(color: c.border, width: 1.2)),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: warnColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: warnColor.withValues(alpha: 0.70),
                    width: 1.2,
                  ),
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: warnColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Discard Edits?',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Unsaved shader changes',
                      style: TextStyle(
                        color: c.isWinter ? c.accentGoldText : warnColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Keep Editing',
                onPressed: () => Navigator.pop(context, false),
                icon: Icon(
                  Icons.close_rounded,
                  color: c.textSecondary,
                  size: 20,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                splashRadius: 18,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: c.cardElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border, width: 1.1),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: c.border),
                      ),
                      child: Image.memory(
                        packIconBytes,
                        cacheWidth: 96,
                        cacheHeight: 96,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        packName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: warnColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: warnColor.withValues(alpha: 0.45),
                          width: 1.0,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        'UNSAVED',
                        style: TextStyle(
                          color: c.isWinter ? c.accentGoldText : warnColor,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Going home will discard your unsaved edits for this shader pack. Do you want to keep editing or discard?',
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Keep Editing',
                      child: WinterPressButton(
                        key: const Key('vv_discard_keep_btn'),
                        onTap: () => Navigator.pop(context, false),
                        height: 46,
                        radius: 14,
                        isPrimary: false,
                        fillColor: c.card,
                        borderColor: c.secondary.withValues(alpha: 0.75),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.edit_rounded,
                                size: 15,
                                color: c.secondaryText,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Keep Editing',
                                style: TextStyle(
                                  color: c.secondaryText,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Discard',
                      child: WinterPressButton(
                        key: const Key('vv_discard_confirm_btn'),
                        onTap: () => Navigator.pop(context, true),
                        height: 46,
                        radius: 14,
                        isPrimary: false,
                        fillColor: c.error,
                        borderColor: c.error,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Discard',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: c.isWinter
              ? Container(
                  decoration: WinterDecorations.frostedCard(
                    c,
                    elevated: true,
                    radius: 24,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: bodyColumn,
                )
              : VVPixelBox(
                  fillColor: c.surfaceSolid,
                  borderColor: warnColor.withValues(alpha: 0.60),
                  borderWidth: 1.8,
                  step: 3.5,
                  hasShadow: true,
                  innerHighlightAlpha: 0.12,
                  child: bodyColumn,
                ),
        ),
      ),
    );
  }
}

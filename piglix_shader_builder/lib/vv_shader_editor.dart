// vv_shader_editor.dart — 9-Tab Vibrant Visuals Shader Editor Screen
import 'dart:async';
import 'dart:math' as math;
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import 'io_stub.dart' if (dart.library.io) 'io_real.dart';
import 'my_shaders_screen.dart';
import 'piglix_logo_data.dart';
import 'preview_motion_controller.dart';
import 'shader_presets.dart';
import 'vv_biomes.dart';
import 'vv_config.dart';
import 'vv_draft_store.dart';
import 'vv_editor_widgets.dart';
import 'vv_generator.dart';
import 'vv_global_nav_bar.dart';
import 'vv_import.dart';
import 'vv_tab_previews.dart';
import 'vv_tabs_visual.dart';
import 'vv_tabs_world.dart';
import 'vv_guide_modal.dart';
import 'vv_pack_exporter.dart';
import 'analytics_service.dart';
import 'features/ai_shader_studio/ai_shader_studio_screen.dart';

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
  final VVShaderConfig? initialUndoSnapshot;
  final String? migrationNotice;
  final int initialTabIndex;
  final PreviewUiTier? previewUiTier;
  final bool allowPreviewTickerInTests;
  final bool popToCallerOnAiTab;

  const ShaderEditorScreen({
    super.key,
    required this.uploadedShaderBytes,
    required this.uploadedShaderName,
    required this.uploadedLogoBytes,
    required this.shaderName,
    this.presetConfig,
    this.initialVVConfig,
    this.initialUndoSnapshot,
    this.migrationNotice,
    this.initialTabIndex = 0,
    this.previewUiTier,
    this.allowPreviewTickerInTests = false,
    this.popToCallerOnAiTab = false,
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
    _baselineConfig = widget.initialUndoSnapshot ?? initialConfig;
    if (widget.initialUndoSnapshot != null &&
        !EditorDraftStore.configsEqual(
          widget.initialUndoSnapshot!,
          initialConfig,
        )) {
      _undoHistory.record(widget.initialUndoSnapshot!);
      _undoRevision.value++;
    }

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
    showDialog<void>(
      context: context,
      builder: (ctx) => _RenameShaderDialog(
        initialName: _config.packName,
        onSave: (next) {
          _updateConfig(_config.copyWith(packName: next));
        },
      ),
    );
  }

  Future<void> _navigateFromEditor(VoidCallback action) async {
    final ok = await _confirmDiscardEdits();
    if (ok && mounted) {
      action();
    }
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

    final result = await showDialog<bool>(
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
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          VVCompileProgressDialog(onCompile: (p, s) => _doCompile(p, s)),
    ).whenComplete(() {
      _isCompiling = false;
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
    try {
      final msg = await downloadMcpackBytes(
        bytes: _generatedPackBytes!,
        fileName: pName,
      );
      if (!mounted) return;
      _snack(msg);
    } catch (e) {
      if (!mounted) return;
      _snack(
        UserShaderStore.formatStorageError(
          e,
          prefix: 'Could not save to Downloads — use Share instead',
        ),
        isError: true,
      );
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
    const accent = kVVPrimary;
    final effectiveIcon =
        _activeLogoBytes ?? widget.uploadedLogoBytes ?? kPiglixLogoBytes;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await _confirmDiscardEdits();
        if (ok && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: kVVBackground,
        appBar: AppBar(
          backgroundColor: kVVSurface,
          elevation: 0,
          toolbarHeight: 52,
          automaticallyImplyLeading: false,
          titleSpacing: 12,
          centerTitle: false,
          title: Row(
            children: [
              // 1. Pack Image / Icon (Separate VVPixelBox, consistent 36px height)
              VVPixelBox(
                fillColor: kVVCard,
                borderColor: kVVBorder,
                borderWidth: 1.2,
                step: 2.0,
                hasShadow: false,
                child: SizedBox(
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
                            borderRadius: BorderRadius.circular(2),
                            border: Border.all(
                              color:
                                  _activeLogoBytes != null ||
                                      widget.uploadedLogoBytes != null
                                  ? accent
                                  : kVVBorder,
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

              // 2. Shader / Pack Name (Separate VVPixelBox, consistent 36px height & padding)
              Expanded(
                child: VVPixelBox(
                  fillColor: kVVCard,
                  borderColor: kVVBorder,
                  borderWidth: 1.2,
                  step: 2.0,
                  hasShadow: false,
                  child: SizedBox(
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
                              Expanded(
                                child: ValueListenableBuilder<String>(
                                  valueListenable: _packNameNotifier,
                                  builder: (_, name, _) => Text(
                                    name,
                                    style: const TextStyle(
                                      color: Colors.white,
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
                                color: accent.withValues(alpha: 0.8),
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
                    height: 32,
                    child: IconButton(
                      key: const Key('vv_undo_btn'),
                      tooltip: 'Undo',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.undo_rounded,
                        color: _undoHistory.canUndo
                            ? Colors.white
                            : Colors.white24,
                        size: 18,
                      ),
                      onPressed: _undoHistory.canUndo ? _undo : null,
                    ),
                  ),
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: IconButton(
                      key: const Key('vv_redo_btn'),
                      tooltip: 'Redo',
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.redo_rounded,
                        color: _undoHistory.canRedo
                            ? Colors.white
                            : Colors.white24,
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
              height: 32,
              child: IconButton(
                key: const Key('vv_reset_tab_btn'),
                tooltip: 'Reset current tab',
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.restart_alt_rounded,
                  color: Colors.white70,
                  size: 18,
                ),
                onPressed: () => _resetTab(_tabController.index),
              ),
            ),
            SizedBox(
              width: 32,
              height: 32,
              child: IconButton(
                tooltip: 'How to use in Minecraft',
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.help_outline_rounded,
                  color: Colors.white70,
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
              decoration: const BoxDecoration(
                color: kVVSurface,
                border: Border(bottom: BorderSide(color: kVVBorder)),
              ),
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicator: const BoxDecoration(),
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
                        return VVPixelBox(
                          fillColor: isSel
                              ? kVVPrimary.withValues(alpha: 0.22)
                              : kVVCard,
                          borderColor: isSel ? kVVPrimary : kVVBorder,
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
                                  color: isSel
                                      ? Colors.white
                                      : const Color(0xFFCBD5E1),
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
        body: PreviewMotionScope(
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
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildBottomBar(accent),
            VvGlobalBottomNav(
              currentTab: VvNavTab.builder,
              onOpenHome: () => _navigateFromEditor(
                () => Navigator.of(context).popUntil((r) => r.isFirst),
              ),
              onOpenBuilder: () {},
              onOpenAi: () => _navigateFromEditor(() {
                if (widget.popToCallerOnAiTab &&
                    Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                  return;
                }
                fastPushReplacement(
                  context,
                  AiShaderStudioScreen(
                    initialConfig: VVShaderConfig(packName: _config.packName),
                    uploadedLogoBytes: _activeLogoBytes,
                    uploadedShaderBytes: widget.uploadedShaderBytes,
                    uploadedShaderName: widget.uploadedShaderName,
                    entrySource: 'builder_nav',
                  ),
                );
              }),
              onOpenSaved: () => _navigateFromEditor(
                () => fastPushReplacement(context, const MyShadersScreen()),
              ),
              onOpenPresets: () => _navigateFromEditor(
                () => fastPushReplacement(
                  context,
                  ShaderPresetsScreen(
                    onSelectPreset: (preset) {
                      fastPushReplacement(
                        context,
                        ShaderEditorScreen(
                          uploadedShaderBytes: null,
                          uploadedShaderName: null,
                          uploadedLogoBytes: null,
                          shaderName: preset.name,
                          initialVVConfig: preset.vvConfig?.copyWith(
                            packName: preset.name,
                          ),
                          presetConfig: preset.vvConfig == null ? preset : null,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar(Color accent) {
    return ValueListenableBuilder<int>(
      valueListenable: _tabIndexNotifier,
      builder: (context, tabIdx, _) {
        final isFirstTab = tabIdx == 0;
        final isLastTab = tabIdx == kVVTabMetas.length - 1;
        return ValueListenableBuilder<bool>(
          valueListenable: _isGeneratedNotifier,
          builder: (context, isGenerated, _) {
            return Container(
              decoration: const BoxDecoration(
                color: kVVSurface,
                border: Border(top: BorderSide(color: kVVBorder)),
              ),
              padding: const EdgeInsets.only(
                left: 14,
                right: 14,
                top: 10,
                bottom: 10,
              ),
              child: (isGenerated && _generatedPackBytes != null)
                  ? Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _openWithMinecraft,
                            behavior: HitTestBehavior.opaque,
                            child: VVPixelBox(
                              fillColor: const Color(0xFF22C55E),
                              borderColor: const Color(0xFF86EFAC),
                              borderWidth: 1.5,
                              step: 3.0,
                              hasShadow: true,
                              child: const SizedBox(
                                height: 48,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.black,
                                    ),
                                    SizedBox(width: 6),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'OPEN WITH MINECRAFT',
                                          style: TextStyle(
                                            color: Colors.black,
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
                          child: GestureDetector(
                            onTap: _downloadPack,
                            behavior: HitTestBehavior.opaque,
                            child: VVPixelBox(
                              fillColor: kVVCard,
                              borderColor: accent,
                              borderWidth: 1.4,
                              step: 2.5,
                              hasShadow: false,
                              child: SizedBox(
                                height: 48,
                                width: 48,
                                child: Icon(
                                  Icons.download_rounded,
                                  color: accent,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Share .mcpack',
                          child: GestureDetector(
                            onTap: _sharePack,
                            behavior: HitTestBehavior.opaque,
                            child: VVPixelBox(
                              fillColor: kVVCard,
                              borderColor: accent,
                              borderWidth: 1.4,
                              step: 2.5,
                              hasShadow: false,
                              child: SizedBox(
                                height: 48,
                                width: 48,
                                child: Icon(Icons.share_rounded, color: accent),
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        if (!isFirstTab) ...[
                          GestureDetector(
                            onTap: () => _tabController.animateTo(
                              _tabController.index - 1,
                            ),
                            behavior: HitTestBehavior.opaque,
                            child: VVPixelBox(
                              fillColor: kVVCard,
                              borderColor: kVVBorder,
                              borderWidth: 1.4,
                              step: 2.5,
                              hasShadow: false,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: const SizedBox(
                                height: 46,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.arrow_back_rounded,
                                      size: 16,
                                      color: Colors.white70,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Back',
                                      style: TextStyle(
                                        color: Colors.white70,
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
                                        accent: accent,
                                        isLastTab: true,
                                        canExport: validation.isValid,
                                      ),
                                )
                              : _buildBottomForwardButton(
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
    required Color accent,
    required bool isLastTab,
    required bool canExport,
  }) {
    final active = !isLastTab || canExport;
    return GestureDetector(
      onTap: isLastTab
          ? (canExport ? _generatePack : null)
          : () => _tabController.animateTo(_tabController.index + 1),
      behavior: HitTestBehavior.opaque,
      child: VVPixelBox(
        fillColor: active ? accent : Colors.white12,
        borderColor: active ? const Color(0xFF86EFAC) : kVVBorder,
        borderWidth: 1.5,
        step: 3.0,
        hasShadow: active,
        clipContents: false,
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isLastTab
                      ? Icons.auto_awesome_rounded
                      : Icons.arrow_forward_rounded,
                  size: 18,
                  color: active ? Colors.black : Colors.white38,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      isLastTab ? 'GENERATE .MCPACK' : 'NEXT TAB',
                      style: TextStyle(
                        color: active ? Colors.black : Colors.white38,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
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
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 348),
            child: VVPixelBox(
              fillColor: kVVSurface,
              borderColor: kVVPrimary,
              borderWidth: 2.0,
              step: 3.0,
              hasShadow: true,
              innerHighlightAlpha: 0.14,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. 16x16 Pixel-Tile Creeper Mosaic Canvas (themed emerald on obsidian)
                  Center(
                    child: Container(
                      width: 156,
                      height: 156,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: kVVBackground,
                        border: Border.all(color: kVVBorder, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: kVVPrimary.withValues(alpha: 0.14),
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

                  // 2. Title & Emerald Accent Rule
                  const Text(
                    'BUILDING SHADER PACK',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontFamily: 'PixelifySans',
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      letterSpacing: 0.8,
                      shadows: [
                        Shadow(color: Color(0xFF06090E), offset: Offset(2, 2)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Center(
                    child: Container(
                      width: 48,
                      height: 3,
                      decoration: BoxDecoration(
                        color: kVVPrimary,
                        borderRadius: BorderRadius.circular(1.5),
                        boxShadow: [
                          BoxShadow(
                            color: kVVPrimary.withValues(alpha: 0.6),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. 20-Segment Stepped Pixel Progress Bar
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

                  // 4. Status + Live Percentage Readout
                  AnimatedBuilder(
                    animation: Listenable.merge([
                      _animCtrl,
                      progressN,
                      statusN,
                    ]),
                    builder: (context, _) {
                      final effective = _disableAnimations
                          ? progressN.value.clamp(0.0, 1.0)
                          : _visualProgress;
                      final pct = (effective.clamp(0.0, 1.0) * 100).floor();
                      final cleanStatus = statusN.value.replaceAll(
                        RegExp(r'\.+$'),
                        '',
                      );
                      final displayStatus = effective >= 1.0
                          ? 'Done!'
                          : cleanStatus;
                      return Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$displayStatus…',
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontFamily: 'PixelifySans',
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                                letterSpacing: 0.4,
                                shadows: [
                                  Shadow(
                                    color: Color(0xFF06090E),
                                    offset: Offset(1.5, 1.5),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$pct%',
                            style: const TextStyle(
                              color: Color(0xFF86EFAC),
                              fontFamily: 'PixelifySans',
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              letterSpacing: 0.5,
                              shadows: [
                                Shadow(
                                  color: Color(0xFF06090E),
                                  offset: Offset(1.5, 1.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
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
    const accent = kVVPrimary;
    return AlertDialog(
      backgroundColor: kVVSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: kVVBorder, width: 1.2),
      ),
      title: const Text(
        'Pack Shader Name',
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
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
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          hintText: 'Enter shader name',
          hintStyle: const TextStyle(color: Color(0xFF64748B)),
          filled: true,
          fillColor: kVVCard,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kVVBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: accent, width: 1.5),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'Cancel',
            style: TextStyle(color: Color(0xFF94A3B8)),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: Colors.black,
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

  static const Color _warnAmber = Color(0xFFE5A04A);
  static const Color _warnAmberBright = Color(0xFFFBBF24);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: VVPixelBox(
            fillColor: kVVSurface,
            borderColor: _warnAmber.withValues(alpha: 0.60),
            borderWidth: 1.8,
            step: 3.5,
            hasShadow: true,
            innerHighlightAlpha: 0.12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Header bar matching VVMinecraftGuideModal
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0C131D),
                    border: Border(
                      bottom: BorderSide(color: kVVBorder, width: 1.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      VVPixelBox(
                        fillColor: _warnAmber.withValues(alpha: 0.16),
                        borderColor: _warnAmber.withValues(alpha: 0.70),
                        borderWidth: 1.4,
                        step: 2.0,
                        hasShadow: false,
                        child: const SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            Icons.warning_amber_rounded,
                            color: _warnAmberBright,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Discard Edits?',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                letterSpacing: 0.2,
                              ),
                            ),
                            SizedBox(height: 1),
                            Text(
                              'Unsaved shader changes',
                              style: TextStyle(
                                color: _warnAmberBright,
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
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white54,
                          size: 20,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        splashRadius: 18,
                      ),
                    ],
                  ),
                ),

                // 2. Pack preview chip, message & stepped pixel action buttons
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      VVPixelBox(
                        fillColor: kVVCard,
                        borderColor: kVVBorder,
                        borderWidth: 1.2,
                        step: 2.5,
                        hasShadow: false,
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
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(color: kVVBorder),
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
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            VVPixelBox(
                              fillColor: _warnAmber.withValues(alpha: 0.14),
                              borderColor: _warnAmber.withValues(alpha: 0.45),
                              borderWidth: 1.0,
                              step: 1.5,
                              hasShadow: false,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: const Text(
                                'UNSAVED',
                                style: TextStyle(
                                  color: _warnAmberBright,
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
                      const Text(
                        'Leaving the builder will discard your unsaved edits for this shader pack. Do you want to keep editing or discard?',
                        style: TextStyle(
                          color: Colors.white70,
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
                              child: GestureDetector(
                                key: const Key('vv_discard_keep_btn'),
                                onTap: () => Navigator.pop(context, false),
                                behavior: HitTestBehavior.opaque,
                                child: VVPixelBox(
                                  fillColor: kVVCard,
                                  borderColor: kVVPrimary.withValues(
                                    alpha: 0.70,
                                  ),
                                  borderWidth: 1.4,
                                  step: 2.5,
                                  hasShadow: false,
                                  child: const SizedBox(
                                    height: 44,
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.edit_rounded,
                                              size: 15,
                                              color: Color(0xFF86EFAC),
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'Keep Editing',
                                              style: TextStyle(
                                                color: Color(0xFF86EFAC),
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
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Semantics(
                              button: true,
                              label: 'Discard',
                              child: GestureDetector(
                                key: const Key('vv_discard_confirm_btn'),
                                onTap: () => Navigator.pop(context, true),
                                behavior: HitTestBehavior.opaque,
                                child: VVPixelBox(
                                  fillColor: const Color(0xFFDC2626),
                                  borderColor: const Color(
                                    0xFFFCA5A5,
                                  ).withValues(alpha: 0.75),
                                  borderWidth: 1.4,
                                  step: 2.5,
                                  hasShadow: true,
                                  child: const SizedBox(
                                    height: 44,
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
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
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

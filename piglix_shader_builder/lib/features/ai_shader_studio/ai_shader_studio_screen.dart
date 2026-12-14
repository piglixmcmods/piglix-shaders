import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';

import '../../analytics_service.dart';
import '../../minecraft_icons.dart';
import '../../my_shaders_screen.dart';
import '../../shader_presets.dart';
import '../../theme_controller.dart';
import '../../vv_config.dart';
import '../../vv_global_nav_bar.dart';
import '../../vv_pack_exporter.dart';
import '../../vv_shader_editor.dart';
import 'models/ai_credit_state.dart';
import 'models/ai_history_item.dart';
import 'models/shader_ai_patch.dart';
import 'services/ai_credit_service.dart';
import 'services/ai_history_service.dart';
import 'services/shader_ai_service.dart';
import 'services/shader_patch_service.dart';
import 'widgets/ai_credit_exhausted.dart';
import 'widgets/ai_credit_indicator.dart';
import 'widgets/ai_generation_result.dart';
import 'widgets/ai_nether_portal_processing.dart';
import 'widgets/ai_prompt_input.dart';
import 'widgets/ai_prompt_suggestions.dart';
import 'widgets/expandable_prompt_text.dart';
import 'widgets/nether_pixel_box.dart';

class AiShaderStudioScreen extends StatefulWidget {
  final VVShaderConfig initialConfig;
  final Uint8List? uploadedLogoBytes;
  final List<int>? uploadedShaderBytes;
  final String? uploadedShaderName;
  final String entrySource;
  final String? initialPrompt;
  final ShaderAiPatch? initialPendingPatch;

  /// If non-null (when opened from inside [ShaderEditorScreen]), applying a
  /// patch invokes this callback and pops back into the active editor.
  final ValueChanged<VVShaderConfig>? onApplyPatch;

  /// Optional test hook allowing widget tests to bypass initial HTTP sync if desired.
  final bool syncCreditsOnInit;

  /// Optional navigation callbacks & builders for seamless bottom-bar / drawer switching.
  final VoidCallback? onOpenBuilder;
  final VoidCallback? onOpenSaved;
  final WidgetBuilder? savedPageBuilder;
  final VoidCallback? onOpenPresets;
  final WidgetBuilder? presetsPageBuilder;
  final VoidCallback? onOpenUpload;

  const AiShaderStudioScreen({
    super.key,
    required this.initialConfig,
    this.uploadedLogoBytes,
    this.uploadedShaderBytes,
    this.uploadedShaderName,
    this.entrySource = 'home',
    this.initialPrompt,
    this.initialPendingPatch,
    this.onApplyPatch,
    this.syncCreditsOnInit = true,
    this.onOpenBuilder,
    this.onOpenSaved,
    this.savedPageBuilder,
    this.onOpenPresets,
    this.presetsPageBuilder,
    this.onOpenUpload,
  });

  @override
  State<AiShaderStudioScreen> createState() => _AiShaderStudioScreenState();
}

class _AiShaderStudioScreenState extends State<AiShaderStudioScreen> {
  final TextEditingController _promptCtrl = TextEditingController();
  final FocusNode _promptFocus = FocusNode();

  bool _isSyncingCredits = false;
  bool _isGenerating = false;
  bool _isOpeningMinecraft = false;
  bool _isDownloading = false;
  bool get _isExporting => _isOpeningMinecraft || _isDownloading;
  String? _errorMessage;
  String? _syncNotice;
  String? _interestConfirmationMsg;
  bool _loggedExhausted = false;

  ShaderAiPatch? _pendingPatch;
  List<String> _pendingValidationWarnings = const [];

  @override
  void initState() {
    super.initState();
    _promptFocus.addListener(_onFocusChanged);
    if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
      _promptCtrl.text = widget.initialPrompt!;
    }
    if (widget.initialPendingPatch != null) {
      try {
        final preview = ShaderPatchService.applyPatch(
          widget.initialConfig,
          widget.initialPendingPatch!,
        );
        _pendingPatch = widget.initialPendingPatch;
        _pendingValidationWarnings = preview.validationReport.warnings;
      } catch (_) {
        _pendingPatch = widget.initialPendingPatch;
      }
    }
    unawaited(AiHistoryStore.init());
    unawaited(
      AnalyticsService.logAiStudioOpened(
        remainingCredits: AiCreditService.creditState.value.remainingCredits,
        source: widget.entrySource,
      ),
    );
    if (widget.syncCreditsOnInit) {
      unawaited(_syncCredits());
    }
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _promptFocus.removeListener(_onFocusChanged);
    _promptFocus.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncCredits() async {
    if (!mounted) return;
    setState(() {
      _isSyncingCredits = true;
      _syncNotice = null;
    });

    try {
      final st = await AiCreditService.refreshCredits();
      if (!mounted) return;
      if (st.isExhausted && !_loggedExhausted) {
        _loggedExhausted = true;
        unawaited(
          AnalyticsService.logAiCreditsExhausted(totalUsed: st.totalUsed),
        );
      }
      setState(() => _isSyncingCredits = false);
    } on AiCreditServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSyncingCredits = false;
        _syncNotice = e.message;
      });
    }
  }

  bool _isPromptValid() {
    final len = _promptCtrl.text.trim().length;
    return len >= ShaderAiService.minPromptLength &&
        len <= ShaderAiService.maxPromptLength;
  }

  Future<void> _generate() async {
    if (_isGenerating || !_isPromptValid()) return;
    FocusScope.of(context).unfocus();

    final prompt = _promptCtrl.text.trim();
    final currentCredits = AiCreditService.creditState.value;

    unawaited(
      AnalyticsService.logAiPromptSubmitted(
        remainingCredits: currentCredits.remainingCredits,
        promptLength: prompt.length,
      ),
    );

    setState(() {
      _isGenerating = true;
      _errorMessage = null;
      _pendingPatch = null;
      _pendingValidationWarnings = const [];
    });

    final started = DateTime.now();
    try {
      final patch = await ShaderAiService.generateShaderPatch(
        prompt: prompt,
        currentConfig: widget.initialConfig,
      );

      // Persist every credit-consuming AI generation locally even if the user
      // navigated away while waiting for the backend response.
      unawaited(
        AiHistoryStore.recordGeneration(
          prompt: prompt,
          patch: patch,
          targetPackName: widget.initialConfig.packName,
        ),
      );

      if (!mounted) return;

      final appliedPreview = ShaderPatchService.applyPatch(
        widget.initialConfig,
        patch,
      );
      final durationMs = DateTime.now().difference(started).inMilliseconds;
      final cats = patch.categories.map((c) => c.name).toList(growable: false);

      unawaited(
        AnalyticsService.logAiGenerationSuccess(
          remainingCredits:
              patch.remainingCredits ??
              AiCreditService.creditState.value.remainingCredits,
          totalUsed:
              patch.totalUsed ?? AiCreditService.creditState.value.totalUsed,
          modifiedCategories: cats,
          modelId: patch.modelId,
          durationMs: durationMs,
        ),
      );
      unawaited(
        AnalyticsService.logAiPatchPreviewed(
          modifiedCategories: cats,
          changeCount: patch.changes.length,
        ),
      );

      setState(() {
        _isGenerating = false;
        _pendingPatch = patch;
        _pendingValidationWarnings = appliedPreview.validationReport.warnings;
      });
    } on ShaderAiException catch (e) {
      if (!mounted) return;
      final durationMs = DateTime.now().difference(started).inMilliseconds;
      unawaited(
        AnalyticsService.logAiGenerationFailed(
          remainingCredits: AiCreditService.creditState.value.remainingCredits,
          errorCode: e.code,
          durationMs: durationMs,
        ),
      );
      setState(() {
        _isGenerating = false;
        _errorMessage = e.message;
      });
      if (e.code == 'INSUFFICIENT_CREDITS' && !_loggedExhausted) {
        _loggedExhausted = true;
        unawaited(
          AnalyticsService.logAiCreditsExhausted(
            totalUsed: AiCreditService.creditState.value.totalUsed,
          ),
        );
      }
    } on ShaderPatchValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _isGenerating = false;
        _errorMessage =
            'Generated settings failed shader validation (${e.message}). Your credit has not been used.';
      });
    }
  }

  void _applyPendingPatch() {
    final patch = _pendingPatch;
    if (patch == null) return;

    try {
      final applied = ShaderPatchService.applyPatch(
        widget.initialConfig,
        patch,
      );
      final cats = patch.categories.map((c) => c.name).toList(growable: false);
      unawaited(
        AnalyticsService.logAiPatchApplied(
          modifiedCategories: cats,
          changeCount: patch.changes.length,
        ),
      );

      if (widget.onApplyPatch != null) {
        widget.onApplyPatch!(applied.updatedConfig);
        Navigator.pop(context);
        return;
      }

      unawaited(
        fastPush(
          context,
          ShaderEditorScreen(
            uploadedShaderBytes: widget.uploadedShaderBytes,
            uploadedShaderName: widget.uploadedShaderName,
            uploadedLogoBytes: widget.uploadedLogoBytes,
            shaderName: applied.updatedConfig.packName,
            initialVVConfig: applied.updatedConfig,
            initialUndoSnapshot: applied.previousConfig,
            popToCallerOnAiTab: true,
          ),
        ),
      );
    } on ShaderPatchValidationException catch (e) {
      setState(() {
        _errorMessage =
            'Could not apply changes cleanly: ${e.message}. Your original configuration is unchanged.';
      });
    }
  }

  Future<({bool ok, String message})?> _exportPatch({
    required ShaderAiPatch patch,
    required VVShaderConfig baseConfig,
    required bool openInMinecraft,
    List<int>? uploadedShaderBytes,
    Uint8List? uploadedLogoBytes,
    bool showSnackBar = true,
  }) async {
    if (_isExporting) return null;
    setState(() {
      _isOpeningMinecraft = openInMinecraft;
      _isDownloading = !openInMinecraft;
      if (showSnackBar) _errorMessage = null;
    });

    try {
      final applied = ShaderPatchService.applyPatch(baseConfig, patch);
      final compiled = await compileMcpackFromConfig(
        config: applied.updatedConfig,
        uploadedShaderBytes: uploadedShaderBytes,
        uploadedLogoBytes: uploadedLogoBytes,
      );
      final statusMsg = openInMinecraft
          ? await launchMcpackInMinecraft(
              bytes: compiled.bytes,
              fileName: compiled.fileName,
            )
          : await downloadMcpackBytes(
              bytes: compiled.bytes,
              fileName: compiled.fileName,
            );
      if (!mounted) return (ok: true, message: statusMsg);
      unawaited(
        AnalyticsService.logAiPatchApplied(
          modifiedCategories: patch.categories
              .map((c) => c.name)
              .toList(growable: false),
          changeCount: patch.changes.length,
        ),
      );
      if (showSnackBar) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(statusMsg),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return (ok: true, message: statusMsg);
    } on ShaderPatchValidationException catch (e) {
      final msg = 'Could not export AI shader cleanly: ${e.message}.';
      if (mounted && showSnackBar) {
        setState(() {
          _errorMessage = msg;
        });
      }
      return (ok: false, message: msg);
    } catch (e) {
      final msg = openInMinecraft
          ? 'Could not open in Minecraft: $e'
          : 'Could not download .mcpack: $e';
      if (mounted && showSnackBar) {
        setState(() {
          _errorMessage = msg;
        });
      }
      return (ok: false, message: msg);
    } finally {
      if (mounted) {
        setState(() {
          _isOpeningMinecraft = false;
          _isDownloading = false;
        });
      }
    }
  }

  Future<void> _openPendingInMinecraft() async {
    final patch = _pendingPatch;
    if (patch == null) return;
    await _exportPatch(
      patch: patch,
      baseConfig: widget.initialConfig,
      openInMinecraft: true,
      uploadedShaderBytes: widget.uploadedShaderBytes,
      uploadedLogoBytes: widget.uploadedLogoBytes,
    );
  }

  Future<void> _downloadPendingPack() async {
    final patch = _pendingPatch;
    if (patch == null) return;
    await _exportPatch(
      patch: patch,
      baseConfig: widget.initialConfig,
      openInMinecraft: false,
      uploadedShaderBytes: widget.uploadedShaderBytes,
      uploadedLogoBytes: widget.uploadedLogoBytes,
    );
  }

  void _editHistoryItemInEditor(AiHistoryItem item) {
    Navigator.pop(context);
    try {
      final base = VVShaderConfig(packName: item.name);
      final applied = ShaderPatchService.applyPatch(base, item.patch);
      if (widget.onApplyPatch != null) {
        widget.onApplyPatch!(applied.updatedConfig);
        Navigator.pop(context);
        return;
      }
      unawaited(
        fastPush(
          context,
          ShaderEditorScreen(
            uploadedShaderBytes: null,
            uploadedShaderName: null,
            uploadedLogoBytes: null,
            shaderName: item.name,
            initialVVConfig: applied.updatedConfig,
            initialUndoSnapshot: applied.previousConfig,
            popToCallerOnAiTab: true,
          ),
        ),
      );
    } on ShaderPatchValidationException catch (e) {
      setState(() {
        _errorMessage = 'Could not open saved AI shader: ${e.message}';
      });
    }
  }

  void _discardPendingPatch() {
    final patch = _pendingPatch;
    if (patch != null) {
      unawaited(
        AnalyticsService.logAiPatchDiscarded(
          modifiedCategories: patch.categories
              .map((c) => c.name)
              .toList(growable: false),
        ),
      );
    }
    setState(() {
      _pendingPatch = null;
      _pendingValidationWarnings = const [];
    });
    final cur = AiCreditService.creditState.value;
    if (cur.isExhausted && !_loggedExhausted) {
      _loggedExhausted = true;
      unawaited(
        AnalyticsService.logAiCreditsExhausted(totalUsed: cur.totalUsed),
      );
    }
  }

  void _loadFromHistory(AiHistoryItem item) {
    Navigator.pop(context);
    try {
      final preview = ShaderPatchService.applyPatch(
        widget.initialConfig,
        item.patch,
      );
      setState(() {
        _promptCtrl.text = item.prompt;
        _promptCtrl.selection = TextSelection.fromPosition(
          TextPosition(offset: _promptCtrl.text.length),
        );
        _pendingPatch = item.patch;
        _pendingValidationWarnings = preview.validationReport.warnings;
        _errorMessage = null;
      });
    } on ShaderPatchValidationException catch (e) {
      setState(() {
        _errorMessage = 'Could not load saved patch cleanly: ${e.message}';
      });
    }
  }

  void _openHistorySheet(NetherPalette palette) {
    unawaited(AiHistoryStore.init());
    String? exportingItemId;
    bool exportingIsMinecraft = false;
    String? sheetStatusMsg;
    bool sheetStatusIsError = false;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: palette.deep,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, sheetSetState) {
            Future<void> exportHistoryItem(
              AiHistoryItem item, {
              required bool openInMinecraft,
            }) async {
              if (_isExporting || exportingItemId != null) return;
              sheetSetState(() {
                exportingItemId = item.id;
                exportingIsMinecraft = openInMinecraft;
                sheetStatusMsg = null;
                sheetStatusIsError = false;
              });
              final res = await _exportPatch(
                patch: item.patch,
                baseConfig: VVShaderConfig(packName: item.name),
                openInMinecraft: openInMinecraft,
                showSnackBar: false,
              );
              if (!sheetCtx.mounted) return;
              sheetSetState(() {
                exportingItemId = null;
                if (res != null) {
                  sheetStatusMsg = res.message;
                  sheetStatusIsError = !res.ok;
                }
              });
            }

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.62,
              minChildSize: 0.4,
              maxChildSize: 0.88,
              builder: (_, scrollCtrl) {
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 3.5,
                              height: 18,
                              decoration: BoxDecoration(
                                color: palette.portalViolet,
                                borderRadius: BorderRadius.circular(2),
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.portalPurple.withValues(
                                      alpha: 0.6,
                                    ),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Your AI Shaders',
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.pop(ctx),
                              icon: Icon(
                                Icons.close_rounded,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        if (sheetStatusMsg != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            key: const Key('ai_history_status_banner'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: sheetStatusIsError
                                  ? const Color(
                                      0xFFEF4444,
                                    ).withValues(alpha: 0.14)
                                  : const Color(
                                      0xFF22C55E,
                                    ).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: sheetStatusIsError
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF22C55E),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  sheetStatusIsError
                                      ? Icons.error_outline_rounded
                                      : Icons.check_circle_outline_rounded,
                                  size: 16,
                                  color: sheetStatusIsError
                                      ? const Color(0xFFFCA5A5)
                                      : const Color(0xFF4ADE80),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    sheetStatusMsg!,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Expanded(
                          child: ValueListenableBuilder<List<AiHistoryItem>>(
                            valueListenable: AiHistoryStore.items,
                            builder: (context, entries, _) {
                              if (entries.isEmpty) {
                                return Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.history_rounded,
                                        size: 40,
                                        color: palette.textMuted,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'No AI generations saved yet',
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Generated shaders appear here automatically.',
                                        style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                              return ListView.separated(
                                controller: scrollCtrl,
                                itemCount: entries.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (_, index) {
                                  final item = entries[index];
                                  final isThisBusy = exportingItemId == item.id;
                                  final anyBusy = exportingItemId != null;
                                  return NetherPixelBox(
                                    borderWidth: 2,
                                    borderColor: palette.cryingPurple,
                                    fillColor: palette.cardTop,
                                    fillGradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [palette.cardTop, palette.deep],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            12,
                                            12,
                                            8,
                                            10,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  const SizedBox(
                                                    width: 34,
                                                    height: 34,
                                                    child: Center(
                                                      child:
                                                          AnimatedMinecraftIcon(
                                                            type: VoxelIconType
                                                                .chest,
                                                            size: 32,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          item.name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color: palette
                                                                .textPrimary,
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          height: 2,
                                                        ),
                                                        Text(
                                                          '${item.changeCount} ${item.changeCount == 1 ? 'change' : 'changes'} · ${_formatRelativeTime(item.createdAt)}',
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color: palette
                                                                .textMuted,
                                                            fontSize: 11,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  TextButton(
                                                    onPressed: anyBusy
                                                        ? null
                                                        : () =>
                                                              _loadFromHistory(
                                                                item,
                                                              ),
                                                    style: TextButton.styleFrom(
                                                      foregroundColor:
                                                          palette.lavender,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                      minimumSize: const Size(
                                                        48,
                                                        30,
                                                      ),
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                    child: const Text(
                                                      'REVIEW',
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.4,
                                                      ),
                                                    ),
                                                  ),
                                                  IconButton(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    tooltip: 'Delete',
                                                    icon: Icon(
                                                      Icons
                                                          .delete_outline_rounded,
                                                      size: 18,
                                                      color: palette.textMuted,
                                                    ),
                                                    onPressed: anyBusy
                                                        ? null
                                                        : () =>
                                                              AiHistoryStore.removeItem(
                                                                item.id,
                                                              ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              ExpandablePromptText(
                                                key: Key(
                                                  'ai_history_prompt_${item.id}',
                                                ),
                                                toggleKey: Key(
                                                  'ai_history_prompt_toggle_${item.id}',
                                                ),
                                                prompt: item.prompt,
                                                prefix: 'Prompt: ',
                                                prefixStyle: TextStyle(
                                                  color: palette.lavender,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                collapsedLines: 2,
                                                style: TextStyle(
                                                  color: palette.textPrimary,
                                                  fontSize: 12,
                                                  height: 1.35,
                                                ),
                                                toggleColor: palette.lavender,
                                              ),
                                              const SizedBox(height: 5),
                                              Text(
                                                item.summary,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: palette.textSecondary,
                                                  fontSize: 11.5,
                                                  height: 1.35,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          height: 1,
                                          color: palette.dividerLine,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
                                          ),
                                          color: palette.deep,
                                          child: Row(
                                            children: [
                                              Expanded(
                                                flex: 5,
                                                child: SizedBox(
                                                  height: 36,
                                                  child: ElevatedButton.icon(
                                                    key: Key(
                                                      'ai_history_minecraft_${item.id}',
                                                    ),
                                                    onPressed: anyBusy
                                                        ? null
                                                        : () =>
                                                              exportHistoryItem(
                                                                item,
                                                                openInMinecraft:
                                                                    true,
                                                              ),
                                                    icon:
                                                        isThisBusy &&
                                                            exportingIsMinecraft
                                                        ? const SizedBox(
                                                            width: 14,
                                                            height: 14,
                                                            child:
                                                                CircularProgressIndicator(
                                                                  strokeWidth:
                                                                      2,
                                                                  color: Colors
                                                                      .black,
                                                                ),
                                                          )
                                                        : const Icon(
                                                            Icons
                                                                .play_arrow_rounded,
                                                            size: 17,
                                                          ),
                                                    label: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        isThisBusy &&
                                                                exportingIsMinecraft
                                                            ? 'PREPARING...'
                                                            : 'OPEN IN MINECRAFT',
                                                        style: const TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          letterSpacing: 0.7,
                                                        ),
                                                      ),
                                                    ),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor:
                                                          const Color(
                                                            0xFF22C55E,
                                                          ),
                                                      foregroundColor:
                                                          Colors.black,
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                      ),
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              SizedBox(
                                                height: 36,
                                                width: 36,
                                                child: ElevatedButton(
                                                  key: Key(
                                                    'ai_history_download_${item.id}',
                                                  ),
                                                  onPressed: anyBusy
                                                      ? null
                                                      : () => exportHistoryItem(
                                                          item,
                                                          openInMinecraft:
                                                              false,
                                                        ),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        palette.ctaAltBg,
                                                    foregroundColor:
                                                        const Color(0xFF22C55E),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      side: BorderSide(
                                                        color:
                                                            palette.borderLine,
                                                      ),
                                                    ),
                                                    padding: EdgeInsets.zero,
                                                  ),
                                                  child:
                                                      isThisBusy &&
                                                          !exportingIsMinecraft
                                                      ? const SizedBox(
                                                          width: 15,
                                                          height: 15,
                                                          child:
                                                              CircularProgressIndicator(
                                                                strokeWidth: 2,
                                                                color: Color(
                                                                  0xFF22C55E,
                                                                ),
                                                              ),
                                                        )
                                                      : const Icon(
                                                          Icons
                                                              .download_rounded,
                                                          size: 17,
                                                          color: Color(
                                                            0xFF22C55E,
                                                          ),
                                                        ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              SizedBox(
                                                height: 36,
                                                child: ElevatedButton.icon(
                                                  key: Key(
                                                    'ai_history_edit_${item.id}',
                                                  ),
                                                  onPressed: anyBusy
                                                      ? null
                                                      : () =>
                                                            _editHistoryItemInEditor(
                                                              item,
                                                            ),
                                                  icon: const Icon(
                                                    Icons.tune_rounded,
                                                    size: 15,
                                                    color: Colors.white70,
                                                  ),
                                                  label: const Text(
                                                    'EDIT',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: 0.6,
                                                    ),
                                                  ),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        palette.ctaAltBg,
                                                    foregroundColor:
                                                        Colors.white70,
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      side: BorderSide(
                                                        color:
                                                            palette.borderLine,
                                                      ),
                                                    ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  String _formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Future<void> _submitInterest(bool interested) async {
    try {
      final msg = await AiCreditService.submitInterest(interested: interested);
      if (!mounted) return;
      unawaited(
        AnalyticsService.logAiCreditInterestSubmitted(
          interested: interested,
          totalUsed: AiCreditService.creditState.value.totalUsed,
        ),
      );
      setState(() {
        _interestConfirmationMsg = msg;
        _errorMessage = null;
      });
    } on AiCreditServiceException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    }
  }

  void _navigateToBuilder() {
    if (widget.onOpenBuilder != null) {
      widget.onOpenBuilder!();
      return;
    }
    _openManualEditor();
  }

  void _navigateToSaved() {
    if (widget.savedPageBuilder != null) {
      fastPushReplacement(context, widget.savedPageBuilder!(context));
      return;
    }
    if (widget.onOpenSaved != null) {
      widget.onOpenSaved!();
      return;
    }
    fastPushReplacement(
      context,
      MyShadersScreen(
        onStartNew: _openManualEditor,
        aiPageBuilder: (_) => AiShaderStudioScreen(
          initialConfig: widget.initialConfig,
          uploadedShaderBytes: widget.uploadedShaderBytes,
          uploadedShaderName: widget.uploadedShaderName,
          uploadedLogoBytes: widget.uploadedLogoBytes,
          entrySource: 'saved_nav',
        ),
      ),
    );
  }

  void _navigateToPresets() {
    if (widget.presetsPageBuilder != null) {
      fastPushReplacement(context, widget.presetsPageBuilder!(context));
      return;
    }
    if (widget.onOpenPresets != null) {
      widget.onOpenPresets!();
      return;
    }
    fastPushReplacement(
      context,
      ShaderPresetsScreen(
        onSelectPreset: (preset) {
          fastPush(
            context,
            ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: preset.name,
              initialVVConfig: preset.vvConfig?.copyWith(packName: preset.name),
              presetConfig: preset.vvConfig == null ? preset : null,
            ),
          );
        },
        onOpenBuilder: _openManualEditor,
        aiPageBuilder: (_) => AiShaderStudioScreen(
          initialConfig: widget.initialConfig,
          uploadedShaderBytes: widget.uploadedShaderBytes,
          uploadedShaderName: widget.uploadedShaderName,
          uploadedLogoBytes: widget.uploadedLogoBytes,
          entrySource: 'presets_nav',
        ),
        galleryPageBuilder: (_) =>
            MyShadersScreen(onStartNew: _openManualEditor),
        onOpenUpload: widget.onOpenUpload,
      ),
    );
  }

  void _openManualEditor() {
    if (widget.onApplyPatch != null) {
      Navigator.pop(context);
      return;
    }
    unawaited(
      fastPushReplacement(
        context,
        ShaderEditorScreen(
          uploadedShaderBytes: widget.uploadedShaderBytes,
          uploadedShaderName: widget.uploadedShaderName,
          uploadedLogoBytes: widget.uploadedLogoBytes,
          shaderName: widget.initialConfig.packName,
          initialVVConfig: widget.initialConfig,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppThemeController.isDarkMode,
      builder: (context, isDark, _) {
        final palette = NetherPalette(isDark);
        return ValueListenableBuilder<AiCreditState>(
          valueListenable: AiCreditService.creditState,
          builder: (context, creditState, _) {
            final isEmbeddedModal = widget.onApplyPatch != null;
            final showExhausted =
                creditState.isExhausted && _pendingPatch == null;
            final canPressGenerate =
                !_isGenerating &&
                _isPromptValid() &&
                creditState.isLoaded &&
                creditState.hasCredits &&
                creditState.quotaAvailable;

            return Scaffold(
              backgroundColor: palette.bgOuter,
              drawer: isEmbeddedModal
                  ? null
                  : VvGlobalDrawer(
                      currentTab: VvNavTab.ai,
                      onOpenEditor: _navigateToBuilder,
                      onOpenAiStudio: () {},
                      onOpenMyShaders: _navigateToSaved,
                      onOpenPresets: _navigateToPresets,
                      onOpenUpload: widget.onOpenUpload,
                    ),
              body: Container(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.3),
                    radius: 1.15,
                    colors: [palette.bgTop, palette.bgOuter],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isCompact = constraints.maxWidth < 360;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 460,
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        isCompact ? 12 : 16,
                                        12,
                                        isCompact ? 12 : 16,
                                        8,
                                      ),
                                      child: _buildHeader(
                                        palette,
                                        creditState,
                                        showBack: isEmbeddedModal,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_isGenerating)
                                  Expanded(
                                    child: AiNetherPortalProcessing(
                                      palette: palette,
                                    ),
                                  )
                                else if (_pendingPatch != null)
                                  Expanded(
                                    child: Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 460,
                                        ),
                                        child: Padding(
                                          padding: EdgeInsets.fromLTRB(
                                            isCompact ? 14 : 18,
                                            6,
                                            isCompact ? 14 : 18,
                                            14,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (_syncNotice != null) ...[
                                                _NoticeBanner(
                                                  palette: palette,
                                                  message: _syncNotice!,
                                                  isWarning: true,
                                                  actionLabel: 'RETRY',
                                                  onAction: _isSyncingCredits
                                                      ? null
                                                      : _syncCredits,
                                                ),
                                                const SizedBox(height: 8),
                                              ],
                                              if (!creditState
                                                  .quotaAvailable) ...[
                                                _NoticeBanner(
                                                  palette: palette,
                                                  message:
                                                      'Current AI model is unavailable right now. Please try again after some time. Manual shader editing and .mcpack export remain fully available.',
                                                  isWarning: true,
                                                ),
                                                const SizedBox(height: 8),
                                              ],
                                              if (_errorMessage != null) ...[
                                                _NoticeBanner(
                                                  palette: palette,
                                                  message: _errorMessage!,
                                                  isWarning: false,
                                                ),
                                                const SizedBox(height: 8),
                                              ],
                                              Expanded(
                                                child: AiGenerationResult(
                                                  promptText: _promptCtrl.text,
                                                  patch: _pendingPatch!,
                                                  validationWarnings:
                                                      _pendingValidationWarnings,
                                                  palette: palette,
                                                  onOpenMinecraft:
                                                      _openPendingInMinecraft,
                                                  onDownloadPack:
                                                      _downloadPendingPack,
                                                  isExporting: _isExporting,
                                                  isOpeningMinecraft:
                                                      _isOpeningMinecraft,
                                                  isDownloading: _isDownloading,
                                                  applyLabel:
                                                      widget.onApplyPatch !=
                                                          null
                                                      ? 'APPLY CHANGES'
                                                      : 'EDIT',
                                                  onApply: _applyPendingPatch,
                                                  onDiscard:
                                                      _discardPendingPatch,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  Expanded(
                                    child: SingleChildScrollView(
                                      keyboardDismissBehavior:
                                          ScrollViewKeyboardDismissBehavior
                                              .onDrag,
                                      padding: EdgeInsets.fromLTRB(
                                        isCompact ? 14 : 18,
                                        10,
                                        isCompact ? 14 : 18,
                                        28,
                                      ),
                                      child: Center(
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 460,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              if (_syncNotice != null) ...[
                                                _NoticeBanner(
                                                  palette: palette,
                                                  message: _syncNotice!,
                                                  isWarning: true,
                                                  actionLabel: 'RETRY',
                                                  onAction: _isSyncingCredits
                                                      ? null
                                                      : _syncCredits,
                                                ),
                                                const SizedBox(height: 12),
                                              ],
                                              if (!creditState
                                                  .quotaAvailable) ...[
                                                _NoticeBanner(
                                                  palette: palette,
                                                  message:
                                                      'Current AI model is unavailable right now. Please try again after some time. Manual shader editing and .mcpack export remain fully available.',
                                                  isWarning: true,
                                                ),
                                                const SizedBox(height: 12),
                                              ],
                                              if (_errorMessage != null) ...[
                                                _NoticeBanner(
                                                  palette: palette,
                                                  message: _errorMessage!,
                                                  isWarning: false,
                                                ),
                                                const SizedBox(height: 12),
                                              ],
                                              if (showExhausted)
                                                AiCreditExhausted(
                                                  palette: palette,
                                                  creditState: creditState,
                                                  confirmationMessage:
                                                      _interestConfirmationMsg,
                                                  onSubmitInterest:
                                                      _submitInterest,
                                                  onOpenManualEditor:
                                                      _openManualEditor,
                                                )
                                              else ...[
                                                Text(
                                                  'Create Your Own World',
                                                  style: TextStyle(
                                                    color: palette.textPrimary,
                                                    fontSize: isCompact
                                                        ? 20
                                                        : 22,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -0.3,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  'Describe your dream Minecraft visuals. Let AI shape your shader.',
                                                  style: TextStyle(
                                                    color:
                                                        palette.textSecondary,
                                                    fontSize: 13.5,
                                                    height: 1.45,
                                                  ),
                                                ),
                                                const SizedBox(height: 16),
                                                AiPromptInput(
                                                  controller: _promptCtrl,
                                                  focusNode: _promptFocus,
                                                  palette: palette,
                                                  enabled: !_isGenerating,
                                                  onChanged: () =>
                                                      setState(() {}),
                                                ),
                                                const SizedBox(height: 20),
                                                AiPromptSuggestions(
                                                  palette: palette,
                                                  enabled: !_isGenerating,
                                                  currentPrompt:
                                                      _promptCtrl.text,
                                                  onSelectSuggestion: (suggestion) {
                                                    setState(() {
                                                      _promptCtrl.text =
                                                          suggestion;
                                                      _promptCtrl.selection =
                                                          TextSelection.fromPosition(
                                                            TextPosition(
                                                              offset:
                                                                  _promptCtrl
                                                                      .text
                                                                      .length,
                                                            ),
                                                          );
                                                      _errorMessage = null;
                                                    });
                                                  },
                                                ),
                                                const SizedBox(height: 24),
                                                NetherActionButton(
                                                  buttonKey: const Key(
                                                    'ai_generate_btn',
                                                  ),
                                                  label: '◆ OPEN THE PORTAL',
                                                  palette: palette,
                                                  enabled: canPressGenerate,
                                                  onPressed: canPressGenerate
                                                      ? _generate
                                                      : null,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              bottomNavigationBar: isEmbeddedModal
                  ? null
                  : VvGlobalBottomNav(
                      currentTab: VvNavTab.ai,
                      onOpenHome: () =>
                          Navigator.popUntil(context, (r) => r.isFirst),
                      onOpenBuilder: _navigateToBuilder,
                      onOpenAi: () {},
                      onOpenSaved: _navigateToSaved,
                      onOpenPresets: _navigateToPresets,
                    ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeader(
    NetherPalette palette,
    AiCreditState creditState, {
    required bool showBack,
  }) {
    return Row(
      children: [
        if (showBack) ...[
          IconButton(
            tooltip: 'Back',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            padding: const EdgeInsets.all(6),
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: palette.textPrimary,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 2),
        ],
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 3.5,
                    height: 18,
                    decoration: BoxDecoration(
                      color: palette.portalViolet,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [
                        BoxShadow(
                          color: palette.portalPurple.withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'AI Shader Studio',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ValueListenableBuilder<List<AiHistoryItem>>(
          valueListenable: AiHistoryStore.items,
          builder: (context, historyItems, _) {
            return IconButton(
              key: const Key('ai_history_btn'),
              tooltip: 'AI History',
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: const EdgeInsets.all(6),
              onPressed: _isGenerating
                  ? null
                  : () => _openHistorySheet(palette),
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    Icons.history_rounded,
                    color: _isGenerating
                        ? palette.textMuted
                        : palette.textPrimary,
                    size: 21,
                  ),
                  if (historyItems.isNotEmpty)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: palette.portalMagenta,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 2),
        AiCreditIndicator(
          state: creditState,
          isSyncing: _isSyncingCredits,
          palette: palette,
        ),
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  final NetherPalette palette;
  final String message;
  final bool isWarning;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _NoticeBanner({
    required this.palette,
    required this.message,
    required this.isWarning,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final color = isWarning ? const Color(0xFFF59E0B) : const Color(0xFFEF4444);
    return NetherPixelBox(
      borderWidth: 2,
      borderColor: color.withValues(alpha: 0.8),
      fillColor: color.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Icon(
            isWarning
                ? Icons.info_outline_rounded
                : Icons.error_outline_rounded,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

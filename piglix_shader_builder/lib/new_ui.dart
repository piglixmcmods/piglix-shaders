// new_ui.dart  — Piglix Shader Studio v2  (beautiful redesign)
// Home screen → "OPEN EDITOR" grid cards → tabbed shader editor

import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'minecraft_icons.dart';
import 'my_shaders_screen.dart';
import 'theme/winter/winter.dart';
import 'shader_presets.dart';
import 'vv_draft_store.dart';
import 'vv_import.dart';
import 'vv_shader_editor.dart';
import 'vv_guide_modal.dart';
import 'analytics_service.dart';
import 'vv_global_nav_bar.dart';

export 'vv_shader_editor.dart' show ShaderEditorScreen;

Archive _decodeZipBytesWorker(List<int> bytes) =>
    decodeAndValidateZipBytes(bytes);

// ─── SPARKLE STARS LOGO (Detailed 3-Star Vector Icon matching screenshot) ───
class SparkleStarsPainter extends CustomPainter {
  final Color color;
  final bool glow;

  const SparkleStarsPainter({
    this.color = const Color(0xFFFFD54F),
    this.glow = true,
  });

  void _drawSparkle(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path();
    final double rIn = radius * 0.22; // Inward curved concave pinch

    path.moveTo(center.dx, center.dy - radius);
    path.quadraticBezierTo(
      center.dx + rIn,
      center.dy - rIn,
      center.dx + radius,
      center.dy,
    );
    path.quadraticBezierTo(
      center.dx + rIn,
      center.dy + rIn,
      center.dx,
      center.dy + radius,
    );
    path.quadraticBezierTo(
      center.dx - rIn,
      center.dy + rIn,
      center.dx - radius,
      center.dy,
    );
    path.quadraticBezierTo(
      center.dx - rIn,
      center.dy - rIn,
      center.dx,
      center.dy - radius,
    );
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (glow) {
      final glowPaint = Paint()
        ..color = color.withValues(alpha: 0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);
      _drawSparkle(canvas, Offset(w * 0.38, h * 0.48), w * 0.36, glowPaint);
      _drawSparkle(canvas, Offset(w * 0.78, h * 0.28), w * 0.17, glowPaint);
      _drawSparkle(canvas, Offset(w * 0.70, h * 0.74), w * 0.22, glowPaint);
    }

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // 1. Large 4-point star (center-left)
    _drawSparkle(canvas, Offset(w * 0.38, h * 0.48), w * 0.34, fillPaint);

    // 2. Small 4-point star (top-right)
    _drawSparkle(canvas, Offset(w * 0.78, h * 0.28), w * 0.16, fillPaint);

    // 3. Medium 4-point star (bottom-right)
    _drawSparkle(canvas, Offset(w * 0.70, h * 0.74), w * 0.20, fillPaint);

    // Inner bright highlights for extra detail
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    _drawSparkle(canvas, Offset(w * 0.38, h * 0.48), w * 0.12, highlightPaint);
    _drawSparkle(canvas, Offset(w * 0.78, h * 0.28), w * 0.06, highlightPaint);
    _drawSparkle(canvas, Offset(w * 0.70, h * 0.74), w * 0.08, highlightPaint);
  }

  @override
  bool shouldRepaint(covariant SparkleStarsPainter oldDelegate) =>
      color != oldDelegate.color || glow != oldDelegate.glow;
}

class SparkleStarsIcon extends StatelessWidget {
  final double size;
  final Color color;
  final bool glow;

  const SparkleStarsIcon({
    super.key,
    this.size = 28,
    this.color = const Color(0xFFFFD54F),
    this.glow = true,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(size, size),
        painter: SparkleStarsPainter(color: color, glow: glow),
      ),
    );
  }
}

// ─── ENTRY POINT ────────────────────────────────────────────────────────────
class PiglixHomeScreen extends StatefulWidget {
  const PiglixHomeScreen({super.key});
  @override
  State<PiglixHomeScreen> createState() => _PiglixHomeScreenState();
}

class _PiglixHomeScreenState extends State<PiglixHomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false;

  // Custom pack upload state
  List<int>? _uploadedShaderBytes;
  String? _uploadedShaderName;
  Uint8List? _uploadedLogoBytes;
  String? _uploadedLogoName;

  // Shader configuration
  final TextEditingController _shaderNameCtrl = TextEditingController(
    text: 'Piglix Shader',
  );
  final FocusNode _shaderNameFocusNode = FocusNode();

  final List<String> _namePresets = [
    'Piglix Shader',
    'Vibrant Bedrock',
    'Cyber Bloom RTX',
    'Pink Atmosphere',
    'Neon Shimmer',
    'Misty Horizon',
  ];

  void _showWelcomeOnboardingSheet() {
    showMinecraftGuideModal(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_checkPendingDraft());
    });
  }

  Future<void> _checkPendingDraft() async {
    final draft = await EditorDraftStore.loadDraft();
    if (!mounted || draft == null) return;
    final c = WinterColors.of(context);

    await showWinterDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surfaceSolid,
        shape: RoundedRectangleBorder(
          borderRadius: WinterDecorations.dialogBorderRadius,
          side: BorderSide(color: c.borderStrong, width: 1.2),
        ),
        title: Row(
          children: [
            Icon(Icons.restore_rounded, color: c.primary, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Restore Unsaved Draft?',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'Found unsaved shader settings for "${draft.config.packName}". Do you want to continue editing or discard them?',
          style: TextStyle(color: c.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await EditorDraftStore.clearDraft();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(
              'Discard Draft',
              style: TextStyle(color: c.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              if (!mounted) return;
              unawaited(
                fastPush(
                  context,
                  ShaderEditorScreen(
                    uploadedShaderBytes: null,
                    uploadedShaderName: null,
                    uploadedLogoBytes: _uploadedLogoBytes,
                    shaderName: draft.config.packName,
                    initialVVConfig: draft.config,
                    initialTabIndex: draft.tabIndex,
                  ),
                ),
              );
            },
            child: const Text(
              'Restore Draft',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _shaderNameCtrl.dispose();
    _shaderNameFocusNode.dispose();
    super.dispose();
  }

  void _randomizeShaderName() {
    final cur = _shaderNameCtrl.text;
    final other = _namePresets.where((p) => p != cur).toList();
    other.shuffle();
    setState(() {
      _shaderNameCtrl.text = other.first;
    });
  }

  Future<void> _pickCustomLogo() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg'],
      );
      if (f != null) {
        final bytes = await readStreamWithLimit(
          f.readAsByteStream(),
          knownLength: f.lengthSync(),
          maxBytes: kMaxImportIconBytes,
          label: 'Logo image',
        );
        if (bytes.isNotEmpty) {
          setState(() {
            _uploadedLogoBytes = bytes;
            _uploadedLogoName = f.name;
          });
          // Production: no toast for logo set
        }
      }
    } catch (e) {
      _snack('Could not load logo: $e', isError: true);
    }
  }

  void _openEditor() {
    fastPush(
      context,
      ShaderEditorScreen(
        uploadedShaderBytes: _uploadedShaderBytes,
        uploadedShaderName: _uploadedShaderName,
        uploadedLogoBytes: _uploadedLogoBytes,
        shaderName: _shaderNameCtrl.text.trim().isEmpty
            ? 'Piglix Shader'
            : _shaderNameCtrl.text.trim(),
      ),
    );
  }

  Widget _buildMyShadersScreen() {
    return MyShadersScreen(
      onEditShader: (name) {
        setState(() {
          _shaderNameCtrl.text = name;
        });
        _openEditor();
      },
      onEditShaderItem: (item) async {
        final bytes = await item.loadBytes();
        if (!mounted) return;
        if (bytes != null && bytes.isNotEmpty) {
          try {
            final archive = await compute(_decodeZipBytesWorker, bytes);
            final parsed = parseVVPackFromArchive(
              archive,
              fallbackName: item.name,
            );
            if (!mounted) return;
            final finalName = parsed.importedPackName ?? parsed.config.packName;
            final itemIcon =
                parsed.packIconBytes ??
                await generateShaderItemPackIcon(finalName, item.previewColor);
            if (!mounted) return;
            setState(() {
              _uploadedShaderBytes = bytes;
              _uploadedShaderName = '$finalName.mcpack';
              _uploadedLogoBytes = itemIcon;
              _uploadedLogoName = '$finalName Icon';
              _shaderNameCtrl.text = finalName;
            });
            unawaited(
              fastPush(
                context,
                ShaderEditorScreen(
                  uploadedShaderBytes: bytes,
                  uploadedShaderName: '$finalName.mcpack',
                  uploadedLogoBytes: itemIcon,
                  shaderName: finalName,
                  initialVVConfig: parsed.config,
                  migrationNotice: parsed.legacyMigration?.userNotice,
                ),
              ),
            );
            return;
          } catch (_) {}
        }
        final fallbackIcon = await generateShaderItemPackIcon(
          item.name,
          item.previewColor,
        );
        if (!mounted) return;
        setState(() {
          _shaderNameCtrl.text = item.name;
          _uploadedLogoBytes = fallbackIcon;
        });
        unawaited(
          fastPush(
            context,
            ShaderEditorScreen(
              uploadedShaderBytes: _uploadedShaderBytes,
              uploadedShaderName: _uploadedShaderName,
              uploadedLogoBytes: fallbackIcon,
              shaderName: item.name,
            ),
          ),
        );
      },
      onStartNew: _openEditor,
      presetsPageBuilder: (_) => _buildPresetsScreen(),
      onOpenSettings: () {
        _scaffoldKey.currentState?.openDrawer();
      },
    );
  }

  Widget _buildPresetsScreen() {
    return ShaderPresetsScreen(
      onSelectPreset: (preset) async {
        unawaited(
          AnalyticsService.logPresetApplied(
            presetName: preset.name,
            presetId: preset.id,
          ),
        );
        final iconBytes = await getOrGeneratePresetPackIcon(preset);
        if (!mounted) return;
        setState(() {
          _shaderNameCtrl.text = preset.name;
          _uploadedLogoBytes = iconBytes;
          _uploadedLogoName = '${preset.name} Icon';
        });
        unawaited(
          fastPush(
            context,
            ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: iconBytes,
              shaderName: preset.name,
              initialVVConfig: preset.vvConfig?.copyWith(packName: preset.name),
              presetConfig: preset.vvConfig == null ? preset : null,
            ),
          ),
        );
      },
      onOpenBuilder: _openEditor,
      galleryPageBuilder: (_) => _buildMyShadersScreen(),
      onOpenUpload: _uploadAndParseShader,
    );
  }

  void _openMyShaders() {
    fastPush(context, _buildMyShadersScreen());
  }

  void _openPresetsPage() {
    fastPush(context, _buildPresetsScreen());
  }

  /// Upload an existing .mcpack/.zip shader pack, parse its JSON values,
  /// auto-populate a ShaderPresetConfig, and open the editor with those values.
  Future<void> _uploadAndParseShader() async {
    try {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mcpack', 'zip'],
      );
      if (f == null) return;
      final bytes = await readStreamWithLimit(
        f.readAsByteStream(),
        knownLength: f.lengthSync(),
        maxBytes: kMaxImportZipBytes,
        label: 'Archive',
      );
      if (bytes.isEmpty) return;

      final baseName = f.name.replaceAll(
        RegExp(r'\.(mcpack|zip)$', caseSensitive: false),
        '',
      );

      // Parse the zip using native VV / legacy importer
      final archive = await compute(_decodeZipBytesWorker, bytes);
      final parsed = parseVVPackFromArchive(
        archive,
        fallbackName: baseName.isEmpty ? 'Imported Shader' : baseName,
      );
      final finalName = parsed.importedPackName ?? parsed.config.packName;

      setState(() {
        _uploadedShaderBytes = bytes;
        _uploadedShaderName = f.name;
        if (parsed.packIconBytes != null) {
          _uploadedLogoBytes = parsed.packIconBytes;
          _uploadedLogoName = '$finalName Icon';
        }
        _shaderNameCtrl.text = finalName;
      });

      if (!mounted) return;

      unawaited(
        fastPush(
          context,
          ShaderEditorScreen(
            uploadedShaderBytes: bytes,
            uploadedShaderName: f.name,
            uploadedLogoBytes: _uploadedLogoBytes,
            shaderName: finalName,
            initialVVConfig: parsed.config,
            migrationNotice: parsed.legacyMigration?.userNotice,
          ),
        ),
      );
    } catch (e) {
      _snack('Could not parse shader pack: $e', isError: true);
    }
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
        elevation: 8,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: c.backgroundDeep,
      drawerScrimColor: Colors.black.withValues(alpha: 0.72),
      drawerEdgeDragWidth: 36,
      onDrawerChanged: (isOpen) {
        if (_drawerOpen != isOpen) {
          setState(() => _drawerOpen = isOpen);
        }
      },
      drawer: VvGlobalDrawer(
        currentTab: VvNavTab.home,
        onOpenEditor: _openEditor,
        onOpenMyShaders: _openMyShaders,
        onOpenPresets: _openPresetsPage,
        onOpenUpload: _uploadAndParseShader,
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: WinterDecorations.backgroundGradient(c),
        ),
        child: Stack(
          children: [
            // 1. Hero Sunset Landscape Background at the top
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.of(context).size.height * 0.58,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/hero_sunset.webp',
                    fit: BoxFit.cover,
                    cacheWidth:
                        (MediaQuery.sizeOf(context).width *
                                MediaQuery.devicePixelRatioOf(context))
                            .round()
                            .clamp(480, 1440),
                  ),
                  // Gradient overlay fading into active background
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: c.isDark
                            ? [
                                c.bannerOverlayTop,
                                Colors.transparent,
                                c.backgroundDeep.withValues(alpha: 0.78),
                                c.backgroundDeep,
                              ]
                            : [
                                c.backgroundDeep.withValues(alpha: 0.45),
                                c.backgroundDeep.withValues(alpha: 0.20),
                                c.backgroundDeep.withValues(alpha: 0.84),
                                c.backgroundDeep,
                              ],
                        stops: const [0.0, 0.35, 0.82, 1.0],
                      ),
                    ),
                  ),
                  if (c.isWinter)
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: WinterAuroraHeader(height: 190),
                    ),
                ],
              ),
            ),

            // 2. Subtle snowfall background on the Home screen only
            if (c.isWinter)
              Positioned.fill(
                child: WinterSnowfallOverlay(paused: _drawerOpen),
              ),

            // 3. Main Scrollable Content
            SafeArea(
              child: Column(
                children: [
                  _buildTopBar(c),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final avail = constraints.maxHeight;
                        const baseContentHeight = 580.0;
                        final textScale = MediaQuery.textScalerOf(
                          context,
                        ).scale(1.0);
                        final needsScroll =
                            avail < baseContentHeight || textScale > 1.1;

                        return SingleChildScrollView(
                          physics: needsScroll
                              ? const BouncingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: IntrinsicHeight(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    const Spacer(),
                                    _buildHeroTextSection(c),
                                    const SizedBox(height: 10),
                                    _buildStartBuildingButton(c),
                                    const SizedBox(height: 10),
                                    _buildQuickActionCards(c),
                                    const SizedBox(height: 10),
                                    _buildShaderNameSection(c),
                                    const SizedBox(height: 16),
                                    _buildUploadCards(c),
                                    const SizedBox(height: 10),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  _buildBottomNavBar(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 1. Top Bar: Menu button + Centered Title with Winter ornaments + Guide button
  Widget _buildTopBar(WinterColors c) {
    const s = 2.5;
    if (c.isWinter) {
      return WinterHeaderSurface(
        showStringLights: true,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(
              left: -6,
              top: -8,
              child: WinterHollyCorner(size: 26),
            ),
            const Positioned(
              right: -6,
              top: -8,
              child: WinterHollyCorner(size: 26, mirrorX: true),
            ),
            Row(
              children: [
                GestureDetector(
                  onTap: () => _scaffoldKey.currentState?.openDrawer(),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: WinterDecorations.frostedCard(
                      c,
                      radius: 14,
                    ),
                    child: Icon(
                      Icons.menu_rounded,
                      color: c.textPrimary,
                      size: 22,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: WinterSnowflakeIcon(
                                    size: 18,
                                    color: c.accentGold,
                                  ),
                                ),
                                const Positioned(
                                  top: -8,
                                  left: -4,
                                  child: WinterSantaHatBadge(size: 15),
                                ),
                              ],
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Shader ',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                                letterSpacing: -0.3,
                                shadows: c.isDark
                                    ? const [
                                        Shadow(
                                          color: Colors.black87,
                                          blurRadius: 8,
                                          offset: Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                            Text(
                              'Generator',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: c.primary,
                                letterSpacing: -0.3,
                                shadows: c.isDark
                                    ? const [
                                        Shadow(
                                          color: Colors.black87,
                                          blurRadius: 8,
                                          offset: Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'FOR MCPE',
                        style: TextStyle(
                          fontSize: 11.0,
                          fontWeight: FontWeight.w700,
                          color: c.iceHighlight,
                          letterSpacing: 2.8,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: _showWelcomeOnboardingSheet,
                  behavior: HitTestBehavior.opaque,
                  child: Tooltip(
                    message: 'How to create & install shaders',
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: WinterDecorations.frostedCard(
                        c,
                        radius: 14,
                      ),
                      child: Icon(
                        Icons.help_outline_rounded,
                        color: c.accentGoldText,
                        size: 21,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _scaffoldKey.currentState?.openDrawer(),
            child: CustomPaint(
              painter: PixelatedCardPainter(
                fillColor: c.surface,
                borderColor: c.primary,
                borderWidth: 1.5,
                step: s,
                hasShadow: true,
              ),
              foregroundPainter: PixelatedBorderPainter(
                borderColor: c.primary,
                borderWidth: 1.5,
                step: s,
              ),
              child: ClipPath(
                clipper: PixelatedClipper(s),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.menu_rounded,
                    color: c.textPrimary,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Shader ',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        'Generator',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: c.primary,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'FOR MCPE',
                  style: TextStyle(
                    fontSize: 11.0,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                    letterSpacing: 2.8,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: _showWelcomeOnboardingSheet,
            child: Tooltip(
              message: 'How to create & install shaders',
              child: CustomPaint(
                painter: PixelatedCardPainter(
                  fillColor: c.surface,
                  borderColor: c.primary,
                  borderWidth: 1.5,
                  step: s,
                  hasShadow: true,
                ),
                foregroundPainter: PixelatedBorderPainter(
                  borderColor: c.primary,
                  borderWidth: 1.5,
                  step: s,
                ),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: Icon(
                      Icons.help_outline_rounded,
                      color: c.primary,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 2. Hero Text Section
  Widget _buildHeroTextSection(WinterColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 4.0,
          decoration: BoxDecoration(
            gradient: c.isWinter
                ? LinearGradient(colors: [c.primary, c.accentGold])
                : null,
            color: c.isWinter ? null : c.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 8),
        RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: 30.0,
              fontWeight: FontWeight.w800,
              height: 1.05,
              letterSpacing: -0.5,
              shadows: c.isDark
                  ? [
                      const Shadow(
                        color: Colors.black87,
                        blurRadius: 10,
                        offset: Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            children: [
              TextSpan(
                text: 'Create\nStunning\n',
                style: TextStyle(color: c.textPrimary),
              ),
              TextSpan(
                text: 'Shaders\n',
                style: TextStyle(color: c.primary),
              ),
              TextSpan(
                text: 'for MCPE',
                style: TextStyle(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Simple. Powerful. Fully Customizable.',
          style: TextStyle(
            fontSize: 13.0,
            fontWeight: FontWeight.w600,
            color: c.textSecondary,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }

  // 3. CTA Button: START GENERATING
  Widget _buildStartBuildingButton(WinterColors c) {
    if (c.isWinter) {
      return WinterPressButton(
        onTap: _openEditor,
        height: 54,
        radius: 15,
        isPrimary: true,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            WinterSnowflakeIcon(size: 18, color: c.accentGold),
            const SizedBox(width: 8),
            Text(
              'START GENERATING',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.onPrimary,
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      );
    }

    const s = 4.0;
    return SizedBox(
      height: 54,
      child: CustomPaint(
        painter: PixelatedCardPainter(
          fillColor: c.primaryHover,
          borderColor: c.primary,
          borderWidth: 2.0,
          step: s,
          hasShadow: true,
        ),
        foregroundPainter: PixelatedBorderPainter(
          borderColor: c.primary,
          borderWidth: 2.0,
          step: s,
        ),
        child: ClipPath(
          clipper: PixelatedClipper(s),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _openEditor,
              child: Container(
                decoration: BoxDecoration(
                  gradient: WinterDecorations.primaryButtonGradient(c),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'START GENERATING',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.onPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // 4. Three Quick Action Cards: PRESETS, MY SHADERS, UPLOAD
  Widget _buildQuickActionCards(WinterColors c) {
    return Row(
      children: [
        Expanded(
          child: WinterStaggeredEntrance(
            index: 0,
            child: _buildActionTile(
              colors: c,
              voxelIcon: VoxelIconType.enchantedBook,
              label: 'PRESETS',
              subtitle: 'Ready styles',
              onTap: _openPresetsPage,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: WinterStaggeredEntrance(
            index: 1,
            child: _buildActionTile(
              colors: c,
              voxelIcon: VoxelIconType.chest,
              label: 'MY SHADERS',
              subtitle: 'Saved packs',
              onTap: _openMyShaders,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: WinterStaggeredEntrance(
            index: 2,
            child: _buildActionTile(
              colors: c,
              iconData: Icons.file_upload_rounded,
              iconColor: c.isWinter ? c.iceHighlight : const Color(0xFFA855F7),
              label: 'UPLOAD',
              subtitle: 'Edit existing',
              onTap: _uploadAndParseShader,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionTile({
    required WinterColors colors,
    VoxelIconType? voxelIcon,
    IconData? iconData,
    Color? iconColor,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (voxelIcon != null)
          AnimatedMinecraftIcon(type: voxelIcon, size: 28)
        else if (iconData != null)
          Icon(iconData, size: 28, color: iconColor ?? colors.textPrimary),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            color: colors.textPrimary,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    if (colors.isWinter) {
      return WinterFrostedCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        radius: 16,
        child: content,
      );
    }

    const s = 3.5;
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: PixelatedCardPainter(
          fillColor: colors.card,
          borderColor: colors.border,
          borderWidth: 1.4,
          step: s,
          hasShadow: true,
        ),
        foregroundPainter: PixelatedBorderPainter(
          borderColor: colors.border,
          borderWidth: 1.4,
          step: s,
        ),
        child: ClipPath(
          clipper: PixelatedClipper(s),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: content,
          ),
        ),
      ),
    );
  }

  // 6. SHADER NAME Section
  Widget _buildShaderNameSection(WinterColors c) {
    const s = 3.0;
    final fieldRow = Row(
      children: [
        Icon(
          Icons.edit_rounded,
          color: c.isWinter ? c.accentGoldText : c.primary,
          size: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _shaderNameCtrl,
            focusNode: _shaderNameFocusNode,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            enableInteractiveSelection: true,
            cursorColor: c.primary,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 14.0,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: 'Enter shader name...',
              hintStyle: TextStyle(color: c.textMuted, fontSize: 13.0),
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SHADER NAME',
          style: TextStyle(
            color: c.textPrimary,
            fontSize: 12.0,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (!_shaderNameFocusNode.hasFocus) {
                    _shaderNameFocusNode.requestFocus();
                  }
                },
                child: c.isWinter
                    ? Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: WinterDecorations.frostedCard(c, radius: 14),
                        child: fieldRow,
                      )
                    : CustomPaint(
                        painter: PixelatedCardPainter(
                          fillColor: c.card,
                          borderColor: c.border,
                          borderWidth: 1.4,
                          step: s,
                          hasShadow: false,
                        ),
                        foregroundPainter: PixelatedBorderPainter(
                          borderColor: c.border,
                          borderWidth: 1.4,
                          step: s,
                        ),
                        child: ClipPath(
                          clipper: PixelatedClipper(s),
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: fieldRow,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message:
                  'Change shader name (Tap to roll, long-press to pick from list)',
              child: GestureDetector(
                onTap: _randomizeShaderName,
                onLongPress: () => _showNamePresetSheet(c),
                child: c.isWinter
                    ? Container(
                        width: 48,
                        height: 48,
                        decoration: WinterDecorations.frostedCard(
                          c,
                          highlighted: true,
                          radius: 14,
                        ),
                        child: const Center(
                          child: AnimatedMinecraftIcon(
                            type: VoxelIconType.reload,
                            size: 22,
                          ),
                        ),
                      )
                    : CustomPaint(
                        painter: PixelatedCardPainter(
                          fillColor: c.card,
                          borderColor: c.primary,
                          borderWidth: 1.5,
                          step: s,
                          hasShadow: true,
                        ),
                        foregroundPainter: PixelatedBorderPainter(
                          borderColor: c.primary,
                          borderWidth: 1.5,
                          step: s,
                        ),
                        child: ClipPath(
                          clipper: PixelatedClipper(s),
                          child: const SizedBox(
                            width: 48,
                            height: 48,
                            child: Center(
                              child: AnimatedMinecraftIcon(
                                type: VoxelIconType.reload,
                                size: 22,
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
    );
  }

  void _showNamePresetSheet(WinterColors c) {
    showWinterBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: c.surfaceSolid,
            borderRadius: WinterDecorations.sheetBorderRadius,
            border: Border.all(color: c.borderStrong, width: 1.2),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'CHOOSE SHADER NAME',
                style: TextStyle(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _namePresets.map((name) {
                  final isSel = _shaderNameCtrl.text == name;
                  return ChoiceChip(
                    label: Text(name),
                    selected: isSel,
                    onSelected: (_) {
                      setState(() => _shaderNameCtrl.text = name);
                      Navigator.pop(ctx);
                    },
                    selectedColor: c.primary,
                    labelStyle: TextStyle(
                      color: isSel ? c.onPrimary : c.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Text(
                'OR TYPE CUSTOM NAME:',
                style: TextStyle(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: TextField(
                        controller: _shaderNameCtrl,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => Navigator.pop(ctx),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          hintText: 'Type custom shader name...',
                          hintStyle: TextStyle(
                            color: c.textMuted,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  // 7. Custom Pack Logo Upload Card
  Widget _buildUploadCards(WinterColors c) {
    final hasLogo = _uploadedLogoBytes != null;
    const s = 3.0;
    final rowContent = Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: hasLogo ? c.secondary : c.borderStrong,
              width: 1.2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasLogo
              ? Image.memory(_uploadedLogoBytes!, fit: BoxFit.cover)
              : Center(
                  child: Icon(
                    Icons.image_outlined,
                    color: c.textSecondary,
                    size: 18,
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasLogo
                    ? (_uploadedLogoName ?? 'Pack Icon')
                    : 'Default Pack Icon',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13.0,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                hasLogo
                    ? 'Tap to change 1:1 icon'
                    : 'Tap to set custom 1:1 logo',
                style: TextStyle(color: c.textSecondary, fontSize: 10.5),
              ),
            ],
          ),
        ),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: hasLogo ? c.secondarySurface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: hasLogo ? c.secondary : c.borderStrong,
              width: 1.2,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            hasLogo ? Icons.check_rounded : Icons.file_upload_outlined,
            color: hasLogo ? c.secondaryText : c.textSecondary,
            size: 16,
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PACK ICON',
          style: TextStyle(
            color: c.textPrimary,
            fontSize: 12.0,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        c.isWinter
            ? WinterFrostedCard(
                onTap: _pickCustomLogo,
                radius: 14,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: rowContent,
              )
            : GestureDetector(
                onTap: _pickCustomLogo,
                child: CustomPaint(
                  painter: PixelatedCardPainter(
                    fillColor: c.card,
                    borderColor: c.border,
                    borderWidth: 1.4,
                    step: s,
                    hasShadow: true,
                  ),
                  foregroundPainter: PixelatedBorderPainter(
                    borderColor: c.border,
                    borderWidth: 1.4,
                    step: s,
                  ),
                  child: ClipPath(
                    clipper: PixelatedClipper(s),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: rowContent,
                    ),
                  ),
                ),
              ),
      ],
    );
  }

  // 8. Shared Bottom Navigation Bar
  Widget _buildBottomNavBar() {
    return VvGlobalBottomNav(
      currentTab: VvNavTab.home,
      onOpenHome: () {},
      onOpenBuilder: _openEditor,
      onOpenGallery: _openMyShaders,
      onOpenPresets: _openPresetsPage,
      onOpenSettings: () => _scaffoldKey.currentState?.openDrawer(),
    );
  }
}

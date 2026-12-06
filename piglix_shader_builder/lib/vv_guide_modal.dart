import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'analytics_service.dart';
import 'vv_editor_widgets.dart';
import 'vv_tab_previews.dart';

/// Official Screenshot Asset Registry.
/// Defaults to authentic in-game Minecraft and Piglix Builder screenshots.
class OfficialGuideScreenshots {
  static String? step1Generate = 'assets/guide/step1_generate.webp';
  static String? step2WhatYouGet = 'assets/guide/step2_what_you_get.webp';
  static String? step3Import = 'assets/guide/step3_import.webp';
  static String? step4Activate = 'assets/guide/step4_activate.webp';
  static String? step5Play = 'assets/guide/step5_play.webp';

  // Backwards compatibility aliases
  static String? get step1Import => step3Import;
  static set step1Import(String? v) => step3Import = v;
  static String? get step2GlobalResources => step4Activate;
  static set step2GlobalResources(String? v) => step4Activate = v;
  static String? get step3VideoSettings => step5Play;
  static set step3VideoSettings(String? v) => step5Play = v;
  static String? get step4InGameWorld => step5Play;
  static set step4InGameWorld(String? v) => step5Play = v;
}

/// Helper to display the unified Minecraft In-Game Guide Modal from ANY `?` button.
Future<void> showMinecraftGuideModal(
  BuildContext context, {
  int initialTab = 0,
  int initialStep = 0,
  String? parameterTitle,
  String? parameterTooltip,
}) {
  AnalyticsService.logGuideOpened(source: parameterTitle ?? 'general');
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.82),
    builder: (ctx) => VVMinecraftGuideModal(
      initialTab: initialTab,
      initialStep: initialStep,
      parameterTitle: parameterTitle,
      parameterTooltip: parameterTooltip,
    ),
  );
}

class _GuideStep {
  final String num;
  final String tabLabel;
  final String title;
  final List<String> points;
  final String fileName;
  final String? Function() getAsset;

  const _GuideStep({
    required this.num,
    required this.tabLabel,
    required this.title,
    required this.points,
    required this.fileName,
    required this.getAsset,
  });
}

final List<_GuideStep> _kGuideSteps = [
  _GuideStep(
    num: '01',
    tabLabel: 'Generate',
    title: 'Customize & Export Pack',
    points: [
      'Adjust sky, lighting, fog, and water settings across the editor tabs.',
      'Open Export and tap Generate .mcpack to build your shader pack.',
    ],
    fileName: 'step1_generate.webp',
    getAsset: () => OfficialGuideScreenshots.step1Generate,
  ),
  _GuideStep(
    num: '02',
    tabLabel: 'What You Get',
    title: 'Bedrock Vibrant Visuals Shaders',
    points: [
      'Atmospheric sky scattering, sun/moon bloom, and volumetric mist.',
      'Real-time water reflections, wave caustics, and ACES color grading.',
    ],
    fileName: 'step2_what_you_get.webp',
    getAsset: () => OfficialGuideScreenshots.step2WhatYouGet,
  ),
  _GuideStep(
    num: '03',
    tabLabel: 'Import',
    title: 'Import into Minecraft',
    points: [
      'Tap Open with Minecraft or select your saved .mcpack file.',
      'Wait for "Import started" followed by "Successfully imported".',
    ],
    fileName: 'step3_import.webp',
    getAsset: () => OfficialGuideScreenshots.step3Import,
  ),
  _GuideStep(
    num: '04',
    tabLabel: 'Activate',
    title: 'Enable in Global Resources',
    points: [
      'Go to Settings -> Global Resources -> My Packs in Minecraft.',
      'Select your pack, tap Activate, and keep it at the top of Active.',
    ],
    fileName: 'step4_activate.webp',
    getAsset: () => OfficialGuideScreenshots.step4Activate,
  ),
  _GuideStep(
    num: '05',
    tabLabel: 'Play',
    title: 'Enable Vibrant Visuals & Play',
    points: [
      'Go to Settings -> Video and set Graphics Mode to Vibrant Visuals.',
      'Set Brightness near 50% and load any world to see your shader.',
    ],
    fileName: 'step5_play.webp',
    getAsset: () => OfficialGuideScreenshots.step5Play,
  ),
];

/// Minimal Obsidian & Emerald step-by-step guide modal matching the editor theme.
class VVMinecraftGuideModal extends StatefulWidget {
  final int initialTab;
  final int initialStep;
  final String? parameterTitle;
  final String? parameterTooltip;

  const VVMinecraftGuideModal({
    super.key,
    this.initialTab = 0,
    this.initialStep = 0,
    this.parameterTitle,
    this.parameterTooltip,
  });

  @override
  State<VVMinecraftGuideModal> createState() => _VVMinecraftGuideModalState();
}

class _VVMinecraftGuideModalState extends State<VVMinecraftGuideModal> {
  static const Color _kHeaderBg = Color(0xFF0C131D);

  late final PageController _pageController;
  late final List<GlobalKey> _tabKeys;
  late int _currentStep;

  @override
  void initState() {
    super.initState();
    _currentStep = widget.initialStep.clamp(0, _kGuideSteps.length - 1);
    _pageController = PageController(initialPage: _currentStep);
    _tabKeys = List.generate(_kGuideSteps.length, (_) => GlobalKey());
    if (_currentStep > 0) {
      _scrollActiveTabToCenter(_currentStep, jump: true);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _scrollActiveTabToCenter(int index, {bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index < 0 || index >= _tabKeys.length) return;
      final tabCtx = _tabKeys[index].currentContext;
      if (tabCtx == null || !tabCtx.mounted) return;
      Scrollable.ensureVisible(
        tabCtx,
        alignment: 0.5,
        duration: jump ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _goToStep(int index) {
    if (index < 0 || index >= _kGuideSteps.length) return;
    setState(() => _currentStep = index);
    _scrollActiveTabToCenter(index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isCompact = media.size.width < 380;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 500,
            maxHeight: media.size.height * 0.88,
          ),
          child: VVPixelBox(
            fillColor: kVVSurface,
            borderColor: kVVPrimary.withValues(alpha: 0.60),
            borderWidth: 1.8,
            step: 3.5,
            hasShadow: true,
            innerHighlightAlpha: 0.12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildModalHeader(context),
                if (widget.parameterTitle != null) _buildParameterAlertCard(),
                _buildHorizontalStepTabs(isCompact),
                Flexible(
                  child: PageView.builder(
                    controller: _pageController,
                    physics: const BouncingScrollPhysics(),
                    onPageChanged: (i) {
                      if (_currentStep == i) return;
                      setState(() => _currentStep = i);
                      _scrollActiveTabToCenter(i);
                    },
                    itemCount: _kGuideSteps.length,
                    itemBuilder: (ctx, index) =>
                        _buildStepPage(_kGuideSteps[index]),
                  ),
                ),
                _buildModalFooter(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModalHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
      decoration: const BoxDecoration(
        color: _kHeaderBg,
        border: Border(bottom: BorderSide(color: kVVBorder, width: 1.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 16,
            decoration: BoxDecoration(
              color: kVVPrimary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Minecraft Shader Guide',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(
              Icons.close_rounded,
              color: Colors.white60,
              size: 20,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            splashRadius: 18,
          ),
        ],
      ),
    );
  }

  Widget _buildParameterAlertCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      child: VVPixelBox(
        fillColor: kVVPrimary.withValues(alpha: 0.10),
        borderColor: kVVPrimary.withValues(alpha: 0.45),
        borderWidth: 1.2,
        step: 2.5,
        hasShadow: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.parameterTitle!,
              style: const TextStyle(
                color: Color(0xFF86EFAC),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (widget.parameterTooltip != null &&
                widget.parameterTooltip!.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                widget.parameterTooltip!,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHorizontalStepTabs(bool isCompact) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: _kHeaderBg,
        border: Border(bottom: BorderSide(color: kVVBorder, width: 1.2)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            for (int i = 0; i < _kGuideSteps.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              GestureDetector(
                key: _tabKeys[i],
                onTap: () => _goToStep(i),
                behavior: HitTestBehavior.opaque,
                child: VVPixelBox(
                  fillColor: _currentStep == i
                      ? kVVPrimary.withValues(alpha: 0.22)
                      : kVVCard,
                  borderColor: _currentStep == i ? kVVPrimary : kVVBorder,
                  borderWidth: _currentStep == i ? 1.5 : 1.1,
                  step: 2.5,
                  hasShadow: _currentStep == i,
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 10 : 12,
                    vertical: 7,
                  ),
                  child: Text(
                    '${i + 1}. ${_kGuideSteps[i].tabLabel}',
                    style: TextStyle(
                      fontSize: isCompact ? 11.5 : 12.0,
                      fontWeight: _currentStep == i
                          ? FontWeight.w800
                          : FontWeight.w600,
                      letterSpacing: 0.2,
                      color: _currentStep == i
                          ? Colors.white
                          : const Color(0xFFCBD5E1),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStepPage(_GuideStep step) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean Heading Row
          Row(
            children: [
              VVPixelBox(
                fillColor: kVVPrimary,
                borderColor: const Color(0xFF86EFAC),
                borderWidth: 1.0,
                step: 2.0,
                hasShadow: false,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  'STEP ${step.num}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  step.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Clean Framed Screenshot
          _buildScreenshotFrame(
            fileName: step.fileName,
            assetPath: step.getAsset(),
          ),
          const SizedBox(height: 12),

          // Essential Step Content Lines
          VVPixelBox(
            fillColor: kVVCard,
            borderColor: kVVBorder,
            borderWidth: 1.3,
            step: 3.0,
            hasShadow: false,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < step.points.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(top: 6),
                        color: kVVPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          step.points[i],
                          style: const TextStyle(
                            color: Color(0xFFE2E8F0),
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScreenshotFrame({required String fileName, String? assetPath}) {
    final effectivePath = assetPath ?? 'assets/guide/$fileName';
    final hasAsset = effectivePath.trim().isNotEmpty;

    return VVPixelBox(
      fillColor: kVVBackground,
      borderColor: kVVBorder,
      borderWidth: 1.4,
      step: 3.0,
      hasShadow: true,
      child: SizedBox(
        width: double.infinity,
        height: 176,
        child: hasAsset
            ? Image.asset(
                effectivePath,
                fit: BoxFit.cover,
                cacheWidth: 960,
                errorBuilder: (context, error, stackTrace) {
                  if (!kIsWeb) return _buildEmptySlotContent(fileName);
                  final webPng = fileName.replaceAll('.webp', '.png');
                  return Image.network(
                    'public/guide/$webPng',
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => Image.network(
                      'guide/$webPng',
                      fit: BoxFit.cover,
                      errorBuilder: (c2, e2, s2) =>
                          _buildEmptySlotContent(fileName),
                    ),
                  );
                },
              )
            : _buildEmptySlotContent(fileName),
      ),
    );
  }

  Widget _buildEmptySlotContent(String fileName) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Text(
          fileName,
          style: const TextStyle(color: Colors.white54, fontSize: 11.5),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildModalFooter(BuildContext context) {
    final isLast = _currentStep == _kGuideSteps.length - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: const BoxDecoration(
        color: _kHeaderBg,
        border: Border(top: BorderSide(color: kVVBorder, width: 1.2)),
      ),
      child: Row(
        children: [
          if (_currentStep > 0) ...[
            GestureDetector(
              onTap: () => _goToStep(_currentStep - 1),
              behavior: HitTestBehavior.opaque,
              child: VVPixelBox(
                fillColor: kVVCard,
                borderColor: kVVBorder,
                borderWidth: 1.2,
                step: 2.5,
                hasShadow: false,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: const Text(
                  'Prev',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white70,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < _kGuideSteps.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: _currentStep == i ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _currentStep == i ? kVVPrimary : Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () {
              if (!isLast) {
                _goToStep(_currentStep + 1);
              } else {
                Navigator.pop(context);
              }
            },
            behavior: HitTestBehavior.opaque,
            child: VVPixelBox(
              fillColor: kVVPrimary,
              borderColor: const Color(0xFF86EFAC),
              borderWidth: 1.4,
              step: 2.5,
              hasShadow: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: Text(
                isLast ? 'Done' : 'Next',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

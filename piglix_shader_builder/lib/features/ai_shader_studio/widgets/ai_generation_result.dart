import 'package:flutter/material.dart';
import '../models/shader_ai_patch.dart';
import 'expandable_prompt_text.dart';
import 'nether_pixel_box.dart';

class AiGenerationResult extends StatefulWidget {
  final String promptText;
  final ShaderAiPatch patch;
  final List<String> validationWarnings;
  final NetherPalette palette;
  final VoidCallback onApply;
  final VoidCallback onDiscard;
  final VoidCallback? onOpenMinecraft;
  final VoidCallback? onDownloadPack;
  final bool isExporting;
  final bool isOpeningMinecraft;
  final bool isDownloading;
  final String applyLabel;

  const AiGenerationResult({
    super.key,
    required this.promptText,
    required this.patch,
    required this.validationWarnings,
    required this.palette,
    required this.onApply,
    required this.onDiscard,
    this.onOpenMinecraft,
    this.onDownloadPack,
    this.isExporting = false,
    this.isOpeningMinecraft = false,
    this.isDownloading = false,
    this.applyLabel = 'EDIT',
  });

  @override
  State<AiGenerationResult> createState() => _AiGenerationResultState();
}

class _AiGenerationResultState extends State<AiGenerationResult> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  Color? _tryParseHex(Object? v) {
    if (v is! String) return null;
    final clean = v.trim();
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(clean)) return null;
    return Color(int.parse('FF${clean.substring(1)}', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final patch = widget.patch;
    final allWarnings = {
      ...patch.warnings,
      ...widget.validationWarnings,
    }.toList();
    final trimmedPrompt = widget.promptText.trim();

    Widget buildResponseCard({required bool useExpanded}) {
      final scrollBody = Scrollbar(
        controller: _scrollCtrl,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scrollCtrl,
          padding: const EdgeInsets.only(right: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (trimmedPrompt.isNotEmpty) ...[
                Text(
                  'PROMPT',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 4),
                ExpandablePromptText(
                  key: const Key('ai_result_prompt_expandable'),
                  toggleKey: const Key('ai_result_prompt_toggle'),
                  prompt: trimmedPrompt,
                  collapsedLines: 2,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                  toggleColor: p.lavender,
                ),
                const SizedBox(height: 12),
                Container(height: 1.5, color: p.dividerLine),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'AI RESPONSE',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  Text(
                    '${patch.changes.length} ${patch.changes.length == 1 ? 'SETTING' : 'SETTINGS'}',
                    style: TextStyle(
                      color: p.lavender,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                patch.summary,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.5,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              ...List.generate(patch.changes.length, (i) {
                final ch = patch.changes[i];
                final oldLabel = AiPatchChange.formatPatchValue(ch.oldValue);
                final newLabel = AiPatchChange.formatPatchValue(ch.newValue);
                final hexColor = _tryParseHex(ch.newValue);
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: p.dividerLine, width: 1.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              '${ch.category.displayLabel} · ${ch.shortFieldName}',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hexColor != null) ...[
                                  Container(
                                    width: 11,
                                    height: 11,
                                    decoration: BoxDecoration(
                                      color: hexColor,
                                      borderRadius: BorderRadius.circular(2.5),
                                      border: Border.all(
                                        color: p.borderLine,
                                        width: 0.8,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Flexible(
                                  child: RichText(
                                    textAlign: TextAlign.right,
                                    overflow: TextOverflow.ellipsis,
                                    text: TextSpan(
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: p.textSecondary,
                                      ),
                                      children: [
                                        TextSpan(text: '$oldLabel '),
                                        TextSpan(
                                          text: '→ $newLabel',
                                          style: TextStyle(
                                            color: p.lavender,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        ch.reason,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              if (allWarnings.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.65),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: allWarnings
                        .map(
                          (w) => Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              '• $w',
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

      final card = NetherPixelBox(
        key: const Key('ai_result_scroll_card'),
        borderWidth: 2.5,
        borderColor: p.cryingPurple,
        fillColor: p.deep,
        fillGradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.cardTop, p.deep],
        ),
        padding: const EdgeInsets.all(14),
        child: useExpanded
            ? SizedBox.expand(child: scrollBody)
            : SizedBox(height: 260, child: scrollBody),
      );

      return useExpanded ? Expanded(child: card) : card;
    }

    Widget buildActions() {
      final busy =
          widget.isExporting ||
          widget.isOpeningMinecraft ||
          widget.isDownloading;
      final openingMc =
          widget.isOpeningMinecraft ||
          (widget.isExporting && !widget.isDownloading);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.onOpenMinecraft != null ||
              widget.onDownloadPack != null) ...[
            Row(
              children: [
                if (widget.onOpenMinecraft != null)
                  Expanded(
                    child: NetherActionButton(
                      buttonKey: const Key('ai_open_minecraft_btn'),
                      label: openingMc
                          ? 'PREPARING .MCPACK...'
                          : 'OPEN IN MINECRAFT',
                      palette: p,
                      enabled: !busy,
                      loading: openingMc,
                      onPressed: busy ? null : widget.onOpenMinecraft,
                    ),
                  ),
                if (widget.onOpenMinecraft != null &&
                    widget.onDownloadPack != null)
                  const SizedBox(width: 8),
                if (widget.onDownloadPack != null)
                  Tooltip(
                    message: 'Download .mcpack',
                    child: SizedBox(
                      width: 54,
                      height: 50,
                      child: NetherPixelBox(
                        borderWidth: 2.0,
                        step: 4.0,
                        borderColor: !busy ? p.portalViolet : p.borderLine,
                        fillColor: p.ctaAltBg,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: const Key('ai_download_pack_btn'),
                            onTap: !busy ? widget.onDownloadPack : null,
                            child: Center(
                              child: widget.isDownloading
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: p.lavender,
                                      ),
                                    )
                                  : Icon(
                                      Icons.download_rounded,
                                      size: 22,
                                      color: !busy ? p.lavender : p.textMuted,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                flex: 12,
                child: NetherActionButton(
                  buttonKey: const Key('ai_apply_patch_btn'),
                  label: widget.applyLabel,
                  palette: p,
                  isSecondary:
                      widget.onOpenMinecraft != null ||
                      widget.onDownloadPack != null,
                  enabled: !busy,
                  onPressed: busy ? null : widget.onApply,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 10,
                child: NetherActionButton(
                  buttonKey: const Key('ai_discard_patch_btn'),
                  label: 'DISCARD',
                  palette: p,
                  isSecondary: true,
                  enabled: !busy,
                  onPressed: busy ? null : widget.onDiscard,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedH = constraints.hasBoundedHeight;
        final isShort = hasBoundedH && constraints.maxHeight < 340;
        if (isShort) {
          return SingleChildScrollView(
            child: Column(
              key: const Key('ai_generation_result_card'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Your world is ready',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 10),
                buildResponseCard(useExpanded: false),
                const SizedBox(height: 12),
                buildActions(),
              ],
            ),
          );
        }

        return Column(
          key: const Key('ai_generation_result_card'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: hasBoundedH ? MainAxisSize.max : MainAxisSize.min,
          children: [
            Text(
              'Your world is ready',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 10),
            buildResponseCard(useExpanded: hasBoundedH),
            const SizedBox(height: 12),
            buildActions(),
          ],
        );
      },
    );
  }
}

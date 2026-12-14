import 'package:flutter/material.dart';
import '../services/shader_ai_service.dart';
import 'nether_pixel_box.dart';

class AiPromptInput extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final NetherPalette palette;
  final bool enabled;
  final VoidCallback? onChanged;

  const AiPromptInput({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.palette,
    this.enabled = true,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hasFocus = focusNode.hasFocus;
    final trimmedLen = controller.text.trim().length;
    final rawLen = controller.text.length;
    final tooShort =
        trimmedLen > 0 && trimmedLen < ShaderAiService.minPromptLength;

    return NetherPixelBox(
      borderWidth: 3,
      borderColor: hasFocus ? palette.portalViolet : palette.borderLine,
      fillColor: palette.deep,
      fillGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [palette.cardTop, palette.deep],
      ),
      glowShadows: hasFocus
          ? [
              BoxShadow(
                color: palette.portalViolet.withValues(alpha: 0.50),
                blurRadius: 12,
              ),
            ]
          : null,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('ai_prompt_text_field'),
            controller: controller,
            focusNode: focusNode,
            enabled: enabled,
            minLines: 4,
            maxLines: 6,
            maxLength: ShaderAiService.maxPromptLength,
            textInputAction: TextInputAction.newline,
            cursorColor: palette.portalMagenta,
            onChanged: (_) => onChanged?.call(),
            style: TextStyle(
              color: palette.textPrimary,
              fontSize: 15,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              hintText: 'Describe the world you want to create...',
              hintStyle: TextStyle(color: palette.textMuted, fontSize: 14.5),
              counterText: '',
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (tooShort)
                Expanded(
                  child: Text(
                    'Enter at least ${ShaderAiService.minPromptLength} characters',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF59E0B),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                const Spacer(),
              if (controller.text.isNotEmpty && enabled) ...[
                Semantics(
                  button: true,
                  label: 'Clear prompt',
                  child: GestureDetector(
                    key: const Key('ai_prompt_clear_btn'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      controller.clear();
                      onChanged?.call();
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 36,
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Text(
                            'CLEAR',
                            style: TextStyle(
                              color: palette.lavender,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                '$rawLen / ${ShaderAiService.maxPromptLength}',
                key: const Key('ai_prompt_char_counter'),
                style: TextStyle(
                  color: rawLen >= ShaderAiService.maxPromptLength
                      ? const Color(0xFFF59E0B)
                      : palette.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

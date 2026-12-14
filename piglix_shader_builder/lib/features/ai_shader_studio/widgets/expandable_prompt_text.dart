import 'package:flutter/material.dart';

/// Displays [prompt] clamped to [collapsedLines] (default 2) with a clickable
/// "More" / "Less" toggle when the text overflows [collapsedLines].
class ExpandablePromptText extends StatefulWidget {
  final String prompt;
  final String? prefix;
  final TextStyle style;
  final TextStyle? prefixStyle;
  final Color toggleColor;
  final int collapsedLines;
  final Key? toggleKey;

  const ExpandablePromptText({
    super.key,
    required this.prompt,
    required this.style,
    required this.toggleColor,
    this.prefix,
    this.prefixStyle,
    this.collapsedLines = 2,
    this.toggleKey,
  });

  @override
  State<ExpandablePromptText> createState() => _ExpandablePromptTextState();
}

class _ExpandablePromptTextState extends State<ExpandablePromptText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final trimmed = widget.prompt.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();

    final span = TextSpan(
      children: [
        if (widget.prefix != null && widget.prefix!.isNotEmpty)
          TextSpan(
            text: widget.prefix,
            style: widget.prefixStyle ?? widget.style,
          ),
        TextSpan(text: trimmed, style: widget.style),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 320.0;
        final tp = TextPainter(
          text: span,
          maxLines: widget.collapsedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: maxW);

        final overflows = tp.didExceedMaxLines;
        final isCompactDisplay = _expanded || !overflows;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              span,
              maxLines: isCompactDisplay ? null : widget.collapsedLines,
              overflow: isCompactDisplay
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
            ),
            if (overflows)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: GestureDetector(
                  key: widget.toggleKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      _expanded ? 'Less' : 'More',
                      style: TextStyle(
                        color: widget.toggleColor,
                        fontSize: (widget.style.fontSize ?? 12.5) - 0.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

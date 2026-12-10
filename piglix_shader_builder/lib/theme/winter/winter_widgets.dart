import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme_controller.dart';
import 'winter_colors.dart';
import 'winter_decorations.dart';
import 'winter_effects.dart';
import 'winter_theme.dart';

bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
    .toString()
    .contains('TestWidgetsFlutterBinding');

/// Interactive primary/secondary button with rounded 15px corners,
/// subtle 0.96 scale-down on press (140ms), and soft warm-gold hover/press glow.
class WinterPressButton extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  final double height;
  final double radius;
  final bool isPrimary;
  final Color? fillColor;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;

  const WinterPressButton({
    super.key,
    required this.onTap,
    required this.child,
    this.height = 50,
    this.radius = WinterDecorations.buttonRadius,
    this.isPrimary = true,
    this.fillColor,
    this.borderColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  @override
  State<WinterPressButton> createState() => _WinterPressButtonState();
}

class _WinterPressButtonState extends State<WinterPressButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final enabled = widget.onTap != null;
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final duration = disableAnim
        ? Duration.zero
        : const Duration(milliseconds: 140);

    final glowActive = enabled && (_pressed || _hovered);
    final resolvedBorder =
        widget.borderColor ??
        (widget.isPrimary
            ? (glowActive
                  ? c.accentGold
                  : (c.isWinter
                        ? c.accentGold.withValues(alpha: 0.72)
                        : c.primaryHover))
            : c.border);

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        behavior: HitTestBehavior.opaque,
        child: AnimatedScale(
          scale: (_pressed && !disableAnim) ? 0.96 : 1.0,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            height: widget.height,
            decoration: BoxDecoration(
              gradient: (widget.isPrimary && widget.fillColor == null && enabled)
                  ? WinterDecorations.primaryButtonGradient(c)
                  : null,
              color: !enabled
                  ? c.surface.withValues(alpha: 0.45)
                  : (widget.fillColor ??
                        (widget.isPrimary ? null : c.surface)),
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(
                color: enabled ? resolvedBorder : c.border,
                width: widget.isPrimary ? 1.5 : 1.1,
              ),
              boxShadow: glowActive
                  ? WinterDecorations.goldGlow(c, intensity: 1.15)
                  : (widget.isPrimary && enabled
                        ? WinterDecorations.goldGlow(c, intensity: 0.65)
                        : null),
            ),
            padding: widget.padding,
            alignment: Alignment.center,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Lightweight frosted card surface using semi-transparent #1A2A47 + 1px
/// ice-blue border (avoids expensive BackdropFilter).
class WinterFrostedCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final bool elevated;
  final bool highlighted;
  final VoidCallback? onTap;

  const WinterFrostedCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = WinterDecorations.cardRadius,
    this.elevated = false,
    this.highlighted = false,
    this.onTap,
  });

  @override
  State<WinterFrostedCard> createState() => _WinterFrostedCardState();
}

class _WinterFrostedCardState extends State<WinterFrostedCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final interactive = widget.onTap != null;

    Widget card = AnimatedContainer(
      duration: disableAnim
          ? Duration.zero
          : const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      margin: widget.margin,
      padding: widget.padding,
      decoration: WinterDecorations.frostedCard(
        c,
        elevated: widget.elevated,
        highlighted: widget.highlighted,
        radius: widget.radius,
      ),
      child: widget.child,
    );

    if (!interactive) return card;

    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: (_pressed && !disableAnim) ? 0.97 : 1.0,
        duration: disableAnim
            ? Duration.zero
            : const Duration(milliseconds: 130),
        curve: Curves.easeOutCubic,
        child: card,
      ),
    );
  }
}

/// Staggered fade + slide-up entrance for list/grid items (45ms stagger,
/// capped at index 7). Uses [FadeTransition] + [SlideTransition] (never
/// [Opacity] widgets) and skips in reduced-motion or test environments.
class WinterStaggeredEntrance extends StatefulWidget {
  final int index;
  final Widget child;

  const WinterStaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  State<WinterStaggeredEntrance> createState() =>
      _WinterStaggeredEntranceState();
}

class _WinterStaggeredEntranceState extends State<WinterStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _fade;
  Animation<Offset>? _slide;
  Timer? _delayTimer;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final disableAnim =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        !AppThemeController.festiveEffectsEnabled.value ||
        _isWidgetTest ||
        widget.index >= 8;

    if (disableAnim) return;

    final ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _ctrl = ctrl;
    final curved = CurvedAnimation(parent: ctrl, curve: Curves.easeOutCubic);
    _fade = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(curved);

    final delayMs = widget.index.clamp(0, 7) * 45;
    if (delayMs == 0) {
      ctrl.forward();
    } else {
      _delayTimer = Timer(Duration(milliseconds: delayMs), () {
        if (mounted) ctrl.forward();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_fade == null || _slide == null) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _fade!,
      child: SlideTransition(position: _slide!, child: widget.child),
    );
  }
}

/// Shows a Winter-styled modal dialog with rounded 24px corners and a soft
/// fade-in + slide-up transition.
Future<T?> showWinterDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
}) {
  final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.72),
    transitionDuration: disableAnim
        ? Duration.zero
        : const Duration(milliseconds: 250),
    pageBuilder: (ctx, _, _) => builder(ctx),
    transitionBuilder: (ctx, anim, _, child) {
      if (disableAnim) return child;
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Shows a Winter-styled bottom sheet with 24px top radius.
Future<T?> showWinterBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    builder: builder,
  );
}

/// Gradient AppBar container (midnight -> deep red tint) with optional subtle
/// twinkling string lights along the top edge and soft bottom glow.
class WinterHeaderSurface extends StatelessWidget {
  final Widget child;
  final bool showStringLights;
  final EdgeInsetsGeometry? padding;

  const WinterHeaderSurface({
    super.key,
    required this.child,
    this.showStringLights = false,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    return Container(
      decoration: BoxDecoration(
        gradient: WinterDecorations.appBarGradient(c),
        border: Border(bottom: BorderSide(color: c.border, width: 1.0)),
        boxShadow: c.isWinter ? WinterDecorations.appBarBottomGlow(c) : null,
      ),
      child: Stack(
        children: [
          if (padding != null) Padding(padding: padding!, child: child) else child,
          if (showStringLights && c.isWinter)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: WinterStringLightsBar(height: 16, bulbCount: 5),
            ),
        ],
      ),
    );
  }
}

/// Syntax-highlighted, dark-navy monospace code/JSON viewer styled to the
/// Winter palette (red keywords, pine-green strings, warm-gold numbers,
/// muted blue-gray comments). Runs zero animations for crisp legibility.
class WinterCodePreview extends StatelessWidget {
  final String code;
  final int? maxLines;

  const WinterCodePreview({
    super.key,
    required this.code,
    this.maxLines,
  });

  static final RegExp _tokenRegex = RegExp(
    r'(//[^\n]*|/\*[\s\S]*?\*/)|("(?:\\.|[^"\\])*")|(\b(?:uniform|varying|attribute|in|out|void|vec2|vec3|vec4|mat3|mat4|float|int|bool|true|false|null|return|if|else|for|precision|highp|mediump|lowp)\b)|(-?\b\d+(?:\.\d+)?\b)',
  );

  List<TextSpan> _highlight(String source, WinterColors c) {
    final spans = <TextSpan>[];
    var cursor = 0;

    for (final m in _tokenRegex.allMatches(source)) {
      if (m.start > cursor) {
        spans.add(
          TextSpan(
            text: source.substring(cursor, m.start),
            style: TextStyle(color: c.codeText),
          ),
        );
      }

      Color tokenColor = c.codeText;
      if (m.group(1) != null) {
        tokenColor = c.codeComment;
      } else if (m.group(2) != null) {
        tokenColor = c.codeString;
      } else if (m.group(3) != null) {
        tokenColor = c.codeKeyword;
      } else if (m.group(4) != null) {
        tokenColor = c.codeNumber;
      }

      spans.add(
        TextSpan(
          text: m.group(0),
          style: TextStyle(color: tokenColor),
        ),
      );
      cursor = m.end;
    }

    if (cursor < source.length) {
      spans.add(
        TextSpan(
          text: source.substring(cursor),
          style: TextStyle(color: c.codeText),
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.codeBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.codeBorder, width: 1.1),
      ),
      child: SelectableText.rich(
        TextSpan(
          style: WinterTheme.codeStyle(context, fontSize: 12),
          children: _highlight(code, c),
        ),
        maxLines: maxLines,
      ),
    );
  }
}

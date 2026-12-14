import 'package:flutter/material.dart';
import '../../../vv_global_nav_bar.dart';

/// Nether Portal theme palette faithful to the HTML design while supporting
/// both Dark mode and a crisp Amethyst Light mode counterpart.
class NetherPalette {
  final bool isDark;

  const NetherPalette(this.isDark);

  Color get bgTop => isDark ? const Color(0xFF120A1C) : const Color(0xFFF6F2FC);
  Color get bgOuter =>
      isDark ? const Color(0xFF06030A) : const Color(0xFFECE4F8);
  Color get deep => isDark ? const Color(0xFF171020) : Colors.white;
  Color get cardTop =>
      isDark ? const Color(0xFF1B1226) : const Color(0xFFFFFFFF);
  Color get elevated =>
      isDark ? const Color(0xFF24132F) : const Color(0xFFF1E8FC);

  Color get portalPurple => const Color(0xFF7B2CBB);
  Color get portalViolet =>
      isDark ? const Color(0xFFA64CE6) : const Color(0xFF8B35CF);
  Color get portalMagenta => const Color(0xFFD45BFA);
  Color get cryingPurple =>
      isDark ? const Color(0xFF75449B) : const Color(0xFF9361BF);
  Color get lavender =>
      isDark ? const Color(0xFFC99BFA) : const Color(0xFF6B21A8);

  Color get textPrimary =>
      isDark ? const Color(0xFFF4EFFB) : const Color(0xFF1A1026);
  Color get textSecondary =>
      isDark ? const Color(0xFFA99BB7) : const Color(0xFF5D4D72);
  Color get textMuted =>
      isDark ? const Color(0xFF6F6182) : const Color(0xFF7E6E93);
  Color get borderLine =>
      isDark ? const Color(0xFF3A2250) : const Color(0xFFCBB6E5);
  Color get dividerLine =>
      isDark ? const Color(0xFF2A1A3A) : const Color(0xFFE4D8F3);

  Color get ctaTop =>
      isDark ? const Color(0xFF4A1F72) : const Color(0xFF7B2CBB);
  Color get ctaBottom =>
      isDark ? const Color(0xFF2B1442) : const Color(0xFF581C87);
  Color get ctaAltBg =>
      isDark ? const Color(0xFF171020) : const Color(0xFFEDE5F7);
}

/// Notched pixelated container matching Piglix's [PixelatedCardPainter] and
/// [PixelatedBorderPainter] stepped corner geometry across the app.
class NetherPixelBox extends StatelessWidget {
  final Widget child;
  final Color fillColor;
  final Gradient? fillGradient;
  final Color borderColor;
  final double borderWidth;
  final double step;
  final List<BoxShadow>? glowShadows;
  final EdgeInsetsGeometry? padding;

  const NetherPixelBox({
    super.key,
    required this.child,
    required this.fillColor,
    required this.borderColor,
    this.fillGradient,
    this.borderWidth = 2.0,
    this.step = 3.0,
    this.glowShadows,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _NotchedPixelBoxPainter(
        fillColor: fillColor,
        fillGradient: fillGradient,
        borderColor: borderColor,
        borderWidth: borderWidth,
        step: step,
        glowShadows: glowShadows,
      ),
      foregroundPainter: PixelatedBorderPainter(
        borderColor: borderColor,
        borderWidth: borderWidth,
        step: step,
      ),
      child: ClipPath(
        clipper: PixelatedClipper(step),
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      ),
    );
  }
}

bool _shadowsEqual(List<BoxShadow>? a, List<BoxShadow>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class _NotchedPixelBoxPainter extends CustomPainter {
  final Color fillColor;
  final Gradient? fillGradient;
  final Color borderColor;
  final double borderWidth;
  final double step;
  final List<BoxShadow>? glowShadows;

  const _NotchedPixelBoxPainter({
    required this.fillColor,
    required this.fillGradient,
    required this.borderColor,
    required this.borderWidth,
    required this.step,
    this.glowShadows,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outerPath = PixelatedClipper.createPixelPath(
      size.width,
      size.height,
      0,
      step,
    );

    // Subtle elevation shadow matching PixelatedCardPainter + optional glow
    canvas.drawPath(
      outerPath.shift(const Offset(0, 3)),
      Paint()..color = Colors.black.withValues(alpha: 0.40),
    );
    if (glowShadows != null) {
      for (final s in glowShadows!) {
        canvas.drawPath(
          outerPath.shift(s.offset),
          Paint()
            ..color = s.color
            ..maskFilter = s.blurRadius > 0
                ? MaskFilter.blur(BlurStyle.normal, s.blurRadius * 0.5)
                : null,
        );
      }
    }

    final fillPaint = Paint();
    if (fillGradient != null) {
      fillPaint.shader = fillGradient!.createShader(rect);
    } else {
      fillPaint.color = fillColor;
    }
    canvas.drawPath(outerPath, fillPaint);

    // Inner light bevel matching PixelatedCardPainter
    canvas.drawPath(
      PixelatedClipper.createPixelPath(
        size.width,
        size.height,
        borderWidth * 0.5,
        step,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _NotchedPixelBoxPainter old) =>
      old.fillColor != fillColor ||
      old.fillGradient != fillGradient ||
      old.borderColor != borderColor ||
      old.borderWidth != borderWidth ||
      old.step != step ||
      !_shadowsEqual(old.glowShadows, glowShadows);
}

/// Primary/secondary Nether Portal CTA button (`.go.pix`) with sweeping diagonal
/// magenta shine effect matching the HTML prototype and consistent Piglix typography.
class NetherActionButton extends StatefulWidget {
  final Key? buttonKey;
  final String label;
  final NetherPalette palette;
  final bool enabled;
  final bool loading;
  final bool isSecondary;
  final VoidCallback? onPressed;

  const NetherActionButton({
    super.key,
    this.buttonKey,
    required this.label,
    required this.palette,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    this.isSecondary = false,
  });

  @override
  State<NetherActionButton> createState() => _NetherActionButtonState();
}

class _NetherActionButtonState extends State<NetherActionButton>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _sheenCtrl;
  bool _pressed = false;
  bool _hovered = false;
  bool _appBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sheenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bg = state != AppLifecycleState.resumed;
    if (bg == _appBackgrounded) return;
    _appBackgrounded = bg;
    if (mounted) _syncSheen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncSheen();
  }

  @override
  void didUpdateWidget(covariant NetherActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncSheen();
  }

  void _syncSheen() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final active =
        widget.enabled &&
        !widget.isSecondary &&
        !disableAnimations &&
        !_appBackgrounded;
    if (active) {
      if (!_sheenCtrl.isAnimating) {
        _sheenCtrl.repeat();
      }
    } else {
      _sheenCtrl.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sheenCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final canPress = widget.enabled && widget.onPressed != null;

    final Color borderColor = widget.isSecondary
        ? p.borderLine
        : (canPress ? p.portalViolet : p.borderLine);
    final Gradient? fillGrad = (!widget.isSecondary && canPress)
        ? LinearGradient(
            colors: _hovered
                ? [
                    Color.lerp(p.ctaTop, p.portalMagenta, 0.22)!,
                    Color.lerp(p.ctaBottom, p.portalPurple, 0.25)!,
                  ]
                : [p.ctaTop, p.ctaBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          )
        : null;
    final Color solidFill = widget.isSecondary
        ? p.ctaAltBg
        : (widget.loading ? p.ctaBottom : p.deep);

    final Color textColor = widget.isSecondary
        ? p.textSecondary
        : (canPress || widget.loading ? Colors.white : p.textMuted);

    return Transform.translate(
      offset: Offset(0, (_pressed && canPress) ? 2.0 : 0.0),
      child: NetherPixelBox(
        borderWidth: 2.0,
        step: 4.0,
        borderColor: borderColor,
        fillColor: solidFill,
        fillGradient: fillGrad,
        glowShadows: (!widget.isSecondary && canPress)
            ? [
                BoxShadow(
                  color: p.portalViolet.withValues(
                    alpha: _hovered ? 0.50 : 0.22,
                  ),
                  blurRadius: _hovered ? 14 : 10,
                ),
              ]
            : null,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (!widget.isSecondary && canPress)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _sheenCtrl,
                      builder: (context, _) {
                        if (_sheenCtrl.value >= 0.60) {
                          return const SizedBox.shrink();
                        }
                        final t = (_sheenCtrl.value / 0.60).clamp(0.0, 1.0);
                        final alignX = -2.4 + t * 4.8;
                        return Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(alignX - 0.45, -0.35),
                              end: Alignment(alignX + 0.45, 0.35),
                              colors: [
                                Colors.transparent,
                                p.portalMagenta.withValues(alpha: 0.35),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: widget.buttonKey,
                onHover: (v) => setState(() => _hovered = v),
                onTapDown: canPress
                    ? (_) => setState(() => _pressed = true)
                    : null,
                onTapCancel: () {
                  if (_pressed) setState(() => _pressed = false);
                },
                onTap: canPress
                    ? () {
                        if (_pressed) setState(() => _pressed = false);
                        widget.onPressed?.call();
                      }
                    : null,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 50),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  alignment: Alignment.center,
                  child: widget.loading
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Text(
                          widget.label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

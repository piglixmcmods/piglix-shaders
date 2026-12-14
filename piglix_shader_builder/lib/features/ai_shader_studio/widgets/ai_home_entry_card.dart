import 'dart:async';
import 'package:flutter/material.dart';
import '../../../theme_controller.dart';
import '../../../vv_global_nav_bar.dart';
import 'nether_pixel_box.dart';

/// Compact Nether Portal purple entry CTA matching START GENERATING's pixel button geometry and single-title typography.
class AiHomeEntryCard extends StatefulWidget {
  final AppPalette palette;
  final VoidCallback onTap;

  const AiHomeEntryCard({
    super.key,
    required this.palette,
    required this.onTap,
  });

  @override
  State<AiHomeEntryCard> createState() => _AiHomeEntryCardState();
}

class _AiHomeEntryCardState extends State<AiHomeEntryCard>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _sheenCtrl;
  Timer? _sheenGapTimer;
  bool _pressed = false;
  bool _hovered = false;
  bool _appBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sheenCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _sheenCtrl.addStatusListener(_onSheenStatus);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bg = state != AppLifecycleState.resumed;
    if (bg == _appBackgrounded) return;
    _appBackgrounded = bg;
    if (mounted) _scheduleOrStopSheen();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleOrStopSheen();
  }

  void _onSheenStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _sheenGapTimer?.cancel();
      if (!mounted ||
          _appBackgrounded ||
          MediaQuery.disableAnimationsOf(context)) {
        return;
      }
      _sheenGapTimer = Timer(const Duration(milliseconds: 2200), () {
        if (!mounted ||
            _appBackgrounded ||
            MediaQuery.disableAnimationsOf(context)) {
          return;
        }
        _sheenCtrl.forward(from: 0.0);
      });
    }
  }

  void _scheduleOrStopSheen() {
    if (_appBackgrounded || MediaQuery.disableAnimationsOf(context)) {
      _sheenGapTimer?.cancel();
      _sheenCtrl.stop();
    } else if (!_sheenCtrl.isAnimating &&
        !(_sheenGapTimer?.isActive ?? false)) {
      _sheenCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sheenGapTimer?.cancel();
    _sheenCtrl.removeStatusListener(_onSheenStatus);
    _sheenCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const s = 4.0;
    final nether = NetherPalette(widget.palette.isDark);
    final borderColor = _hovered ? nether.portalMagenta : nether.portalViolet;

    return Semantics(
      button: true,
      label: 'Create with AI',
      child: Transform.translate(
        offset: Offset(0, _pressed ? 1.5 : 0.0),
        child: SizedBox(
          height: 54,
          child: CustomPaint(
            painter: PixelatedCardPainter(
              fillColor: nether.ctaBottom,
              borderColor: borderColor,
              borderWidth: 2.0,
              step: s,
              hasShadow: true,
            ),
            foregroundPainter: PixelatedBorderPainter(
              borderColor: borderColor,
              borderWidth: 2.0,
              step: s,
            ),
            child: ClipPath(
              clipper: PixelatedClipper(s),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('home_ai_studio_card'),
                      onHover: (v) => setState(() => _hovered = v),
                      onTapDown: (_) => setState(() => _pressed = true),
                      onTapCancel: () {
                        if (_pressed) setState(() => _pressed = false);
                      },
                      onTap: () {
                        if (_pressed) setState(() => _pressed = false);
                        widget.onTap();
                      },
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: _hovered
                                ? [
                                    Color.lerp(
                                      nether.ctaTop,
                                      nether.portalMagenta,
                                      0.2,
                                    )!,
                                    nether.ctaBottom,
                                  ]
                                : [nether.ctaTop, nether.ctaBottom],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'CREATE WITH AI',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15.0,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                                shadows: [
                                  Shadow(
                                    color: Colors.black54,
                                    blurRadius: 4,
                                    offset: Offset(0, 1.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _sheenCtrl,
                          builder: (context, _) {
                            if (!_sheenCtrl.isAnimating &&
                                _sheenCtrl.value == 0.0) {
                              return const SizedBox.shrink();
                            }
                            final alignX = -2.4 + _sheenCtrl.value * 4.8;
                            return Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment(alignX - 0.5, -0.4),
                                  end: Alignment(alignX + 0.5, 0.4),
                                  colors: [
                                    Colors.transparent,
                                    nether.portalMagenta.withValues(
                                      alpha: 0.35,
                                    ),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

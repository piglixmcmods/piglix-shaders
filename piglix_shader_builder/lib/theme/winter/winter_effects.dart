import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../theme_controller.dart';
import 'winter_colors.dart';
import 'winter_decorations.dart';

bool get _isRunningInWidgetTest => WidgetsBinding.instance.runtimeType
    .toString()
    .contains('TestWidgetsFlutterBinding');

// ─────────────────────────────────────────────────────────────────────────────
//  1. PRE-ALLOCATED SNOWFALL OVERLAY (1 CustomPainter, 1 Controller, 3 Layers)
// ─────────────────────────────────────────────────────────────────────────────

class _SnowParticle {
  double x; // Normalized 0..1
  double y; // Normalized 0..1
  final double radius;
  final double speedY; // Normalized screens per second
  final double driftAmp; // Horizontal sway amplitude
  final double driftFreq;
  final double phase;
  final int layer; // 0 = far, 1 = mid, 2 = near
  final double alpha;

  _SnowParticle({
    required this.x,
    required this.y,
    required this.radius,
    required this.speedY,
    required this.driftAmp,
    required this.driftFreq,
    required this.phase,
    required this.layer,
    required this.alpha,
  });
}

/// Lightweight snowfall background for the Home screen.
///
/// Performance guarantees:
/// - ONE [AnimationController] (single ticker) driving ONE [CustomPainter].
/// - Pre-allocated fixed pool of 48 particles across 3 parallax depth layers
///   (zero per-frame object allocations).
/// - Wrapped in [RepaintBoundary] and [IgnorePointer].
/// - Automatically pauses on app background, shader busy, Reduce Motion,
///   festive-effects off, or when frame times exceed ~20ms consistently.
class WinterSnowfallOverlay extends StatefulWidget {
  final int maxParticles;
  final bool paused;
  final bool allowInTests;

  const WinterSnowfallOverlay({
    super.key,
    this.maxParticles = 48,
    this.paused = false,
    this.allowInTests = false,
  });

  @override
  State<WinterSnowfallOverlay> createState() => _WinterSnowfallOverlayState();
}

class _WinterSnowfallOverlayState extends State<WinterSnowfallOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  late final List<_SnowParticle> _particles;

  bool _isAppResumed = true;
  bool _disableAnimations = false;
  int _activeCount = 48;
  bool _qualityDisabled = false;

  // Frame-timing sliding window for adaptive quality fallback (>20ms threshold).
  static const int _windowSize = 12;
  static const int _slowThresholdUs = 20000;
  final List<int> _recentFrameUs = <int>[];
  int _lastTickUs = 0;
  double _elapsedSec = 0.0;
  bool _timingsRegistered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final count = widget.maxParticles.clamp(12, 60);
    _activeCount = count;
    _particles = _allocateParticles(count);

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..addListener(_onTick);

    AppThemeController.isWinterTheme.addListener(_syncPlayback);
    AppThemeController.festiveEffectsEnabled.addListener(_syncPlayback);
    AppThemeController.isShaderBusy.addListener(_syncPlayback);
  }

  static List<_SnowParticle> _allocateParticles(int count) {
    final rng = math.Random(20261225);
    return List<_SnowParticle>.generate(count, (i) {
      final layer = i % 3; // 0: far, 1: mid, 2: near
      final radius = switch (layer) {
        0 => 1.3 + rng.nextDouble() * 0.9,
        1 => 2.1 + rng.nextDouble() * 1.1,
        _ => 3.0 + rng.nextDouble() * 1.3,
      };
      final speedY = switch (layer) {
        0 => 0.024 + rng.nextDouble() * 0.016,
        1 => 0.045 + rng.nextDouble() * 0.022,
        _ => 0.072 + rng.nextDouble() * 0.028,
      };
      final alpha = switch (layer) {
        0 => 0.22 + rng.nextDouble() * 0.14,
        1 => 0.42 + rng.nextDouble() * 0.18,
        _ => 0.65 + rng.nextDouble() * 0.22,
      };
      return _SnowParticle(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: radius,
        speedY: speedY,
        driftAmp: 0.008 + layer * 0.005 + rng.nextDouble() * 0.006,
        driftFreq: 0.6 + rng.nextDouble() * 0.9,
        phase: rng.nextDouble() * math.pi * 2.0,
        layer: layer,
        alpha: alpha,
      );
    }, growable: false);
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || !_controller.isAnimating || _qualityDisabled) return;
    for (final t in timings) {
      final totalUs = t.totalSpan.inMicroseconds;
      _recentFrameUs.add(totalUs);
      if (_recentFrameUs.length > _windowSize) {
        _recentFrameUs.removeAt(0);
      }
    }
    if (_recentFrameUs.length < _windowSize) return;

    var slowFrames = 0;
    for (var i = 0; i < _recentFrameUs.length; i++) {
      if (_recentFrameUs[i] > _slowThresholdUs) slowFrames++;
    }
    if (slowFrames >= 9) {
      _recentFrameUs.clear();
      if (_activeCount > 24) {
        _activeCount = (_activeCount ~/ 2).clamp(16, 30);
      } else {
        _qualityDisabled = true;
        _syncPlayback();
      }
    }
  }

  void _onTick() {
    final nowUs = _controller.lastElapsedDuration?.inMicroseconds ?? 0;
    double dt = 1 / 60.0;
    if (_lastTickUs > 0 && nowUs > _lastTickUs) {
      dt = ((nowUs - _lastTickUs) / 1000000.0).clamp(0.0, 0.05);
    }
    _lastTickUs = nowUs;
    _elapsedSec += dt;

    final limit = _activeCount;
    for (var i = 0; i < limit; i++) {
      final p = _particles[i];
      p.y += p.speedY * dt;
      if (p.y > 1.04) {
        p.y = -0.04;
      }
    }
  }

  bool get _shouldAnimate {
    if (!mounted) return false;
    if (widget.paused || _qualityDisabled) return false;
    if (!_isAppResumed || _disableAnimations) return false;
    if (!AppThemeController.isWinterTheme.value) return false;
    if (!AppThemeController.festiveEffectsEnabled.value) return false;
    if (AppThemeController.isShaderBusy.value) return false;
    if (_isRunningInWidgetTest && !widget.allowInTests) return false;
    return true;
  }

  void _syncPlayback() {
    if (!mounted) return;
    final run = _shouldAnimate;
    if (run) {
      if (!_timingsRegistered) {
        _timingsRegistered = true;
        SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
      }
      if (!_controller.isAnimating) {
        _lastTickUs = 0;
        _controller.repeat();
      }
    } else {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant WinterSnowfallOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) {
      _syncPlayback();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed != _isAppResumed) {
      _isAppResumed = resumed;
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    if (_timingsRegistered) {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    }
    AppThemeController.isWinterTheme.removeListener(_syncPlayback);
    AppThemeController.festiveEffectsEnabled.removeListener(_syncPlayback);
    AppThemeController.isShaderBusy.removeListener(_syncPlayback);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final show =
        c.isWinter &&
        AppThemeController.festiveEffectsEnabled.value &&
        !_qualityDisabled &&
        !_disableAnimations;
    if (!show) return const SizedBox.shrink();

    final snowTint = c.isDark
        ? const Color(0xFFF4F9FF)
        : c.iceBlue.withValues(alpha: 0.72);

    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: _SnowfallPainter(
            repaint: _controller,
            particles: _particles,
            activeCount: _activeCount,
            snowColor: snowTint,
            iceTint: c.iceBlue,
            getElapsedSec: () => _elapsedSec,
          ),
        ),
      ),
    );
  }
}

class _SnowfallPainter extends CustomPainter {
  final List<_SnowParticle> particles;
  final int activeCount;
  final Color snowColor;
  final Color iceTint;
  final double Function() getElapsedSec;

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;

  _SnowfallPainter({
    required Listenable repaint,
    required this.particles,
    required this.activeCount,
    required this.snowColor,
    required this.iceTint,
    required this.getElapsedSec,
  }) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final t = getElapsedSec();

    for (var i = 0; i < activeCount; i++) {
      final p = particles[i];
      final sway = math.sin(t * p.driftFreq + p.phase) * p.driftAmp;
      final cx = ((p.x + sway) % 1.0) * w;
      final cy = p.y * h;
      final baseColor = p.layer == 1 ? iceTint : snowColor;
      _fillPaint.color = baseColor.withValues(alpha: p.alpha);
      canvas.drawCircle(Offset(cx, cy), p.radius, _fillPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowfallPainter oldDelegate) =>
      oldDelegate.activeCount != activeCount ||
      oldDelegate.snowColor != snowColor ||
      oldDelegate.iceTint != iceTint;
}

// ─────────────────────────────────────────────────────────────────────────────
//  2. TWINKLING STRING LIGHTS BAR (5 Vector Bulbs, 1 Controller, Scoped)
// ─────────────────────────────────────────────────────────────────────────────

/// Subtle vector string lights draped along the top of the AppBar.
/// Uses ONE [AnimationController] scoped to a [RepaintBoundary] around the
/// lights only.
class WinterStringLightsBar extends StatefulWidget {
  final double height;
  final int bulbCount;
  final bool allowInTests;

  const WinterStringLightsBar({
    super.key,
    this.height = 18,
    this.bulbCount = 5,
    this.allowInTests = false,
  });

  @override
  State<WinterStringLightsBar> createState() => _WinterStringLightsBarState();
}

class _WinterStringLightsBarState extends State<WinterStringLightsBar>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  bool _isAppResumed = true;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    AppThemeController.isWinterTheme.addListener(_syncPlayback);
    AppThemeController.festiveEffectsEnabled.addListener(_syncPlayback);
    AppThemeController.isShaderBusy.addListener(_syncPlayback);
  }

  void _syncPlayback() {
    if (!mounted) return;
    final shouldRun =
        _isAppResumed &&
        !_disableAnimations &&
        AppThemeController.isWinterTheme.value &&
        AppThemeController.festiveEffectsEnabled.value &&
        !AppThemeController.isShaderBusy.value &&
        (widget.allowInTests || !_isRunningInWidgetTest);

    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed != _isAppResumed) {
      _isAppResumed = resumed;
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    AppThemeController.isWinterTheme.removeListener(_syncPlayback);
    AppThemeController.festiveEffectsEnabled.removeListener(_syncPlayback);
    AppThemeController.isShaderBusy.removeListener(_syncPlayback);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    if (!c.isWinter || !AppThemeController.festiveEffectsEnabled.value) {
      return const SizedBox.shrink();
    }

    return RepaintBoundary(
      child: IgnorePointer(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return CustomPaint(
                painter: _StringLightsPainter(
                  phase: _disableAnimations ? 0.25 : _controller.value,
                  bulbCount: widget.bulbCount,
                  wireColor: c.isDark
                      ? const Color(0xFF284B3C)
                      : const Color(0xFF2E6B4E),
                  colors: const <Color>[
                    Color(0xFFD62839), // Red
                    Color(0xFFFFD166), // Gold
                    Color(0xFF2E8B57), // Green
                    Color(0xFFA8DADC), // Ice blue
                    Color(0xFFD62839), // Red
                    Color(0xFFFFD166), // Gold
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StringLightsPainter extends CustomPainter {
  final double phase;
  final int bulbCount;
  final Color wireColor;
  final List<Color> colors;

  const _StringLightsPainter({
    required this.phase,
    required this.bulbCount,
    required this.wireColor,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final wirePaint = Paint()
      ..color = wireColor.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..isAntiAlias = true;

    final wirePath = Path()..moveTo(0, 2);
    final segW = size.width / (bulbCount + 1);
    for (var i = 0; i <= bulbCount; i++) {
      final startX = i * segW;
      final endX = (i + 1) * segW;
      final midX = (startX + endX) * 0.5;
      wirePath.quadraticBezierTo(midX, 8.0, endX, 2.5);
    }
    canvas.drawPath(wirePath, wirePaint);

    final socketPaint = Paint()..color = const Color(0xFF1F2D3D);
    final bulbPaint = Paint()..style = PaintingStyle.fill;
    final glowPaint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < bulbCount; i++) {
      final t = (i + 1) / (bulbCount + 1);
      final x = t * size.width;
      final y = 6.2 + math.sin(t * math.pi) * 1.4;
      final bulbColor = colors[i % colors.length];

      // Staggered twinkle phase per bulb
      final wave = 0.5 + 0.5 * math.sin((phase * math.pi * 2.0) + i * 1.25);
      final brightness = 0.52 + 0.48 * wave;

      // Soft radial halo without expensive blur shader
      glowPaint.color = bulbColor.withValues(alpha: 0.22 * brightness);
      canvas.drawCircle(Offset(x, y + 4.5), 7.5, glowPaint);

      // Tiny socket cap
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x, y), width: 4.0, height: 3.0),
        socketPaint,
      );

      // Bulb body
      bulbPaint.color = Color.lerp(
        bulbColor.withValues(alpha: 0.55),
        bulbColor,
        brightness,
      )!;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y + 4.3), width: 5.8, height: 7.4),
        bulbPaint,
      );

      // Specular highlight dot
      bulbPaint.color = Colors.white.withValues(alpha: 0.65 * brightness);
      canvas.drawCircle(Offset(x - 0.9, y + 3.0), 1.0, bulbPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StringLightsPainter old) =>
      old.phase != phase || old.bulbCount != bulbCount;
}

// ─────────────────────────────────────────────────────────────────────────────
//  3. VECTOR SNOWFLAKE, LOADING SNOWFLAKE, HOLLY CORNER & SANTA HAT BADGE
// ─────────────────────────────────────────────────────────────────────────────

/// Crisp 6-branch vector snowflake icon drawn with [CustomPainter].
class WinterSnowflakeIcon extends StatelessWidget {
  final double size;
  final Color? color;

  const WinterSnowflakeIcon({super.key, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _SnowflakePainter(color: color ?? c.accentGold),
      ),
    );
  }
}

class _SnowflakePainter extends CustomPainter {
  final Color color;
  const _SnowflakePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final r = math.min(cx, cy) * 0.88;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.3, size.width * 0.085)
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    for (var i = 0; i < 6; i++) {
      final angle = (i * math.pi) / 3.0;
      final dx = math.cos(angle);
      final dy = math.sin(angle);
      canvas.drawLine(
        Offset(cx, cy),
        Offset(cx + dx * r, cy + dy * r),
        paint,
      );

      // Side chevrons at 62% of branch
      final bx = cx + dx * r * 0.60;
      final by = cy + dy * r * 0.60;
      final twigLen = r * 0.28;
      final leftA = angle + 0.65;
      final rightA = angle - 0.65;
      canvas.drawLine(
        Offset(bx, by),
        Offset(bx + math.cos(leftA) * twigLen, by + math.sin(leftA) * twigLen),
        paint,
      );
      canvas.drawLine(
        Offset(bx, by),
        Offset(
          bx + math.cos(rightA) * twigLen,
          by + math.sin(rightA) * twigLen,
        ),
        paint,
      );
    }

    canvas.drawCircle(
      Offset(cx, cy),
      math.max(1.4, size.width * 0.08),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SnowflakePainter old) => old.color != color;
}

/// Animated snowflake replacement for plain spinners in loading/empty states.
class WinterLoadingSnowflake extends StatefulWidget {
  final double size;
  final Color? color;
  final bool allowInTests;

  const WinterLoadingSnowflake({
    super.key,
    this.size = 40,
    this.color,
    this.allowInTests = false,
  });

  @override
  State<WinterLoadingSnowflake> createState() => _WinterLoadingSnowflakeState();
}

class _WinterLoadingSnowflakeState extends State<WinterLoadingSnowflake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final shouldRun =
        !_disableAnimations &&
        AppThemeController.festiveEffectsEnabled.value &&
        (widget.allowInTests || !_isRunningInWidgetTest);
    if (shouldRun) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      if (_ctrl.isAnimating) _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    final tint = widget.color ?? (c.isWinter ? c.iceHighlight : c.primary);
    if (_disableAnimations || !AppThemeController.festiveEffectsEnabled.value) {
      return WinterSnowflakeIcon(size: widget.size, color: tint);
    }
    return RepaintBoundary(
      child: RotationTransition(
        turns: _ctrl,
        child: WinterSnowflakeIcon(size: widget.size, color: tint),
      ),
    );
  }
}

/// Small vector holly leaves & berries corner ornament.
class WinterHollyCorner extends StatelessWidget {
  final double size;
  final bool mirrorX;

  const WinterHollyCorner({
    super.key,
    this.size = 34,
    this.mirrorX = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    if (!c.isWinter || !AppThemeController.festiveEffectsEnabled.value) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: Transform.scale(
          scaleX: mirrorX ? -1.0 : 1.0,
          child: CustomPaint(
            size: Size.square(size),
            painter: _HollyPainter(
              leafColor: c.secondary,
              leafHighlight: const Color(0xFF3DA66E),
              berryColor: c.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _HollyPainter extends CustomPainter {
  final Color leafColor;
  final Color leafHighlight;
  final Color berryColor;

  const _HollyPainter({
    required this.leafColor,
    required this.leafHighlight,
    required this.berryColor,
  });

  void _drawLeaf(Canvas canvas, Offset origin, double angle, double len) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(len * 0.25, -len * 0.34, len * 0.48, -len * 0.18)
      ..quadraticBezierTo(len * 0.72, -len * 0.36, len, 0)
      ..quadraticBezierTo(len * 0.72, len * 0.36, len * 0.48, len * 0.18)
      ..quadraticBezierTo(len * 0.25, len * 0.34, 0, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = leafColor);
    canvas.drawLine(
      Offset(2, 0),
      Offset(len * 0.85, 0),
      Paint()
        ..color = leafHighlight.withValues(alpha: 0.6)
        ..strokeWidth = 1.0,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    _drawLeaf(canvas, Offset(s * 0.25, s * 0.28), 0.15, s * 0.68);
    _drawLeaf(canvas, Offset(s * 0.24, s * 0.30), 1.08, s * 0.64);

    final berryPaint = Paint()..color = berryColor;
    final shinePaint = Paint()..color = Colors.white.withValues(alpha: 0.65);
    final berries = [
      Offset(s * 0.22, s * 0.24),
      Offset(s * 0.34, s * 0.20),
      Offset(s * 0.28, s * 0.35),
    ];
    final r = s * 0.095;
    for (final b in berries) {
      canvas.drawCircle(b, r, berryPaint);
      canvas.drawCircle(b + Offset(-r * 0.28, -r * 0.28), r * 0.28, shinePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HollyPainter old) =>
      old.leafColor != leafColor || old.berryColor != berryColor;
}

/// Tiny vector Santa hat ornament for the app header / logo.
class WinterSantaHatBadge extends StatelessWidget {
  final double size;

  const WinterSantaHatBadge({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    if (!c.isWinter || !AppThemeController.festiveEffectsEnabled.value) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          size: Size.square(size),
          painter: _SantaHatPainter(
            red: c.primary,
            fur: const Color(0xFFF4F9FF),
          ),
        ),
      ),
    );
  }
}

class _SantaHatPainter extends CustomPainter {
  final Color red;
  final Color fur;

  const _SantaHatPainter({required this.red, required this.fur});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final hatPath = Path()
      ..moveTo(w * 0.14, h * 0.72)
      ..quadraticBezierTo(w * 0.36, h * 0.14, w * 0.80, h * 0.28)
      ..quadraticBezierTo(w * 0.74, h * 0.56, w * 0.76, h * 0.72)
      ..close();
    canvas.drawPath(hatPath, Paint()..color = red);

    // Pom-pom
    canvas.drawCircle(Offset(w * 0.83, h * 0.30), w * 0.12, Paint()..color = fur);

    // Fluffy white brim
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.10, h * 0.66, w * 0.70, h * 0.22),
        Radius.circular(h * 0.11),
      ),
      Paint()..color = fur,
    );
  }

  @override
  bool shouldRepaint(covariant _SantaHatPainter old) =>
      old.red != red || old.fur != fur;
}

/// Static aurora gradient glow placed behind the top header.
class WinterAuroraHeader extends StatelessWidget {
  final double height;

  const WinterAuroraHeader({super.key, this.height = 170});

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    if (!c.isWinter || !AppThemeController.festiveEffectsEnabled.value) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: WinterDecorations.auroraHeaderGradient(c),
          ),
        ),
      ),
    );
  }
}

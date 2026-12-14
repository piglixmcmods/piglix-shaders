import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'nether_pixel_box.dart';

/// Adaptive quality tiers so budget Android devices maintain smooth frame times
/// while preserving the obsidian frame + swirling Nether Portal identity.
enum PortalQualityTier { high, balanced, low }

typedef PortalQualityBudget = ({
  int nx,
  int ny,
  int maxDust,
  bool blockHalos,
  double dotStep,
  bool animateDots,
});

class _PortalStage {
  final double startSec;
  final String text;
  const _PortalStage(this.startSec, this.text);
}

const List<_PortalStage> _kPortalStages = [
  _PortalStage(0.0, 'Opening the portal...'),
  _PortalStage(1.4, 'Building the frame...'),
  _PortalStage(3.05, 'Awakening the energy...'),
  _PortalStage(5.2, 'Crafting your shader...'),
  _PortalStage(9.0, 'Almost there...'),
];

/// Pure deterministic timeline & quality budgets for the Nether Portal loader.
class NetherPortalTimeline {
  NetherPortalTimeline._();

  static const int cols = 4;
  static const int rows = 5;
  static const int blockCount = 14;
  static const double frameStartSec = 0.15;
  static const double blockStaggerSec = 0.20;
  static const double blockIgniteDurSec = 0.28;
  static const double frameCompleteSec = 3.03;
  static const double pulseStartSec = 3.05;
  static const double pulseDurSec = 0.45;
  static const double interiorStartSec = 3.35;
  static const double interiorFadeDurSec = 0.85;
  static const double totalCycleSec = 12.0;

  static int get stageCount => _kPortalStages.length;

  /// Deterministic perimeter block placement order around the 4x5 Nether frame.
  static List<(int col, int row)> buildPerimeterOrder() {
    final list = <(int, int)>[];
    for (var r = 4; r >= 0; r--) {
      list.add((0, r));
    }
    for (var c = 1; c <= 3; c++) {
      list.add((c, 0));
    }
    for (var r = 1; r <= 4; r++) {
      list.add((3, r));
    }
    list.add((2, 4));
    list.add((1, 4));
    return List<(int, int)>.unmodifiable(list);
  }

  /// Activation fraction `[0..1]` for frame block [blockIndex] at time [t].
  static double blockIgniteProgress(int blockIndex, double t) {
    final start = frameStartSec + blockIndex * blockStaggerSec;
    return (((t - start) + 1e-9) / blockIgniteDurSec).clamp(0.0, 1.0);
  }

  /// True once all 14 obsidian frame blocks have locked & illuminated.
  static bool isFrameComplete(double t) => t + 1e-9 >= frameCompleteSec;

  /// Smooth `[0..1..0]` energy surge across the completed frame strictly after
  /// all 14 blocks lock ([pulseStartSec] >= [frameCompleteSec]).
  static double framePulse(double t) {
    if (t < pulseStartSec || t > pulseStartSec + pulseDurSec) return 0.0;
    return math
        .sin(((t - pulseStartSec) / pulseDurSec) * math.pi)
        .clamp(0.0, 1.0);
  }

  /// Portal interior activation `[0..1]`; stays `0.0` until after frame locks.
  static double portalActivation(double t) {
    return ((t - interiorStartSec) / interiorFadeDurSec).clamp(0.0, 1.0);
  }

  /// Progress bar fraction clamped strictly below 100% until backend finishes.
  static double progressBarFraction(double t, {required bool reducedMotion}) {
    if (reducedMotion) return 0.72;
    return (t / totalCycleSec).clamp(0.04, 0.94);
  }

  static int stageIndexForSeconds(double t) {
    var active = 0;
    for (var i = 0; i < _kPortalStages.length; i++) {
      if (t >= _kPortalStages[i].startSec) active = i;
    }
    return active;
  }

  static String stageTextForIndex(int index) {
    final clamped = index.clamp(0, _kPortalStages.length - 1);
    return _kPortalStages[clamped].text;
  }

  static PortalQualityBudget budgetForQuality(PortalQualityTier tier) {
    switch (tier) {
      case PortalQualityTier.high:
        return (
          nx: 16,
          ny: 24,
          maxDust: 36,
          blockHalos: true,
          dotStep: 20.0,
          animateDots: true,
        );
      case PortalQualityTier.balanced:
        return (
          nx: 12,
          ny: 18,
          maxDust: 22,
          blockHalos: true,
          dotStep: 24.0,
          animateDots: true,
        );
      case PortalQualityTier.low:
        return (
          nx: 9,
          ny: 14,
          maxDust: 12,
          blockHalos: false,
          dotStep: 26.0,
          animateDots: false,
        );
    }
  }
}

/// Hysteresis + cooldown controller for adaptive [PortalQualityTier] scaling.
/// Prevents rapid oscillation between tiers while allowing gradual recovery
/// after transient frame spikes (capped at [maxRecoveries] per lifecycle).
class AdaptivePortalQualityController {
  static const int slowFrameThresholdUs = 22000;
  static const int healthyFrameThresholdUs = 15000;
  static const int slowStreakRequired = 6;
  static const int healthyStreakRequired = 30;
  static const Duration transitionCooldown = Duration(seconds: 4);
  static const Duration resumeGrace = Duration(milliseconds: 500);
  static const int maxRecoveries = 2;

  PortalQualityTier _tier;
  int _slowStreak = 0;
  int _healthyStreak = 0;
  int _recoveryCount = 0;
  DateTime? _lastTransitionAt;
  DateTime? _ignoreUntil;

  AdaptivePortalQualityController({
    PortalQualityTier initialTier = PortalQualityTier.high,
  }) : _tier = initialTier;

  PortalQualityTier get tier => _tier;
  int get slowStreak => _slowStreak;
  int get healthyStreak => _healthyStreak;
  int get recoveryCount => _recoveryCount;

  void onBackgrounded() {
    _slowStreak = 0;
    _healthyStreak = 0;
  }

  void onResumed(DateTime now) {
    _slowStreak = 0;
    _healthyStreak = 0;
    _ignoreUntil = now.add(resumeGrace);
  }

  bool _cooldownElapsed(DateTime now) {
    final last = _lastTransitionAt;
    if (last == null) return true;
    return now.difference(last) >= transitionCooldown;
  }

  /// Processes one frame span in microseconds. Returns true if [tier] changed.
  bool recordFrameSpanUs(int totalSpanUs, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    if (_ignoreUntil != null && ts.isBefore(_ignoreUntil!)) {
      return false;
    }
    if (!_cooldownElapsed(ts)) {
      // Do not accumulate stale streaks while waiting out transition cooldown.
      _slowStreak = 0;
      _healthyStreak = 0;
      return false;
    }

    if (totalSpanUs > slowFrameThresholdUs) {
      _slowStreak++;
      _healthyStreak = 0;
      if (_slowStreak >= slowStreakRequired && _tier != PortalQualityTier.low) {
        _tier = _tier == PortalQualityTier.high
            ? PortalQualityTier.balanced
            : PortalQualityTier.low;
        _slowStreak = 0;
        _lastTransitionAt = ts;
        return true;
      }
      return false;
    }

    if (totalSpanUs <= healthyFrameThresholdUs) {
      _healthyStreak++;
      _slowStreak = 0;
      if (_healthyStreak >= healthyStreakRequired &&
          _recoveryCount < maxRecoveries &&
          _tier != PortalQualityTier.high) {
        _tier = _tier == PortalQualityTier.low
            ? PortalQualityTier.balanced
            : PortalQualityTier.high;
        _healthyStreak = 0;
        _recoveryCount++;
        _lastTransitionAt = ts;
        return true;
      }
      return false;
    }

    // Neutral deadband (15ms..22ms): reset opposing streaks cleanly
    _slowStreak = 0;
    _healthyStreak = 0;
    return false;
  }
}

class _PortalDust {
  final double sx;
  final double sy;
  final double period;
  final double phase;
  final double vx;
  final double vy;
  final int colorIndex;
  final bool big;

  const _PortalDust({
    required this.sx,
    required this.sy,
    required this.period,
    required this.phase,
    required this.vx,
    required this.vy,
    required this.colorIndex,
    required this.big,
  });
}

class _FrameTextures {
  final List<ui.Image> obsidian;
  final List<ui.Image> crying;
  final List<ui.Image> glow;

  const _FrameTextures({
    required this.obsidian,
    required this.crying,
    required this.glow,
  });

  void dispose() {
    for (final img in obsidian) {
      img.dispose();
    }
    for (final img in crying) {
      img.dispose();
    }
    for (final img in glow) {
      img.dispose();
    }
  }
}

class _PolarGridCache {
  final int nx;
  final int ny;
  final Float32List pa;
  final Float32List pr;

  _PolarGridCache(this.nx, this.ny)
    : pa = Float32List(nx * ny),
      pr = Float32List(nx * ny) {
    for (var j = 0; j < ny; j++) {
      for (var i = 0; i < nx; i++) {
        final dx = (i + 0.5 - nx / 2) / (nx / 2);
        final dy = (j + 0.5 - ny / 2) / (ny / 2);
        final idx = j * nx + i;
        pa[idx] = math.atan2(dy, dx);
        pr[idx] = math.sqrt(dx * dx + dy * dy);
      }
    }
  }
}

/// Pure Flutter Nether Portal generation animation implementing sequential
/// obsidian -> crying obsidian ignition, frame energy lock pulse, swirling
/// purple spiral interior, and drifting particles while keeping rebuilds off
/// the 60fps tick path and pausing automatically on background or reduced motion.
class AiNetherPortalProcessing extends StatefulWidget {
  final NetherPalette palette;

  /// Optional explicit quality tier (used by tests or low-end presets).
  /// When null, starts at [PortalQualityTier.high] and steps down automatically
  /// if sustained slow frames are detected via frame timings.
  final PortalQualityTier? qualityOverride;

  const AiNetherPortalProcessing({
    super.key,
    required this.palette,
    this.qualityOverride,
  });

  @override
  State<AiNetherPortalProcessing> createState() =>
      _AiNetherPortalProcessingState();
}

class _AiNetherPortalProcessingState extends State<AiNetherPortalProcessing>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final List<(int col, int row)> _order =
      NetherPortalTimeline.buildPerimeterOrder();
  static final Float32List _noiseGrid = _buildNoiseGrid();
  static final List<_PortalDust> _dust = _buildDust();
  static final Map<PortalQualityTier, _PolarGridCache> _polarCache = {
    for (final tier in PortalQualityTier.values) tier: _buildPolarForTier(tier),
  };

  static _PolarGridCache _buildPolarForTier(PortalQualityTier tier) {
    final b = NetherPortalTimeline.budgetForQuality(tier);
    return _PolarGridCache(b.nx, b.ny);
  }

  final ValueNotifier<double> _elapsedSec = ValueNotifier<double>(0.0);
  final ValueNotifier<int> _stageIndex = ValueNotifier<int>(0);
  late final AdaptivePortalQualityController _qualityCtrl;
  late PortalQualityTier _qualityTier;
  Ticker? _ticker;
  Timer? _reducedMotionTimer;
  _FrameTextures? _textures;
  bool _disposed = false;
  bool _appBackgrounded = false;
  bool _timingsRegistered = false;

  static double _hs(int i, int j, int s) {
    var h = (i * 374761393 + j * 668265263 + s * 982451653).toSigned(32);
    h = ((h ^ (h >> 13)) * 1274126177).toSigned(32);
    final u = (h ^ (h >> 16)) & 0x7FFFFFFF;
    return u / 2147483647.0;
  }

  static Float32List _buildNoiseGrid() {
    final g = Float32List(4096);
    for (var k = 0; k < 4096; k++) {
      g[k] = _hs(k % 64, k ~/ 64, 21);
    }
    return g;
  }

  static List<_PortalDust> _buildDust() {
    return List<_PortalDust>.generate(36, (i) {
      return _PortalDust(
        sx: _hs(i, 1, 5),
        sy: _hs(i, 2, 5),
        period: 2.0 + _hs(i, 3, 5) * 2.2,
        phase: _hs(i, 4, 5),
        vx: _hs(i, 5, 5) - 0.5,
        vy: 0.3 + _hs(i, 6, 5) * 0.8,
        colorIndex: i % 3,
        big: _hs(i, 7, 5) > 0.75,
      );
    }, growable: false);
  }

  static const List<int> _obPalette = [
    0xFF0C0814,
    0xFF120C1F,
    0xFF181029,
    0xFF1F1535,
    0xFF2A1C48,
    0xFF3A2A63,
  ];
  static const List<int> _cryPalette = [
    0xFF4B1A85,
    0xFF6D28C4,
    0xFF9B4BE8,
    0xFFC084FC,
  ];

  @override
  void initState() {
    super.initState();
    _qualityTier = widget.qualityOverride ?? PortalQualityTier.high;
    _qualityCtrl = AdaptivePortalQualityController(initialTier: _qualityTier);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bakeBlockTextures());
    _ticker = createTicker((elapsed) {
      if (_disposed) return;
      final secs = elapsed.inMilliseconds / 1000.0;
      _elapsedSec.value = secs;
      final nextStage = NetherPortalTimeline.stageIndexForSeconds(secs);
      if (nextStage != _stageIndex.value) {
        _stageIndex.value = nextStage;
      }
    });
    if (widget.qualityOverride == null) {
      SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
      _timingsRegistered = true;
    }
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (_disposed || widget.qualityOverride != null || _appBackgrounded) return;
    final now = DateTime.now();
    for (final timing in timings) {
      if (_qualityCtrl.recordFrameSpanUs(
        timing.totalSpan.inMicroseconds,
        now: now,
      )) {
        if (mounted && _qualityTier != _qualityCtrl.tier) {
          setState(() => _qualityTier = _qualityCtrl.tier);
        }
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bg = state != AppLifecycleState.resumed;
    if (bg == _appBackgrounded) return;
    _appBackgrounded = bg;
    if (bg) {
      _qualityCtrl.onBackgrounded();
    } else {
      _qualityCtrl.onResumed(DateTime.now());
    }
    if (mounted) _syncTickerState();
  }

  @override
  void didUpdateWidget(covariant AiNetherPortalProcessing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.qualityOverride != oldWidget.qualityOverride &&
        widget.qualityOverride != null) {
      _qualityTier = widget.qualityOverride!;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTickerState();
  }

  void _syncTickerState() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations || _appBackgrounded) {
      _ticker?.stop();
      if (disableAnimations && !_appBackgrounded) {
        _elapsedSec.value = 10.5;
        _reducedMotionTimer ??= Timer.periodic(
          const Duration(milliseconds: 2400),
          (_) {
            if (!mounted || _disposed || _appBackgrounded) return;
            _stageIndex.value =
                (_stageIndex.value + 1) % NetherPortalTimeline.stageCount;
          },
        );
      } else {
        if (disableAnimations) {
          _elapsedSec.value = 10.5;
        }
        _reducedMotionTimer?.cancel();
        _reducedMotionTimer = null;
      }
    } else {
      _reducedMotionTimer?.cancel();
      _reducedMotionTimer = null;
      if (!(_ticker?.isActive ?? false)) {
        _ticker?.start();
      }
    }
  }

  Future<ui.Image> _decodeRgbaTile(Uint8List rgba) {
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, 16, 16, ui.PixelFormat.rgba8888, c.complete);
    return c.future;
  }

  void _setPixel(Uint8List buf, int x, int y, int argb) {
    if (x < 0 || x >= 16 || y < 0 || y >= 16) return;
    final idx = (y * 16 + x) * 4;
    buf[idx] = (argb >> 16) & 0xFF;
    buf[idx + 1] = (argb >> 8) & 0xFF;
    buf[idx + 2] = argb & 0xFF;
    buf[idx + 3] = (argb >> 24) & 0xFF;
  }

  Future<void> _bakeBlockTextures() async {
    final obsList = <ui.Image>[];
    final cryList = <ui.Image>[];
    final glowList = <ui.Image>[];

    for (var idx = 0; idx < _order.length; idx++) {
      final seed = 11 + idx * 7;
      final obsBuf = Uint8List(16 * 16 * 4);
      final cryBuf = Uint8List(16 * 16 * 4);
      final glowBuf = Uint8List(16 * 16 * 4);

      for (var i = 0; i < 16; i++) {
        for (var j = 0; j < 16; j++) {
          final a =
              _hs(i >> 1, j >> 1, seed) * 0.55 +
              _hs(i, j, seed + 3) * 0.30 +
              _hs((i + 3) >> 2, (j + 1) >> 2, seed + 5) * 0.35;
          final palIdx = (((a - 0.2) * 5.5).floor()).clamp(0, 5);
          final col = _obPalette[palIdx];
          _setPixel(obsBuf, i, j, col);
          _setPixel(cryBuf, i, j, col);
        }
      }

      // Add glowing vertical crying-obsidian tears & flecks
      for (var n = 0; n < 10; n++) {
        final px = (_hs(n, 1, seed) * 16).floor();
        final py = (_hs(n, 2, seed) * 13).floor();
        final len = 1 + (_hs(n, 3, seed) * 3).floor();
        final hd = _hs(n, 4, seed) > 0.5 ? 3 : 2;
        for (var k = 0; k < len; k++) {
          _setPixel(cryBuf, px, py + k, _cryPalette[k == 0 ? hd : 1]);
          _setPixel(glowBuf, px, py + k, k == 0 ? 0xFFF0D0FF : 0xFFC084FC);
        }
      }
      for (var n = 0; n < 8; n++) {
        final px = (_hs(n, 6, seed) * 16).floor();
        final py = (_hs(n, 7, seed) * 16).floor();
        _setPixel(cryBuf, px, py, _cryPalette[(_hs(n, 8, seed) * 2).floor()]);
        if (n.isOdd) {
          _setPixel(glowBuf, px, py, 0xFFC084FC);
        }
      }

      obsList.add(await _decodeRgbaTile(obsBuf));
      cryList.add(await _decodeRgbaTile(cryBuf));
      glowList.add(await _decodeRgbaTile(glowBuf));
    }

    final bundle = _FrameTextures(
      obsidian: obsList,
      crying: cryList,
      glow: glowList,
    );
    if (_disposed) {
      bundle.dispose();
      return;
    }
    if (mounted) {
      setState(() => _textures = bundle);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    if (_timingsRegistered) {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
      _timingsRegistered = false;
    }
    _reducedMotionTimer?.cancel();
    _ticker?.dispose();
    _elapsedSec.dispose();
    _stageIndex.dispose();
    _textures?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final budget = NetherPortalTimeline.budgetForQuality(_qualityTier);
    final polar = _polarCache[_qualityTier]!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedWidth =
            constraints.hasBoundedWidth && constraints.maxWidth.isFinite;
        final hasBoundedHeight =
            constraints.hasBoundedHeight && constraints.maxHeight.isFinite;
        final availW = hasBoundedWidth ? constraints.maxWidth : 360.0;
        final availH = hasBoundedHeight ? constraints.maxHeight : 440.0;

        // Reserve ~110px for stage label, energy bar, and subtitle below portal.
        final maxW = math.min(340.0, availW - 24.0).clamp(180.0, 340.0);
        final maxPortalH = math.max(180.0, availH - 120.0);
        final portalHeight = math.min(maxW * 1.08, math.min(340.0, maxPortalH));
        final portalWidth = math.min(maxW, portalHeight / 1.08);

        return SizedBox(
          key: const Key('ai_voxel_processing_card'),
          width: availW,
          height: hasBoundedHeight ? availH : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      key: const Key('ai_portal_dotted_backdrop'),
                      painter: _PortalDottedBackdropPainter(
                        elapsed: _elapsedSec,
                        palette: p,
                        hs: _hs,
                        step: budget.dotStep,
                        animate: budget.animateDots && !disableAnimations,
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: portalWidth,
                        height: portalHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: p.isDark
                              ? Colors.transparent
                              : const Color(0xFF0A0512),
                        ),
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _NetherPortalPainter(
                              elapsed: _elapsedSec,
                              order: _order,
                              noiseGrid: _noiseGrid,
                              polar: polar,
                              dust: _dust,
                              textures: _textures,
                              hs: _hs,
                              budget: budget,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 26,
                        child: ValueListenableBuilder<int>(
                          valueListenable: _stageIndex,
                          builder: (context, idx, _) {
                            final stageText =
                                NetherPortalTimeline.stageTextForIndex(idx);
                            return AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              child: Text(
                                stageText,
                                key: ValueKey<String>(stageText),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Stepped glowing magenta-violet portal energy bar (isolated rebuilds)
                      SizedBox(
                        width: math.min(220.0, maxW * 0.65),
                        height: 5,
                        child: RepaintBoundary(
                          child: ValueListenableBuilder<double>(
                            valueListenable: _elapsedSec,
                            builder: (context, t, _) {
                              final barFraction =
                                  NetherPortalTimeline.progressBarFraction(
                                    t,
                                    reducedMotion: disableAnimations,
                                  );
                              return Stack(
                                clipBehavior: Clip.none,
                                alignment: Alignment.centerLeft,
                                children: [
                                  Container(
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: p.isDark
                                          ? const Color(0xFF1C1328)
                                          : const Color(0xFFDCD0EE),
                                    ),
                                  ),
                                  FractionallySizedBox(
                                    widthFactor: barFraction,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.centerRight,
                                      children: [
                                        Container(
                                          height: 3,
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [
                                                p.portalPurple,
                                                p.portalViolet,
                                                p.portalMagenta,
                                              ],
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: 6,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF3D0FF),
                                            boxShadow: [
                                              BoxShadow(
                                                color: p.portalMagenta,
                                                blurRadius: 8,
                                                spreadRadius: 1,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Generating shader settings with Piglix AI...',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Minimal ambient mini dotted texture behind the Nether Portal loader.
/// Repaints via [elapsed] inside an isolated [RepaintBoundary] without triggering
/// parent widget rebuilds, and falls back to static rendering on low quality.
class _PortalDottedBackdropPainter extends CustomPainter {
  final ValueListenable<double> elapsed;
  final NetherPalette palette;
  final double Function(int i, int j, int s) hs;
  final double step;
  final bool animate;

  _PortalDottedBackdropPainter({
    required this.elapsed,
    required this.palette,
    required this.hs,
    required this.step,
    required this.animate,
  }) : super(repaint: animate ? elapsed : null);

  final Paint _dotPaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w < step || h < step) return;

    final cols = (w / step).floor();
    final rows = (h / step).floor();
    if (cols <= 0 || rows <= 0) return;

    final t = animate ? elapsed.value : 10.5;
    final startX = (w - (cols - 1) * step) * 0.5;
    final startY = (h - (rows - 1) * step) * 0.5;
    final halfW = math.max(1.0, w * 0.5);
    final halfH = math.max(1.0, h * 0.5);

    final baseColor = palette.isDark
        ? const Color(0xFF9E7AC8)
        : palette.portalPurple;
    final accentColor = palette.isDark
        ? const Color(0xFFE8B5FF)
        : palette.portalMagenta;
    final maxAlpha = palette.isDark ? 0.24 : 0.18;

    for (var row = 0; row < rows; row++) {
      final py = startY + row * step;
      final ny = (py - halfH) / halfH;
      final edgeFadeY = (math.min(py, h - py) / 28.0).clamp(0.0, 1.0);
      if (edgeFadeY <= 0.01) continue;

      for (var col = 0; col < cols; col++) {
        final keep = hs(col, row, 17);
        if (keep <= 0.38) continue;

        final px = startX + col * step;
        final nx = (px - halfW) / halfW;
        final edgeFadeX = (math.min(px, w - px) / 22.0).clamp(0.0, 1.0);
        if (edgeFadeX <= 0.01) continue;

        final r = math.sqrt(nx * nx + ny * ny);
        final outerFade = 1.0 - ((r - 0.62) / 0.58).clamp(0.0, 1.0);
        if (outerFade <= 0.01) continue;

        final centerFade = r < 0.36 ? 0.32 + 0.68 * (r / 0.36) : 1.0;

        final period = 2.8 + hs(col, row, 23) * 3.8;
        final phase = hs(col, row, 29) * math.pi * 2;
        final raw = 0.5 + 0.5 * math.sin(t * (math.pi * 2 / period) + phase);
        final smooth = raw * raw * (3.0 - 2.0 * raw);
        final twinkle = 0.08 + 0.92 * (smooth * smooth);

        final alpha =
            (maxAlpha *
                    twinkle *
                    edgeFadeX *
                    edgeFadeY *
                    outerFade *
                    centerFade)
                .clamp(0.0, 1.0);
        if (alpha <= 0.008) continue;

        final isAccent = keep > 0.88;
        final dotSize = isAccent ? 2.2 : 1.5;
        _dotPaint.color = (isAccent ? accentColor : baseColor).withValues(
          alpha: alpha,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(px, py),
            width: dotSize,
            height: dotSize,
          ),
          _dotPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PortalDottedBackdropPainter old) =>
      old.step != step ||
      old.animate != animate ||
      old.palette.isDark != palette.isDark;
}

class _NetherPortalPainter extends CustomPainter {
  final ValueListenable<double> elapsed;
  final List<(int, int)> order;
  final Float32List noiseGrid;
  final _PolarGridCache polar;
  final List<_PortalDust> dust;
  final _FrameTextures? textures;
  final double Function(int i, int j, int s) hs;
  final PortalQualityBudget budget;

  _NetherPortalPainter({
    required this.elapsed,
    required this.order,
    required this.noiseGrid,
    required this.polar,
    required this.dust,
    required this.textures,
    required this.hs,
    required this.budget,
  }) : super(repaint: elapsed);

  static const List<Color> _pal2 = [
    Color(0xFF10031C),
    Color(0xFF1C0535),
    Color(0xFF2F0A5A),
    Color(0xFF4A1190),
    Color(0xFF6A1FB8),
    Color(0xFF9446DE),
  ];

  static const List<Color> _dustColors = [
    Color(0xFFD45BFA),
    Color(0xFFA64CE6),
    Color(0xFFE8B5FF),
  ];

  // Cached Paint & Shader instances to eliminate per-frame GPU/heap churn.
  final Paint _interiorPaint = Paint();
  final Paint _imgPaint = Paint()..filterQuality = FilterQuality.none;
  final Paint _fxPaint = Paint();
  final Paint _auraPaint = Paint();
  final Paint _topVignettePaint = Paint();
  final Paint _botVignettePaint = Paint();

  Size? _cachedSize;
  int _cachedAuraBucket = -1;
  Rect? _cachedTopVigRect;
  Rect? _cachedBotVigRect;

  double _ns(double x, double y) {
    final wx = ((x % 64.0) + 64.0) % 64.0;
    final wy = ((y % 64.0) + 64.0) % 64.0;
    final x0 = wx.floor();
    final y0 = wy.floor();
    final fx = wx - x0;
    final fy = wy - y0;
    final x1 = (x0 + 1) % 64;
    final y1 = (y0 + 1) % 64;
    final a = noiseGrid[y0 * 64 + x0];
    final b = noiseGrid[y0 * 64 + x1];
    final c = noiseGrid[y1 * 64 + x0];
    final d = noiseGrid[y1 * 64 + x1];
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = elapsed.value;
    final w = size.width;
    final h = size.height;
    final n = order.length;

    // Snap block size `s` to nearest multiple of 16px for crisp pixel blocks
    final rawStep =
        math.min(
          w / (NetherPortalTimeline.cols + 1.1),
          h / (NetherPortalTimeline.rows + 0.6),
        ) /
        16.0;
    final s = math.max(32.0, rawStep.floorToDouble() * 16.0);
    final ox = ((w - s * NetherPortalTimeline.cols) / 2).roundToDouble();
    final oy = ((h - s * NetherPortalTimeline.rows) / 2).roundToDouble();
    final cs = s / 16.0;

    final doneN =
        ((t - NetherPortalTimeline.frameStartSec) /
                NetherPortalTimeline.blockStaggerSec)
            .clamp(0.0, n.toDouble());
    final frac = doneN / n;
    final framePulse = NetherPortalTimeline.framePulse(t);
    final inten = 0.35 + 0.65 * frac + framePulse * 0.25;

    // 1. Ambient purple radial aura behind portal (cached shader by intensity bucket)
    final center = Offset(w / 2, h / 2);
    final auraRadius = s * 3.1;
    final auraBucket = (inten * 16).round();
    if (_cachedSize != size || _cachedAuraBucket != auraBucket) {
      _cachedSize = size;
      _cachedAuraBucket = auraBucket;
      _auraPaint.shader = ui.Gradient.radial(center, auraRadius, [
        Color.fromRGBO(110, 40, 170, (0.08 + 0.18 * inten).clamp(0.0, 0.36)),
        Colors.transparent,
      ]);
    }
    canvas.drawCircle(center, auraRadius, _auraPaint);

    // 2. Swirling portal interior (activates strictly after all 14 blocks lock)
    final ix = ox + s;
    final iy = oy + s;
    final iw = s * 2;
    final ih = s * 3;
    final rev = NetherPortalTimeline.portalActivation(t);

    _interiorPaint.color = const Color(0xFF08050C);
    canvas.drawRect(Rect.fromLTWH(ix, iy, iw, ih), _interiorPaint);

    if (rev > 0.01) {
      final nx = polar.nx;
      final ny = polar.ny;
      final pa = polar.pa;
      final pr = polar.pr;
      final cellW = iw / nx;
      final cellH = ih / ny;
      final tFrame = (t * 5).floor();

      for (var k = 0; k < nx * ny; k++) {
        final a = pa[k];
        final r = pr[k];
        final j = k ~/ nx;
        final i = k % nx;
        final wNoise = _ns(
          i * 0.25 + math.cos(a + r * 4 - t * 1.1) * 2.2,
          j * 0.20 - t * 0.7 + math.sin(2 * a + r * 3 - t * 0.9) * 2.2,
        );
        final sp = math.sin(2 * a + 6 * r - t * 1.8) * 0.5 + 0.5;
        final v = wNoise * 0.6 + sp * 0.4 + (inten - 0.7) * 0.4;
        var col = _pal2[((v - 0.2) * 6).floor().clamp(0, 5)];
        if (hs(i, j, tFrame) > 0.985) {
          col = const Color(0xFFF3D0FF);
        }
        _interiorPaint.color = col.withValues(alpha: rev);
        canvas.drawRect(
          Rect.fromLTWH(
            ix + i * cellW,
            iy + j * cellH,
            cellW + 0.6,
            cellH + 0.6,
          ),
          _interiorPaint,
        );
      }

      // Soft inner shadow vignette bordering top/bottom obsidian frame (cached shaders)
      final edge = cs * 4;
      final topRect = Rect.fromLTWH(ix, iy, iw, edge);
      if (_cachedTopVigRect != topRect) {
        _cachedTopVigRect = topRect;
        _topVignettePaint.shader = ui.Gradient.linear(
          topRect.topCenter,
          topRect.bottomCenter,
          [Colors.black.withValues(alpha: 0.78), Colors.transparent],
        );
      }
      canvas.drawRect(topRect, _topVignettePaint);

      final botRect = Rect.fromLTWH(ix, iy + ih - edge, iw, edge);
      if (_cachedBotVigRect != botRect) {
        _cachedBotVigRect = botRect;
        _botVignettePaint.shader = ui.Gradient.linear(
          botRect.bottomCenter,
          botRect.topCenter,
          [Colors.black.withValues(alpha: 0.78), Colors.transparent],
        );
      }
      canvas.drawRect(botRect, _botVignettePaint);
    }

    // 3. Obsidian & Crying Obsidian perimeter frame
    const srcTile = Rect.fromLTWH(0, 0, 16, 16);

    for (var k = 0; k < order.length; k++) {
      final (c, r) = order[k];
      final st =
          NetherPortalTimeline.frameStartSec +
          k * NetherPortalTimeline.blockStaggerSec;
      final since = t - st;
      final cf = NetherPortalTimeline.blockIgniteProgress(k, t);
      final bx = ox + c * s;
      final by = oy + r * s;
      final dst = Rect.fromLTWH(bx, by, s, s);

      if (textures != null) {
        _imgPaint.color = Colors.white;
        canvas.drawImageRect(textures!.obsidian[k], srcTile, dst, _imgPaint);

        if (cf > 0) {
          _imgPaint.color = Colors.white.withValues(alpha: cf);
          canvas.drawImageRect(textures!.crying[k], srcTile, dst, _imgPaint);

          final pulseAlpha =
              cf * (0.35 + 0.30 * math.sin(t * 2.4 + k * 1.7)) +
              framePulse * 0.35;
          _imgPaint.color = Colors.white.withValues(
            alpha: pulseAlpha.clamp(0.0, 1.0),
          );
          canvas.drawImageRect(textures!.glow[k], srcTile, dst, _imgPaint);
        }
      } else {
        _fxPaint.style = PaintingStyle.fill;
        _fxPaint.color = Color.lerp(
          const Color(0xFF181029),
          const Color(0xFF5B21B6),
          cf,
        )!;
        canvas.drawRect(dst, _fxPaint);
        _fxPaint
          ..color = Colors.black.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1;
        canvas.drawRect(dst, _fxPaint);
        _fxPaint.style = PaintingStyle.fill;
      }

      if (since > 0 && budget.blockHalos) {
        final glow =
            0.55 +
            0.12 * math.sin(t * 2 + k * 0.8) +
            math.max(0.0, 1 - since / 0.9) * 0.55 +
            framePulse * 0.45;
        final blockCenter = Offset(bx + s / 2, by + s / 2);
        _fxPaint.color = Color.fromRGBO(
          166,
          76,
          230,
          (0.09 * glow).clamp(0.0, 0.22),
        );
        canvas.drawCircle(blockCenter, s * 0.85, _fxPaint);
      }

      // Flash & radial pixel spark burst when obsidian turns crying
      if (since > 0 && since < 0.30) {
        _fxPaint.color = Color.fromRGBO(
          232,
          181,
          255,
          0.55 * (1 - since / 0.30),
        );
        canvas.drawRect(dst, _fxPaint);
      }
      if (since > 0 && since < 0.85 && budget.blockHalos) {
        for (var q = 0; q < 5; q++) {
          final ang = hs(k, q, 3) * math.pi * 2;
          final d = since * s * (0.6 + hs(k, q, 4));
          final px = ((bx + s / 2 + math.cos(ang) * d) / cs).round() * cs;
          final py = ((by + s / 2 + math.sin(ang) * d) / cs).round() * cs;
          _fxPaint.color = const Color(
            0xFFD45BFA,
          ).withValues(alpha: (1 - since / 0.85).clamp(0.0, 1.0));
          canvas.drawRect(Rect.fromLTWH(px, py, cs * 1.5, cs * 1.5), _fxPaint);
        }
      }
    }

    // 4. Slow dripping purple crying-obsidian tears
    for (var k = 0; k < order.length; k++) {
      if (NetherPortalTimeline.blockIgniteProgress(k, t) < 1.0) continue;
      final (c, r) = order[k];
      final period = 2.4 + hs(k, 9, 1) * 1.6;
      final u = ((t + hs(k, 8, 1) * 4) / period) % 1.0;
      final dx = ox + c * s + ((hs(k, 10, 1) * 12).floor() + 2) * cs;
      final dy = oy + r * s + s * 0.7 + u * s * 0.9;
      final alpha = math.min(1.0, u * 8) * (1 - u);
      _fxPaint.color = const Color(0xFF7B2CBB).withValues(alpha: alpha);
      canvas.drawRect(Rect.fromLTWH(dx, dy - cs, cs, cs), _fxPaint);
      _fxPaint.color = const Color(0xFFD45BFA).withValues(alpha: alpha);
      canvas.drawRect(Rect.fromLTWH(dx, dy, cs, cs * 1.5), _fxPaint);
    }

    // 5. Drifting magenta/violet portal dust particles (gated by quality budget)
    if (rev > 0.01) {
      final activeDustCount = math.min(
        budget.maxDust,
        (budget.maxDust * rev).ceil(),
      );
      for (var nIdx = 0; nIdx < activeDustCount; nIdx++) {
        final d = dust[nIdx];
        final u = (t / d.period + d.phase) % 1.0;
        final px = ix + d.sx * s * 2 + d.vx * s * 1.2 * u;
        final py = iy + d.sy * s * 3 - d.vy * s * 1.1 * u;
        final alpha = (math.sin(math.pi * u) * 0.9 * rev).clamp(0.0, 1.0);
        _fxPaint.color = _dustColors[d.colorIndex].withValues(alpha: alpha);
        final sz = cs * (d.big ? 2.0 : 1.2);
        canvas.drawRect(
          Rect.fromLTWH((px / cs).round() * cs, (py / cs).round() * cs, sz, sz),
          _fxPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NetherPortalPainter old) =>
      old.textures != textures || old.polar != polar || old.budget != budget;
}

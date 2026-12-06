// piglix_scenes.dart
// Pixel-art animated scene engine for Piglix Shader Builder previews.
// Faithfully implements the 160x80 PiglixScenes specification on Flutter Canvas
// with static ui.Picture layer caching, zero-rebuild ValueNotifier animation ticks,
// and automatic static fallback for Reduce Motion and Widget tests.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'preview_motion_controller.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PUBLIC SCENE SPECIFICATION
// ─────────────────────────────────────────────────────────────────────────────

enum PiglixSceneKind {
  sunlight,
  cave,
  blocklights,
  airfog,
  weather,
  underwater,
  water,
  color,
  biomes,
  surface,
}

@immutable
class PiglixSceneSpec {
  final PiglixSceneKind kind;

  // Light tab
  final int sunPhase; // 0=Noon, 1=Evening, 2=Morning, 3=Night
  final double sunBrightness;
  final Color? sunTint;
  final double caveIlluminance;
  final Color? caveTint;
  final int activeLightGroupIndex; // 0..6
  final Color? activeLightColor;
  final bool activeLightIsPoint;

  // Fog tab
  final Color fogColor;
  final double fogVeilBoost;

  // Water tab
  final String waterType; // 'tropical' | 'ocean' | 'deep' | 'river' | 'swamp'
  final double waterClarity;
  final double waterWaveHeight;
  final bool wavesEnabled;
  final bool causticsEnabled;

  // Color tab
  final String mood; // 'dynamic' | 'vibrant' | 'savanna' | 'frost' | 'moody'
  final double kelvin;
  final double saturation;
  final double contrastMul;
  final double gainMul;

  // Biomes tab
  final String?
  biomeFocus; // null | 'snowy' | 'plains' | 'desert' | 'jungle' | 'ocean'
  final String precipitationType;
  final double precipitationDensity;

  // Surface tab
  final double shininess;
  final double metalness;
  final double emissive;
  final double subsurface;

  const PiglixSceneSpec._({
    required this.kind,
    this.sunPhase = 0,
    this.sunBrightness = 1.0,
    this.sunTint,
    this.caveIlluminance = 0.25,
    this.caveTint,
    this.activeLightGroupIndex = 1,
    this.activeLightColor,
    this.activeLightIsPoint = true,
    this.fogColor = const Color(0xFFD0E4FA),
    this.fogVeilBoost = 0.0,
    this.waterType = 'tropical',
    this.waterClarity = 0.85,
    this.waterWaveHeight = 0.5,
    this.wavesEnabled = true,
    this.causticsEnabled = true,
    this.mood = 'dynamic',
    this.kelvin = 6500.0,
    this.saturation = 1.0,
    this.contrastMul = 1.0,
    this.gainMul = 1.0,
    this.biomeFocus,
    this.precipitationType = 'none',
    this.precipitationDensity = 0.0,
    this.shininess = 0.0,
    this.metalness = 0.0,
    this.emissive = 0.0,
    this.subsurface = 0.0,
  });

  const PiglixSceneSpec.sunlight({
    int sunPhase = 0,
    double sunBrightness = 1.0,
    Color? sunTint,
  }) : this._(
         kind: PiglixSceneKind.sunlight,
         sunPhase: sunPhase,
         sunBrightness: sunBrightness,
         sunTint: sunTint,
       );

  const PiglixSceneSpec.cave({double caveIlluminance = 0.25, Color? caveTint})
    : this._(
        kind: PiglixSceneKind.cave,
        caveIlluminance: caveIlluminance,
        caveTint: caveTint,
      );

  const PiglixSceneSpec.blocklights({
    int activeLightGroupIndex = 1,
    Color? activeLightColor,
    bool activeLightIsPoint = true,
  }) : this._(
         kind: PiglixSceneKind.blocklights,
         activeLightGroupIndex: activeLightGroupIndex,
         activeLightColor: activeLightColor,
         activeLightIsPoint: activeLightIsPoint,
       );

  const PiglixSceneSpec.airfog({
    Color fogColor = const Color(0xFFD0E4FA),
    double fogVeilBoost = 0.0,
  }) : this._(
         kind: PiglixSceneKind.airfog,
         fogColor: fogColor,
         fogVeilBoost: fogVeilBoost,
       );

  const PiglixSceneSpec.weather({
    Color fogColor = const Color(0xFF6B7785),
    double fogVeilBoost = 0.0,
  }) : this._(
         kind: PiglixSceneKind.weather,
         fogColor: fogColor,
         fogVeilBoost: fogVeilBoost,
       );

  const PiglixSceneSpec.underwater({
    Color fogColor = const Color(0xFF2A78C2),
    double fogVeilBoost = 0.0,
  }) : this._(
         kind: PiglixSceneKind.underwater,
         fogColor: fogColor,
         fogVeilBoost: fogVeilBoost,
       );

  const PiglixSceneSpec.water({
    String type = 'tropical',
    double clarity = 0.85,
    double waveHeight = 0.5,
    bool wavesEnabled = true,
    bool causticsEnabled = true,
  }) : this._(
         kind: PiglixSceneKind.water,
         waterType: type,
         waterClarity: clarity,
         waterWaveHeight: waveHeight,
         wavesEnabled: wavesEnabled,
         causticsEnabled: causticsEnabled,
       );

  const PiglixSceneSpec.color({
    String mood = 'dynamic',
    double kelvin = 6500.0,
    double saturation = 1.0,
    double contrastMul = 1.0,
    double gainMul = 1.0,
  }) : this._(
         kind: PiglixSceneKind.color,
         mood: mood,
         kelvin: kelvin,
         saturation: saturation,
         contrastMul: contrastMul,
         gainMul: gainMul,
       );

  const PiglixSceneSpec.biomes({
    String? focus,
    String precipitationType = 'none',
    double precipitationDensity = 0.0,
  }) : this._(
         kind: PiglixSceneKind.biomes,
         biomeFocus: focus,
         precipitationType: precipitationType,
         precipitationDensity: precipitationDensity,
       );

  const PiglixSceneSpec.surface({
    double shininess = 0.0,
    double metalness = 0.0,
    double emissive = 0.0,
    double subsurface = 0.0,
  }) : this._(
         kind: PiglixSceneKind.surface,
         shininess: shininess,
         metalness: metalness,
         emissive: emissive,
         subsurface: subsurface,
       );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PiglixSceneSpec &&
          kind == other.kind &&
          sunPhase == other.sunPhase &&
          sunBrightness == other.sunBrightness &&
          sunTint == other.sunTint &&
          caveIlluminance == other.caveIlluminance &&
          caveTint == other.caveTint &&
          activeLightGroupIndex == other.activeLightGroupIndex &&
          activeLightColor == other.activeLightColor &&
          activeLightIsPoint == other.activeLightIsPoint &&
          fogColor == other.fogColor &&
          fogVeilBoost == other.fogVeilBoost &&
          waterType == other.waterType &&
          waterClarity == other.waterClarity &&
          waterWaveHeight == other.waterWaveHeight &&
          wavesEnabled == other.wavesEnabled &&
          causticsEnabled == other.causticsEnabled &&
          mood == other.mood &&
          kelvin == other.kelvin &&
          saturation == other.saturation &&
          contrastMul == other.contrastMul &&
          gainMul == other.gainMul &&
          biomeFocus == other.biomeFocus &&
          precipitationType == other.precipitationType &&
          precipitationDensity == other.precipitationDensity &&
          shininess == other.shininess &&
          metalness == other.metalness &&
          emissive == other.emissive &&
          subsurface == other.subsurface;

  @override
  int get hashCode => Object.hashAll([
    kind,
    sunPhase,
    sunBrightness,
    sunTint,
    caveIlluminance,
    caveTint,
    activeLightGroupIndex,
    activeLightColor,
    activeLightIsPoint,
    fogColor,
    fogVeilBoost,
    waterType,
    waterClarity,
    waterWaveHeight,
    wavesEnabled,
    causticsEnabled,
    mood,
    kelvin,
    saturation,
    contrastMul,
    gainMul,
    biomeFocus,
    precipitationType,
    precipitationDensity,
    shininess,
    metalness,
    emissive,
    subsurface,
  ]);
}

// ─────────────────────────────────────────────────────────────────────────────
// PUBLIC WIDGET: PiglixSceneView
// ─────────────────────────────────────────────────────────────────────────────

/// Renders an animated (or static) 160x80 pixel-art scene with cached static
/// ui.Picture layers and a single zero-rebuild `ValueNotifier<double>` Ticker.
class PiglixSceneView extends StatefulWidget {
  final PiglixSceneSpec spec;
  final bool animate;

  /// Test-only counter tracking how many times [_compileScene] runs.
  @visibleForTesting
  static int debugCompileCount = 0;

  const PiglixSceneView({super.key, required this.spec, this.animate = true});

  @override
  State<PiglixSceneView> createState() => _PiglixSceneViewState();
}

class _PiglixSceneViewState extends State<PiglixSceneView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const Duration _compileThrottle = Duration(milliseconds: 70);

  final ValueNotifier<double> _elapsedSec = ValueNotifier<double>(0.0);
  Ticker? _ticker;
  _CompiledScene? _compiled;
  PiglixSceneSpec? _compiledSpec;
  PiglixSceneSpec? _pendingSpec;
  Timer? _recompileTimer;
  Timer? _cooldownTimer;
  bool _isAppActive = true;
  PreviewMotionController? _motionController;
  bool _wasDragging = false;
  int? _tabIndex;
  int _lastTickMs = -1000;
  int _accumulatedActiveUs = 0;
  int _lastRawElapsedUs = 0;

  bool get _isWidgetTest => WidgetsBinding.instance.runtimeType
      .toString()
      .contains('TestWidgetsFlutterBinding');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _applyCompileNow(widget.spec, notifyBuild: false);
  }

  void _applyCompileNow(PiglixSceneSpec spec, {required bool notifyBuild}) {
    PiglixSceneView.debugCompileCount++;
    final nextCompiled = _compileScene(spec);
    final oldCompiled = _compiled;
    _compiled = nextCompiled;
    _compiledSpec = spec;
    _pendingSpec = null;
    oldCompiled?.dispose();
    if (notifyBuild && mounted) {
      setState(() {});
    }
  }

  void _flushPendingCompile() {
    _recompileTimer?.cancel();
    _recompileTimer = null;
    final pending = _pendingSpec;
    if (!mounted || pending == null) return;
    _pendingSpec = null;
    if (pending == _compiledSpec) return;
    _applyCompileNow(pending, notifyBuild: true);
    _startCooldown();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer(_compileThrottle, () {
      if (mounted &&
          _pendingSpec != null &&
          _motionController?.isDragging != true) {
        _flushPendingCompile();
      }
    });
  }

  void _scheduleSpecUpdate(PiglixSceneSpec nextSpec) {
    if (nextSpec == _compiledSpec && _pendingSpec == null) return;
    if (nextSpec == _compiledSpec && _pendingSpec != null) {
      _pendingSpec = null;
      _recompileTimer?.cancel();
      _recompileTimer = null;
      return;
    }

    _pendingSpec = nextSpec;
    final isDragging = _motionController?.isDragging ?? false;
    final inThrottleWindow =
        isDragging ||
        (_cooldownTimer?.isActive ?? false) ||
        (_recompileTimer?.isActive ?? false);

    if (!inThrottleWindow) {
      _applyCompileNow(nextSpec, notifyBuild: true);
      _startCooldown();
      return;
    }

    if (_recompileTimer?.isActive != true) {
      _recompileTimer = Timer(_compileThrottle, _flushPendingCompile);
    }
  }

  void _onMotionChanged() {
    final isDragging = _motionController?.isDragging ?? false;
    if (_wasDragging && !isDragging && _pendingSpec != null) {
      _flushPendingCompile();
    }
    _wasDragging = isDragging;
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active != _isAppActive) {
      _isAppActive = active;
      if (mounted) _syncTicker();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = PreviewMotionScope.read(context);
    if (!identical(nextController, _motionController)) {
      _motionController?.removeListener(_onMotionChanged);
      _motionController = nextController;
      _wasDragging = _motionController?.isDragging ?? false;
      _motionController?.addListener(_onMotionChanged);
    }
    _tabIndex = PreviewMotionTabScope.readTabIndex(context);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant PiglixSceneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec != widget.spec) {
      _scheduleSpecUpdate(widget.spec);
    }
    if (oldWidget.animate != widget.animate) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (!mounted) return;
    final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final mc = _motionController;
    final allowInTests = mc?.allowInTests ?? false;
    final controllerAllows = mc?.shouldAnimateForTab(_tabIndex) ?? true;
    final shouldRun =
        widget.animate &&
        _isAppActive &&
        !disableAnim &&
        controllerAllows &&
        (allowInTests || !_isWidgetTest);

    if (shouldRun) {
      _ticker ??= createTicker((elapsed) {
        final rawUs = elapsed.inMicroseconds;
        final deltaUs = rawUs >= _lastRawElapsedUs
            ? rawUs - _lastRawElapsedUs
            : 0;
        _lastRawElapsedUs = rawUs;
        _accumulatedActiveUs += deltaUs;
        final minMs = _motionController?.minFrameIntervalMs ?? 0;
        final nowMs = _accumulatedActiveUs ~/ 1000;
        if (minMs > 0 && nowMs - _lastTickMs < minMs) {
          return;
        }
        _lastTickMs = nowMs;
        _elapsedSec.value = _accumulatedActiveUs / 1000000.0;
      });
      if (!_ticker!.isActive) {
        _lastRawElapsedUs = 0;
        _ticker!.start();
      }
    } else {
      _ticker?.stop();
      if (!widget.animate || disableAnim) {
        _elapsedSec.value = 0.0;
      }
    }
  }

  @override
  void dispose() {
    _motionController?.removeListener(_onMotionChanged);
    _recompileTimer?.cancel();
    _cooldownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.dispose();
    _elapsedSec.dispose();
    _compiled?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _PiglixScenePainter(
          compiled: _compiled!,
          elapsedSec: _elapsedSec,
        ),
        isComplex: true,
        willChange: widget.animate && !_isWidgetTest,
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _PiglixScenePainter extends CustomPainter {
  final _CompiledScene compiled;
  final ValueListenable<double> elapsedSec;

  _PiglixScenePainter({required this.compiled, required this.elapsedSec})
    : super(repaint: elapsedSec);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final scale = math.max(size.width / _sceneW, size.height / _sceneH);
    final dx = (size.width - _sceneW * scale) * 0.5;
    final dy = (size.height - _sceneH * scale) * 0.5;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    compiled.paint(canvas, elapsedSec.value);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PiglixScenePainter oldDelegate) =>
      !identical(oldDelegate.compiled, compiled);
}

// ─────────────────────────────────────────────────────────────────────────────
// GRID, PRNG, COLOR & CSS ANIMATION MATH
// ─────────────────────────────────────────────────────────────────────────────

const double _sceneW = 160.0;
const double _sceneH = 80.0;

class _Rng {
  int _s;
  _Rng(this._s);
  double next() {
    _s = (_s * 16807) % 2147483647;
    return _s / 2147483647.0;
  }

  int nextInt(int max) => (next() * max).floor();
}

Color _mix(Color a, Color b, double t) {
  final ar = (a.r * 255.0).round();
  final ag = (a.g * 255.0).round();
  final ab = (a.b * 255.0).round();
  final br = (b.r * 255.0).round();
  final bg = (b.g * 255.0).round();
  final bb = (b.b * 255.0).round();
  return Color.fromARGB(
    255,
    (ar + (br - ar) * t).round().clamp(0, 255),
    (ag + (bg - ag) * t).round().clamp(0, 255),
    (ab + (bb - ab) * t).round().clamp(0, 255),
  );
}

double _phase(
  double t,
  double dur, {
  double delay = 0.0,
  bool alternate = false,
  bool alternateReverse = false,
  bool reverse = false,
}) {
  final u = t - delay;
  final cycle = (u / dur).floor();
  final raw = (u - cycle * dur) / dur;
  if (alternate) return cycle.isEven ? raw : 1.0 - raw;
  if (alternateReverse) return cycle.isEven ? 1.0 - raw : raw;
  if (reverse) return 1.0 - raw;
  return raw;
}

double _driftX(double t, double dur, double amp, {bool reverse = false}) {
  final p = _phase(t, dur, alternate: !reverse, alternateReverse: reverse);
  final e = Curves.easeInOut.transform(p);
  return -amp + 2.0 * amp * e;
}

double _pulseOp(
  double t, {
  double dur = 3.0,
  double minOp = 0.55,
  double maxOp = 1.0,
}) {
  final p = _phase(t, dur);
  final q = p <= 0.5
      ? Curves.easeInOut.transform(p * 2.0)
      : Curves.easeInOut.transform((1.0 - p) * 2.0);
  return minOp + (maxOp - minOp) * q;
}

double _flickOp(double t, {double delay = 0.0}) {
  final p = _phase(t, 1.4, delay: delay);
  if (p < 0.20) return 1.0;
  if (p < 0.35) return 0.82;
  if (p < 0.55) return 0.95;
  if (p < 0.70) return 0.78;
  if (p < 0.85) return 1.0;
  return 0.88;
}

double _shimOp(double t, {double delay = 0.0, double low = 0.35}) {
  final p = _phase(t, 2.0, delay: delay);
  return p < 0.5 ? 1.0 : low;
}

double _ctwOp(double t, {double delay = 0.0}) {
  final p = _phase(t, 2.6, delay: delay);
  return p < 0.5 ? 1.0 : 0.25;
}

// ─────────────────────────────────────────────────────────────────────────────
// DRAWING PRIMITIVES (with single reused crisp Paint)
// ─────────────────────────────────────────────────────────────────────────────

Paint _crispPaint() => Paint()..isAntiAlias = false;

void _rect(
  Canvas c,
  Paint p,
  double x,
  double y,
  double w,
  double h,
  Color col, [
  double op = 1.0,
]) {
  p.color = op >= 1.0
      ? col
      : col.withValues(alpha: (col.a * op).clamp(0.0, 1.0));
  c.drawRect(Rect.fromLTWH(x, y, w, h), p);
}

void _circle(
  Canvas c,
  Paint p,
  double cx,
  double cy,
  double r,
  Color col,
  double op,
) {
  p.color = col.withValues(alpha: op.clamp(0.0, 1.0));
  c.drawCircle(Offset(cx, cy), r, p);
}

void _bands(Canvas c, Paint p, List<(Color, double, double)> list) {
  for (final (col, y, h) in list) {
    _rect(c, p, 0, y, _sceneW, h, col);
  }
}

void _cloud(
  Canvas c,
  Paint p,
  double x,
  double y,
  double w, {
  Color top = const Color(0xFFFFFFFF),
  Color under = const Color(0xFFD3E6F6),
}) {
  _rect(c, p, x + 3, y, w - 8, 2, top);
  _rect(c, p, x, y + 2, w, 3, top);
  _rect(c, p, x + 1, y + 5, w - 3, 1, under);
}

void _sprite(
  Canvas c,
  Paint p,
  double x,
  double y,
  List<String> rows,
  Map<String, Color> pal, {
  double sc = 1.0,
}) {
  for (int j = 0; j < rows.length; j++) {
    final row = rows[j];
    int i = 0;
    while (i < row.length) {
      final ch = row[i];
      if (ch == '.') {
        i++;
        continue;
      }
      int k = i;
      while (k < row.length && row[k] == ch) {
        k++;
      }
      final col = pal[ch];
      if (col != null) {
        _rect(c, p, (x + i) * sc, (y + j) * sc, (k - i) * sc, sc, col);
      }
      i = k;
    }
  }
}

class _ColPal {
  final Color t, tl, b, s1, s2;
  const _ColPal(this.t, this.tl, this.b, this.s1, this.s2);
}

const _grassPal = _ColPal(
  Color(0xFF5FB548),
  Color(0xFF79CC5A),
  Color(0xFF8A5A2E),
  Color(0xFF6F4523),
  Color(0xFFA26C3B),
);

const _sandPal = _ColPal(
  Color(0xFFE3D59D),
  Color(0xFFF2E8BE),
  Color(0xFFD9C98F),
  Color(0xFFC2AF74),
  Color(0xFFE8DBA6),
);

const _swampPal = _ColPal(
  Color(0xFF6A8A3A),
  Color(0xFF7E9C48),
  Color(0xFF5C452E),
  Color(0xFF4A3726),
  Color(0xFF6E5638),
);

void _colBlock(
  Canvas c,
  Paint p,
  double x,
  double top,
  double w,
  _ColPal pal,
  _Rng r,
) {
  _rect(c, p, x, top, w, _sceneH - top, pal.b);
  final count = (w * (_sceneH - top) / 14.0).floor();
  for (int i = 0; i < count; i++) {
    final sx = x + r.nextInt(math.max(1, (w - 1).floor()));
    final sy = top + 3 + r.nextInt(math.max(1, (_sceneH - top - 3).floor()));
    _rect(c, p, sx, sy, 2, 1, r.next() < 0.5 ? pal.s1 : pal.s2);
  }
  _rect(c, p, x, top, w, 3, pal.t);
  _rect(c, p, x, top, w, 1, pal.tl);
}

void _landF(
  Canvas c,
  Paint p,
  double x,
  double top,
  double w,
  double f,
  Color fog,
  _Rng r,
) {
  Color k(Color col) => _mix(col, fog, f);
  _rect(c, p, x, top, w, _sceneH - top, k(const Color(0xFF8A5A2E)));
  final count = (w * (_sceneH - top) / 14.0).floor();
  for (int i = 0; i < count; i++) {
    final sx = x + r.nextInt(math.max(1, (w - 1).floor()));
    final sy = top + 3 + r.nextInt(math.max(1, (_sceneH - top - 3).floor()));
    _rect(
      c,
      p,
      sx,
      sy,
      2,
      1,
      k(r.next() < 0.5 ? const Color(0xFF6F4523) : const Color(0xFFA26C3B)),
    );
  }
  _rect(c, p, x, top, w, 3, k(const Color(0xFF5FB548)));
  _rect(c, p, x, top, w, 1, k(const Color(0xFF79CC5A)));
  for (int i = x.round(); i < (x + w).round(); i += 3) {
    if (r.next() < 0.6) {
      _rect(
        c,
        p,
        i.toDouble(),
        top + 3,
        1,
        1 + r.nextInt(2).toDouble(),
        k(const Color(0xFF4E9A3A)),
      );
    }
  }
}

void _oak(
  Canvas c,
  Paint p,
  double x,
  double g, {
  Color l = const Color(0xFF4E9F2E),
  Color d = const Color(0xFF3A7B21),
  Color hl = const Color(0xFF74C94C),
  Color t = const Color(0xFF6E4B2A),
}) {
  _rect(c, p, x, g - 12, 3, 12, t);
  _rect(c, p, x, g - 12, 1, 12, const Color(0xFF4F361E));
  _rect(c, p, x - 8, g - 22, 19, 10, l);
  _rect(c, p, x - 6, g - 25, 15, 3, l);
  _rect(c, p, x - 8, g - 14, 19, 2, d);
  _rect(c, p, x - 8, g - 22, 3, 10, d);
  _rect(c, p, x + 4, g - 25, 5, 2, hl);
  _rect(c, p, x + 7, g - 22, 4, 4, hl);
}

void _spruce(
  Canvas c,
  Paint p,
  double x,
  double g,
  double z, {
  Color fog = const Color(0xFF000000),
  double f = 0.0,
  bool snow = false,
}) {
  Color k(Color col) => _mix(col, fog, f);
  _rect(c, p, x - z, g - 3 * z, 2 * z, 3 * z, k(const Color(0xFF5A3E24)));
  double y = g - 3 * z;
  const tiers = [
    (7.0, 2.0),
    (5.0, 2.0),
    (6.0, 2.0),
    (4.0, 2.0),
    (3.0, 2.0),
    (1.0, 2.0),
  ];
  for (final (w, h) in tiers) {
    y -= h * z;
    _rect(c, p, x - w * z, y, 2 * w * z, h * z, k(const Color(0xFF2F6B3A)));
    _rect(
      c,
      p,
      x - w * z,
      y + (h - 1) * z,
      2 * w * z,
      z,
      k(const Color(0xFF22512B)),
    );
    _rect(c, p, x - w * z, y, z, (h - 1) * z, k(const Color(0xFF3F8547)));
    if (snow) {
      _rect(c, p, x - w * z, y, 2 * w * z, z, const Color(0xFFF4F8FC));
    }
  }
}

void _flower(Canvas c, Paint p, double x, double g, Color col, Color center) {
  _rect(c, p, x, g - 3, 1, 3, const Color(0xFF3F8A2A));
  _rect(c, p, x - 1, g - 5, 3, 2, col);
  _rect(c, p, x, g - 5, 1, 1, center);
}

void _seagrass(
  Canvas c,
  Paint p,
  double x,
  double b, [
  Color col = const Color(0xFF5FA83A),
]) {
  _rect(c, p, x, b - 3, 1, 3, col);
  _rect(c, p, x + 2, b - 2, 1, 2, col);
  _rect(c, p, x - 2, b - 2, 1, 2, col);
}

void _drawKelp(
  Canvas c,
  Paint p,
  double x,
  double b,
  int h,
  double delay,
  double t,
) {
  final phase = _phase(t, 3.5, delay: delay, alternate: true);
  final deg = -4.0 + 8.0 * Curves.easeInOut.transform(phase);
  final skewX = math.tan(deg * math.pi / 180.0);
  c.save();
  c.translate(x + 1.5, b);
  c.skew(skewX, 0);
  c.translate(-(x + 1.5), -b);
  for (int y = (b - h).round(); y < b.round(); y++) {
    _rect(
      c,
      p,
      x + ((y >> 2) % 2),
      y.toDouble(),
      2,
      1,
      const Color(0xFF4E8C2C),
    );
  }
  for (int y = (b - h + 2).round(); y < (b - 2).round(); y += 5) {
    _rect(
      c,
      p,
      x + (((y >> 2) % 2 != 0) ? -2 : 3),
      y.toDouble(),
      2,
      2,
      const Color(0xFF6BAE3A),
    );
  }
  _rect(c, p, x, b - h - 1, 2, 1, const Color(0xFF7CC24A));
  c.restore();
}

void _coral(Canvas c, Paint p, double x, double b, Color a, Color col) {
  _rect(c, p, x + 2, b - 6, 1, 6, a);
  _rect(c, p, x, b - 5, 1, 3, a);
  _rect(c, p, x + 4, b - 4, 1, 3, a);
  _rect(c, p, x + 1, b - 3, 1, 1, a);
  _rect(c, p, x + 3, b - 2, 1, 1, a);
  _rect(c, p, x + 2, b - 7, 1, 1, col);
  _rect(c, p, x, b - 6, 1, 1, col);
  _rect(c, p, x + 4, b - 5, 1, 1, col);
}

const _mtn = [
  (0.0, 34.0, 20.0),
  (16.0, 28.0, 14.0),
  (28.0, 24.0, 16.0),
  (44.0, 30.0, 12.0),
  (56.0, 20.0, 18.0),
  (74.0, 26.0, 14.0),
  (88.0, 22.0, 16.0),
  (104.0, 30.0, 12.0),
  (116.0, 24.0, 18.0),
  (134.0, 30.0, 14.0),
  (148.0, 34.0, 12.0),
];

const _fishTropical = ['o.owo..', 'oowowok', 'oowowoo', 'o.owo..'];
const _fishCod = ['c.ccc..', 'ccdcccck', 'ccdcccc', 'c.ccc..'];
const _fishSalmon = ['s.sss..', 'ssdssssk', 'ssdssss', 's.sss..'];

ui.Picture _recordPicture(void Function(Canvas c, Paint p) draw) {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, _sceneW, _sceneH));
  draw(canvas, _crispPaint());
  return rec.endRecording();
}

// ─────────────────────────────────────────────────────────────────────────────
// COMPILED SCENES (Cached Static Pictures + Lightweight Frame Paint)
// ─────────────────────────────────────────────────────────────────────────────

abstract class _CompiledScene {
  void paint(Canvas canvas, double t);
  void dispose();
}

_CompiledScene _compileScene(PiglixSceneSpec spec) {
  switch (spec.kind) {
    case PiglixSceneKind.sunlight:
      return _SunlightCompiled(spec);
    case PiglixSceneKind.cave:
      return _CaveCompiled(spec);
    case PiglixSceneKind.blocklights:
      return _BlockLightsCompiled(spec);
    case PiglixSceneKind.airfog:
      return _AirFogCompiled(spec);
    case PiglixSceneKind.weather:
      return _WeatherCompiled(spec);
    case PiglixSceneKind.underwater:
      return _UnderwaterCompiled(spec);
    case PiglixSceneKind.water:
      return _WaterCompiled(spec);
    case PiglixSceneKind.color:
      return _ColorCompiled(spec);
    case PiglixSceneKind.biomes:
      return _BiomesCompiled(spec);
    case PiglixSceneKind.surface:
      return _SurfaceCompiled(spec);
  }
}

// ── 1. SUNLIGHT ──────────────────────────────────────────────────────────────

class _SunlightCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _skyAndSun;
  late final ui.Picture _foreground;
  late final bool _isNight;
  late final double _sunX;
  late final double _sunY;
  late final Color _glowCol;
  late final Color _rustleCol;

  _SunlightCompiled(this.spec) {
    _isNight = spec.sunPhase == 3;
    final bright = spec.sunBrightness.clamp(0.1, 2.0);
    final isEvening = spec.sunPhase == 1;
    final isMorning = spec.sunPhase == 2;
    final tint = spec.sunTint;

    _sunX = isMorning ? 26.0 : (isEvening ? 124.0 : 106.0);
    _sunY = (isMorning || isEvening) ? 28.0 : 8.0;

    final skyCols = switch (spec.sunPhase) {
      1 => [
        const Color(0xFF4C2B73),
        const Color(0xFF7B3E8C),
        const Color(0xFFB35776),
        const Color(0xFFE07A5F),
        const Color(0xFFF4A261),
        const Color(0xFFF6BD78),
      ],
      2 => [
        const Color(0xFF3E4A89),
        const Color(0xFF635F9E),
        const Color(0xFF966E9C),
        const Color(0xFFC88782),
        const Color(0xFFF0AD70),
        const Color(0xFFFAD28E),
      ],
      3 => [
        const Color(0xFF0A0F22),
        const Color(0xFF101832),
        const Color(0xFF172242),
        const Color(0xFF1E2D52),
        const Color(0xFF253762),
        const Color(0xFF2C4070),
      ],
      _ => [
        const Color(0xFF3D8BE0),
        const Color(0xFF4E99E5),
        const Color(0xFF63A8EA),
        const Color(0xFF7DB9EE),
        const Color(0xFF9ACBF2),
        const Color(0xFFB9DDF6),
      ],
    };

    Color sunOuter = const Color(0xFFFFE98A);
    Color sunMid = const Color(0xFFFFF3B5);
    Color sunCore = const Color(0xFFFFFBE6);
    _glowCol = _isNight
        ? const Color(0xFFC9D4F0)
        : (tint != null
              ? _mix(const Color(0xFFFFF4C4), tint, 0.35)
              : const Color(0xFFFFF4C4));

    if (_isNight) {
      sunOuter = const Color(0xFFE8ECF5);
      sunMid = const Color(0xFFE8ECF5);
      sunCore = const Color(0xFFF6F8FC);
    } else if (tint != null && spec.sunPhase != 0) {
      sunOuter = _mix(sunOuter, tint, 0.45);
      sunMid = _mix(sunMid, tint, 0.25);
    }

    _rustleCol = _isNight ? const Color(0xFF3E7835) : const Color(0xFF74C94C);

    _skyAndSun = _recordPicture((c, p) {
      _rect(c, p, 0, 0, _sceneW, _sceneH, skyCols[5]);
      _bands(c, p, [
        (skyCols[0], 0, 12),
        (skyCols[1], 12, 12),
        (skyCols[2], 24, 10),
        (skyCols[3], 34, 8),
        (skyCols[4], 42, 7),
        (skyCols[5], 49, 9),
      ]);
      if (_isNight) {
        final sr = _Rng(17);
        for (int i = 0; i < 18; i++) {
          _rect(
            c,
            p,
            sr.nextInt(160).toDouble(),
            sr.nextInt(36).toDouble(),
            1,
            1,
            const Color(0xFFDDE6FF),
            0.75,
          );
        }
      }
      if (bright > 1.05 && !_isNight) {
        _rect(
          c,
          p,
          0,
          0,
          _sceneW,
          58,
          _glowCol,
          ((bright - 1.0) * 0.10).clamp(0.0, 0.12),
        );
      }
    });

    _foreground = _recordPicture((c, p) {
      final r = _Rng(7);
      final farHill = _isNight
          ? const Color(0xFF2B4640)
          : const Color(0xFF9CC5A4);
      final midHill = _isNight
          ? const Color(0xFF234532)
          : const Color(0xFF7DB565);

      for (final (x, y, w) in const [
        (0.0, 50.0, 22.0),
        (18.0, 47.0, 20.0),
        (36.0, 49.0, 18.0),
        (52.0, 46.0, 24.0),
        (74.0, 49.0, 16.0),
        (88.0, 47.0, 22.0),
        (108.0, 50.0, 18.0),
        (124.0, 46.0, 22.0),
        (144.0, 49.0, 16.0),
      ]) {
        _rect(c, p, x, y, w, 58 - y, farHill);
      }
      for (final (x, y, w) in const [
        (0.0, 54.0, 30.0),
        (26.0, 52.0, 22.0),
        (46.0, 55.0, 30.0),
        (94.0, 53.0, 26.0),
        (118.0, 55.0, 20.0),
        (134.0, 52.0, 26.0),
      ]) {
        _rect(c, p, x, y, w, 58 - y, midHill);
      }

      _rect(
        c,
        p,
        0,
        58,
        _sceneW,
        22,
        _isNight ? const Color(0xFF47301C) : const Color(0xFF8A5A2E),
      );
      for (int i = 0; i < 70; i++) {
        final sx = r.nextInt(160).toDouble();
        final sy = 62.0 + r.nextInt(18);
        final col = r.next() < 0.5
            ? (_isNight ? const Color(0xFF392615) : const Color(0xFF6F4523))
            : (_isNight ? const Color(0xFF563B23) : const Color(0xFFA26C3B));
        _rect(c, p, sx, sy, 2, 1, col);
      }
      _rect(
        c,
        p,
        0,
        58,
        _sceneW,
        3,
        _isNight ? const Color(0xFF2F6924) : const Color(0xFF6CBF3F),
      );
      _rect(
        c,
        p,
        0,
        58,
        _sceneW,
        1,
        _isNight ? const Color(0xFF3D7D31) : const Color(0xFF84D153),
      );
      for (int x = 0; x < 160; x += 3) {
        final d = r.nextInt(3);
        if (d > 0) {
          _rect(
            c,
            p,
            x.toDouble(),
            61,
            1 + r.nextInt(2).toDouble(),
            d.toDouble(),
            _isNight ? const Color(0xFF28591E) : const Color(0xFF58A532),
          );
        }
      }

      // Tree shadow
      _rect(c, p, 54, 58, 24, 2, const Color(0xFF1E4A12), 0.35);
      _rect(c, p, 48, 58, 6, 1, const Color(0xFF1E4A12), 0.20);

      // Oak trunk & canopy
      _rect(
        c,
        p,
        77,
        38,
        5,
        20,
        _isNight ? const Color(0xFF3C2918) : const Color(0xFF6E4B2A),
      );
      _rect(c, p, 77, 38, 1, 20, const Color(0xFF4F361E));
      _rect(c, p, 80, 44, 1, 3, const Color(0xFF58391F));
      _rect(c, p, 79, 51, 1, 2, const Color(0xFF58391F));
      _rect(c, p, 77, 38, 5, 2, const Color(0xFF3E2A17));

      final leafMain = _isNight
          ? const Color(0xFF27581C)
          : const Color(0xFF4E9F2E);
      final leafDark = _isNight
          ? const Color(0xFF1D4315)
          : const Color(0xFF3A7B21);
      _rect(c, p, 67, 24, 26, 14, leafMain);
      _rect(c, p, 70, 21, 20, 3, leafMain);
      _rect(c, p, 73, 19, 12, 2, leafMain);
      _rect(c, p, 67, 36, 26, 2, leafDark);
      _rect(c, p, 67, 24, 4, 14, leafDark);
      _rect(c, p, 70, 21, 2, 3, leafDark);
      for (int i = 0; i < 14; i++) {
        _rect(
          c,
          p,
          68.0 + r.nextInt(23),
          22.0 + r.nextInt(14),
          2,
          1,
          r.next() < 0.5
              ? (_isNight ? const Color(0xFF204B17) : const Color(0xFF3F8726))
              : (_isNight ? const Color(0xFF336D23) : const Color(0xFF62B63C)),
        );
      }

      _flower(c, p, 44, 58, const Color(0xFFE23B3B), const Color(0xFF7A1E1E));
      _flower(c, p, 104, 58, const Color(0xFFFFD93B), const Color(0xFFE0A11C));
      _flower(c, p, 118, 58, const Color(0xFFE23B3B), const Color(0xFF7A1E1E));
      for (final x in const [30.0, 36.0, 58.0, 96.0, 110.0, 126.0, 140.0]) {
        _rect(
          c,
          p,
          x,
          56,
          1,
          2,
          _isNight ? const Color(0xFF3B7528) : const Color(0xFF7DD04B),
        );
        _rect(
          c,
          p,
          x + 2,
          57,
          1,
          1,
          _isNight ? const Color(0xFF3B7528) : const Color(0xFF7DD04B),
        );
      }

      // Sun / Moon body baked cleanly behind foreground if low, wait: draw sun in dynamic step before foreground?
      // Actually in JS sun is at (106,8) above horizon, so drawing it with sky keeps exact z-order.
      // Wait: for morning/evening, sun sits higher at y=28 (still above y=46 hills).
      _rect(c, p, _sunX, _sunY, 10, 10, sunOuter);
      _rect(c, p, _sunX + 1, _sunY + 1, 8, 8, sunMid);
      _rect(c, p, _sunX + 3, _sunY + 3, 4, 4, sunCore);
      if (_isNight) {
        _rect(c, p, _sunX + 2, _sunY + 2, 2, 2, const Color(0xFFC5CBD8));
        _rect(c, p, _sunX + 6, _sunY + 5, 2, 2, const Color(0xFFC5CBD8));
      }
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_skyAndSun);

    // .pulse sun/moon halo
    final pulse = _pulseOp(t, dur: 3.0, minOp: 0.55, maxOp: 1.0);
    final brightScale = (0.7 + 0.3 * spec.sunBrightness).clamp(0.4, 1.3);
    _rect(
      cOr(canvas),
      p,
      _sunX - 7,
      _sunY - 7,
      24,
      24,
      _glowCol,
      0.14 * pulse * brightScale,
    );
    _rect(
      canvas,
      p,
      _sunX - 4,
      _sunY - 4,
      18,
      18,
      _glowCol,
      0.25 * pulse * brightScale,
    );

    // .cl1, .cl2, .cl3 clouds
    final cTop = _isNight ? const Color(0xFF28324F) : const Color(0xFFFFFFFF);
    final cUnder = _isNight ? const Color(0xFF1D253D) : const Color(0xFFD3E6F6);
    _cloud(
      canvas,
      p,
      14 + _driftX(t, 9.0, 6.0),
      10,
      26,
      top: cTop,
      under: cUnder,
    );
    _cloud(
      canvas,
      p,
      54 + _driftX(t, 12.0, 6.0, reverse: true),
      5,
      18,
      top: cTop,
      under: cUnder,
    );
    _cloud(
      canvas,
      p,
      128 + _driftX(t, 15.0, 6.0),
      22,
      22,
      top: cTop,
      under: cUnder,
    );

    canvas.drawPicture(_foreground);

    // .rustle leaf highlights
    final rustle = _pulseOp(t, dur: 2.8, minOp: 0.65, maxOp: 1.0);
    _rect(canvas, p, 80, 19, 5, 2, _rustleCol, rustle);
    _rect(canvas, p, 84, 21, 6, 3, _rustleCol, rustle);
    _rect(canvas, p, 88, 24, 5, 6, _rustleCol, rustle);
  }

  Canvas cOr(Canvas c) => c;

  @override
  void dispose() {
    _skyAndSun.dispose();
    _foreground.dispose();
  }
}

// ── 2. CAVE ──────────────────────────────────────────────────────────────────

class _CaveCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _staticLayer;
  late final double _beamBoost;
  late final Color _beamCol;

  _CaveCompiled(this.spec) {
    final illum = spec.caveIlluminance.clamp(0.0, 5.0);
    _beamBoost = (1.0 + (illum - 0.25) * 0.22).clamp(0.75, 2.2);
    _beamCol = spec.caveTint != null && illum > 0.35
        ? _mix(
            const Color(0xFFCFE2FF),
            spec.caveTint!,
            ((illum - 0.25) / 4.75 * 0.45).clamp(0.0, 0.45),
          )
        : const Color(0xFFCFE2FF);

    _staticLayer = _recordPicture((c, p) {
      final r = _Rng(42);
      const t = [
        Color(0xFF2C313A),
        Color(0xFF282C34),
        Color(0xFF31363F),
        Color(0xFF25292F),
      ];
      for (int y = 0; y < 80; y += 8) {
        for (int x = 0; x < 160; x += 8) {
          _rect(c, p, x.toDouble(), y.toDouble(), 8, 8, t[r.nextInt(4)]);
        }
      }
      for (int i = 0; i < 120; i++) {
        _rect(
          c,
          p,
          r.nextInt(160).toDouble(),
          r.nextInt(80).toDouble(),
          2,
          1,
          r.next() < 0.5 ? const Color(0xFF3A404A) : const Color(0xFF1F2228),
        );
      }

      // Deep cave recess
      _rect(c, p, 58, 16, 44, 4, const Color(0xFF16191E));
      _rect(c, p, 50, 20, 60, 4, const Color(0xFF16191E));
      _rect(c, p, 46, 24, 68, 44, const Color(0xFF16191E));
      _rect(c, p, 54, 24, 52, 44, const Color(0xFF121418));
      _rect(c, p, 62, 28, 36, 40, const Color(0xFF0E1013));

      void ore(double x, double y, Color a, Color b) {
        _rect(c, p, x, y, 8, 8, const Color(0xFF3A3F48));
        _rect(c, p, x + 1, y + 1, 2, 2, a);
        _rect(c, p, x + 5, y + 2, 2, 1, a);
        _rect(c, p, x + 3, y + 4, 2, 2, b);
        _rect(c, p, x + 1, y + 6, 2, 1, b);
        _rect(c, p, x + 6, y + 5, 1, 2, a);
      }

      ore(16, 40, const Color(0xFF5BE6F0), const Color(0xFF2AA7B4));
      ore(132, 24, const Color(0xFF5BE6F0), const Color(0xFF2AA7B4));
      ore(28, 56, const Color(0xFFE0B79B), const Color(0xFFB98A6C));
      ore(120, 48, const Color(0xFFE0B79B), const Color(0xFFB98A6C));

      // Ceiling + opening
      _rect(c, p, 0, 0, _sceneW, 6, const Color(0xFF181B20));
      for (int x = 0; x < 160; x += 4) {
        if (x >= 88 && x < 100) continue;
        _rect(
          c,
          p,
          x.toDouble(),
          6,
          4,
          r.nextInt(5).toDouble(),
          const Color(0xFF181B20),
        );
      }
      _rect(c, p, 93, 0, 6, 3, const Color(0xFFBFD9F5));
      _rect(c, p, 94, 3, 4, 3, const Color(0xFF8FB6E6));
      _rect(c, p, 95, 6, 2, 2, const Color(0xFF6E95C4));

      // Floor slabs
      for (final (x, y, w) in const [
        (0.0, 64.0, 24.0),
        (24.0, 66.0, 30.0),
        (54.0, 67.0, 52.0),
        (106.0, 66.0, 26.0),
        (132.0, 63.0, 28.0),
      ]) {
        _rect(c, p, x, y, w, _sceneH - y, const Color(0xFF22262D));
        _rect(c, p, x, y, w, 1, const Color(0xFF3E444F));
      }
      for (int i = 0; i < 30; i++) {
        _rect(
          c,
          p,
          r.nextInt(160).toDouble(),
          70.0 + r.nextInt(10),
          2,
          1,
          const Color(0xFF2C3038),
        );
      }

      // Dripstone
      void stal(double x, double y) {
        _rect(c, p, x, y, 5, 3, const Color(0xFF7D6555));
        _rect(c, p, x, y, 1, 3, const Color(0xFF5E4A3D));
        _rect(c, p, x + 1, y + 3, 3, 3, const Color(0xFF7D6555));
        _rect(c, p, x + 1, y + 3, 1, 3, const Color(0xFF5E4A3D));
        _rect(c, p, x + 2, y + 6, 1, 3, const Color(0xFF7D6555));
      }

      stal(40, 6);
      stal(64, 8);
      stal(122, 6);
      _rect(c, p, 140, 55, 5, 8, const Color(0xFF7D6555));
      _rect(c, p, 141, 51, 3, 4, const Color(0xFF7D6555));
      _rect(c, p, 142, 48, 1, 3, const Color(0xFF7D6555));
      _rect(c, p, 140, 55, 1, 8, const Color(0xFF5E4A3D));

      // Vignette (cx=50%, cy=45%, r=70% of 160x80 => ~112)
      final vigPaint = Paint()
        ..shader = ui.Gradient.radial(
          const Offset(80, 36),
          112,
          [const Color(0x00000000), const Color(0xA6000000)],
          const [0.45, 1.0],
        );
      c.drawRect(const Rect.fromLTWH(0, 0, _sceneW, _sceneH), vigPaint);

      // Ambient cave illuminance tint when adjusted above default
      if (illum > 0.35 && spec.caveTint != null) {
        _rect(
          c,
          p,
          0,
          0,
          _sceneW,
          _sceneH,
          spec.caveTint!,
          ((illum - 0.25) / 4.75 * 0.16).clamp(0.0, 0.18),
        );
      }

      // Floor water & puddle highlights
      _rect(c, p, 82, 67, 32, 1, const Color(0xFFAFC6E8), 0.35);
      _rect(c, p, 62, 67, 9, 1, const Color(0xFF4B7FB0));
      _rect(c, p, 64, 67, 5, 1, const Color(0xFF6FA3D3));

      // Glow berry vine stem
      for (int y = 6; y < 34; y++) {
        _rect(
          c,
          p,
          22.0 + (y % 6 < 3 ? 0 : 1),
          y.toDouble(),
          1,
          1,
          const Color(0xFF3E6B2C),
        );
      }
      _rect(c, p, 21, 12, 1, 1, const Color(0xFF4F8A37));
      _rect(c, p, 24, 20, 1, 1, const Color(0xFF4F8A37));
      _rect(c, p, 21, 28, 1, 1, const Color(0xFF4F8A37));
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_staticLayer);

    // .pulse light beam
    final pulse = _pulseOp(t, dur: 3.0, minOp: 0.55, maxOp: 1.0);
    p.color = _beamCol.withValues(
      alpha: (0.07 * pulse * _beamBoost).clamp(0.0, 0.25),
    );
    canvas.drawPath(
      Path()
        ..moveTo(93, 2)
        ..lineTo(99, 2)
        ..lineTo(114, 67)
        ..lineTo(80, 67)
        ..close(),
      p,
    );
    p.color = _beamCol.withValues(
      alpha: (0.08 * pulse * _beamBoost).clamp(0.0, 0.28),
    );
    canvas.drawPath(
      Path()
        ..moveTo(94, 2)
        ..lineTo(98, 2)
        ..lineTo(106, 67)
        ..lineTo(88, 67)
        ..close(),
      p,
    );

    // .flick glow berry aura
    final flick = _flickOp(t);
    _circle(canvas, p, 23, 24, 16, const Color(0xFFFFB13B), 0.07 * flick);
    _circle(canvas, p, 23, 24, 9, const Color(0xFFFFB13B), 0.10 * flick);

    // Berries
    _rect(canvas, p, 23, 16, 2, 2, const Color(0xFFFFB13B));
    _rect(canvas, p, 21, 24, 2, 2, const Color(0xFFFFC85A));
    _rect(canvas, p, 23, 32, 2, 2, const Color(0xFFFFB13B));

    // .dust floating motes (6s linear)
    for (final (x, y, d) in const [
      (95.0, 10.0, 0.0),
      (100.0, 22.0, -2.0),
      (92.0, 30.0, -4.0),
      (104.0, 40.0, -1.0),
      (97.0, 48.0, -3.0),
    ]) {
      final dp = _phase(t, 6.0, delay: d);
      final op = dp < 0.15
          ? (dp / 0.15) * 0.9
          : (dp <= 0.85 ? 0.9 : ((1.0 - dp) / 0.15) * 0.9);
      _rect(
        canvas,
        p,
        x - 6.0 * dp,
        y + 40.0 * dp,
        1,
        1,
        const Color(0xFFE6F0FF),
        op,
      );
    }

    // .drip water droplet (2.6s ease-in)
    final dr = _phase(t, 2.6);
    double dripY = 0.0, dripOp = 0.0;
    if (dr >= 0.30 && dr < 0.90) {
      final frac = ((dr - 0.30) / 0.60).clamp(0.0, 1.0);
      dripY = Curves.easeIn.transform(frac) * 50.0;
      dripOp = dr < 0.35 ? Curves.easeIn.transform((dr - 0.30) / 0.05) : 1.0;
    } else if (dr >= 0.90) {
      dripY = 50.0;
      dripOp = 1.0 - Curves.easeIn.transform((dr - 0.90) / 0.10);
    }
    if (dripOp > 0.01) {
      _rect(canvas, p, 66, 17 + dripY, 1, 2, const Color(0xFF8EC3F0), dripOp);
    }

    // .spark diamond ore sparkles (2.4s steps(1))
    final sp1 = _phase(t, 2.4);
    if (sp1 >= 0.75 && sp1 < 0.90) {
      _rect(canvas, p, 17, 41, 1, 1, const Color(0xFFFFFFFF));
    }
    final sp2 = _phase(t, 2.4, delay: -1.2);
    if (sp2 >= 0.75 && sp2 < 0.90) {
      _rect(canvas, p, 137, 26, 1, 1, const Color(0xFFFFFFFF));
    }
  }

  @override
  void dispose() {
    _staticLayer.dispose();
  }
}

// ── 3. BLOCK LIGHTS ──────────────────────────────────────────────────────────

class _BlockLightsCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _roomLayer;
  late final ui.Picture _lanternSprite;
  late final Color _torchGlow;
  late final Color _lanternGlow;
  late final Color _candleGlow;
  late final Color _flameTip;
  late final double _pointMul;

  _BlockLightsCompiled(this.spec) {
    final grp = spec.activeLightGroupIndex;
    final customCol = spec.activeLightColor;
    _pointMul = spec.activeLightIsPoint ? 1.0 : 0.62;

    _torchGlow = (grp == 0 || grp == 4) && customCol != null
        ? customCol
        : const Color(0xFFFF9A3C);
    _lanternGlow =
        (grp == 1 || grp == 2 || grp == 5 || grp == 6) && customCol != null
        ? customCol
        : const Color(0xFFFFB65A);
    _candleGlow = grp == 3 && customCol != null
        ? customCol
        : const Color(0xFFFFC46A);
    _flameTip = customCol != null && grp != 1
        ? _mix(const Color(0xFFFFE89A), customCol, 0.45)
        : const Color(0xFFFFE89A);

    _roomLayer = _recordPicture((c, p) {
      final r = _Rng(11);
      void P(
        double x,
        double y,
        double w,
        double h,
        Color col, [
        double op = 1.0,
      ]) => _rect(c, p, x * 2, y * 2, w * 2, h * 2, col, op);

      // Stone bricks
      P(0, 0, 80, 40, const Color(0xFF4C4C4C));
      for (int row = 0; row < 4; row++) {
        final y = 3.0 + row * 8;
        for (int x = (row % 2 != 0 ? -8 : 0); x < 80; x += 16) {
          P(x.toDouble(), y, 15, 7, const Color(0xFF7A7A7A));
          P(x.toDouble(), y, 15, 1, const Color(0xFF8E8E8E));
          P(x.toDouble(), y, 1, 7, const Color(0xFF878787));
          P(x.toDouble(), y + 6, 15, 1, const Color(0xFF666666));
          P(x + 14.0, y + 1, 1, 6, const Color(0xFF6B6B6B));
          for (int i = 0; i < 6; i++) {
            P(
              x + 1.0 + r.nextInt(13),
              y + 1.0 + r.nextInt(5),
              1,
              1,
              r.next() < 0.5
                  ? const Color(0xFF707070)
                  : const Color(0xFF858585),
            );
          }
        }
      }

      // Spruce ceiling + log pillars
      P(0, 0, 80, 3, const Color(0xFF5C3F24));
      P(0, 0, 80, 1, const Color(0xFF6E4D2E));
      for (int x = 6; x < 80; x += 16) {
        P(x.toDouble(), 0, 1, 3, const Color(0xFF432D19));
      }
      P(0, 3, 80, 1, const Color(0xFF000000), 0.30);

      void log(double x) {
        P(x, 3, 4, 32, const Color(0xFF4B3420));
        P(x, 3, 1, 32, const Color(0xFF5E4129));
        P(x + 2, 3, 1, 32, const Color(0xFF3A2818));
        int y = 5;
        while (y < 35) {
          P(x + 1 + r.nextInt(2), y.toDouble(), 1, 2, const Color(0xFF33230F));
          y += 5 + r.nextInt(4);
        }
      }

      log(0);
      log(76);

      // Oak plank floor
      P(0, 35, 80, 5, const Color(0xFF9C7F4E));
      P(0, 35, 80, 1, const Color(0xFFB8945F));
      P(0, 38, 80, 1, const Color(0xFF6A5230));
      for (int x = 4; x < 80; x += 16) {
        P(x.toDouble(), 35, 1, 3, const Color(0xFF6A5230));
      }
      for (int x = 12; x < 80; x += 16) {
        P(x.toDouble(), 39, 1, 1, const Color(0xFF6A5230));
      }
      for (int i = 0; i < 20; i++) {
        P(
          r.nextInt(80).toDouble(),
          36.0 + r.nextInt(2),
          2,
          1,
          const Color(0xFF8A6E42),
        );
      }

      // Barrel
      const bx = 18.0, by = 19.0;
      for (int i = 0; i < 4; i++) {
        P(
          bx + i * 4,
          by,
          4,
          16,
          i % 2 != 0 ? const Color(0xFF7A5634) : const Color(0xFF6C4B2D),
        );
        P(bx + i * 4, by, 1, 16, const Color(0xFF4A321D));
      }
      for (int i = 0; i < 10; i++) {
        P(
          bx + 1 + r.nextInt(15),
          by + 1 + r.nextInt(14),
          1,
          2,
          const Color(0xFF5E4128),
        );
      }
      P(bx, by, 16, 1, const Color(0xFF8A6440));
      P(bx, by + 15, 16, 1, const Color(0xFF3A2716));
      P(bx, by + 3, 16, 1, const Color(0xFF6E737A));
      P(bx, by + 4, 16, 1, const Color(0xFF3A3E44));
      P(bx, by + 11, 16, 1, const Color(0xFF6E737A));
      P(bx, by + 12, 16, 1, const Color(0xFF3A3E44));
      P(bx - 1, 35, 18, 1, const Color(0xFF000000), 0.35);

      // Darkness overlay
      _rect(c, p, 0, 0, _sceneW, _sceneH, const Color(0xFF0A0806), 0.55);

      // Static torch handle + candle body
      _sprite(
        c,
        p,
        60,
        14,
        const ['wY', 'YO', 'lb', 'lb', 'lb', 'lb', 'lb', 'lb', 'lb', 'db'],
        {
          'w': _flameTip,
          'Y': _mix(const Color(0xFFFFD84A), _torchGlow, 0.35),
          'O': _torchGlow,
          'l': const Color(0xFF8B6A3E),
          'b': const Color(0xFF5E4429),
          'd': const Color(0xFF3E2C18),
        },
        sc: 2.0,
      );

      P(29, 12, 1, 1, const Color(0xFF2A2A2A));
      P(29, 13, 2, 6, const Color(0xFFE6E1D2));
      P(30, 13, 1, 6, const Color(0xFFC9C2AE));
      P(29, 13, 2, 1, const Color(0xFFF6F2E8));
    });

    _lanternSprite = _recordPicture((c, p) {
      const chain = ['.m.', 'm.m', 'm.m', '.m.', '.d.', '.d.'];
      for (int y = 3; y < 11; y++) {
        _sprite(
          c,
          p,
          41.5,
          y.toDouble(),
          [chain[(y - 3) % 6]],
          const {'m': Color(0xFF4A4E55), 'd': Color(0xFF2E3136)},
          sc: 2.0,
        );
      }
      _sprite(
        c,
        p,
        40,
        11,
        const [
          '.kkkk.',
          '.k..k.',
          '.lmmd.',
          '.mmmd.',
          'dlllmd',
          'dYYYYd',
          'dYyyYd',
          'dywwyd',
          'dywwyd',
          'dYOOYd',
          'dddddd',
        ],
        {
          'k': const Color(0xFF3C4048),
          'l': const Color(0xFF7E858F),
          'm': const Color(0xFF5A6069),
          'd': const Color(0xFF2A2D33),
          'Y': _mix(const Color(0xFFF2B33D), _lanternGlow, 0.55),
          'y': _mix(const Color(0xFFFFD97A), _lanternGlow, 0.45),
          'w': const Color(0xFFFFF6D6),
          'O': _lanternGlow,
        },
        sc: 2.0,
      );
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_roomLayer);

    // Torch glow (.flick delay -0.5s)
    final ft = _flickOp(t, delay: -0.5) * _pointMul;
    _circle(canvas, p, 61 * 2, 15 * 2, 34, _torchGlow, 0.06 * ft);
    _circle(canvas, p, 61 * 2, 15 * 2, 22, _torchGlow, 0.08 * ft);
    _circle(canvas, p, 61 * 2, 15 * 2, 12, _torchGlow, 0.12 * ft);

    // Candle glow (.flick delay -0.9s)
    final fc = _flickOp(t, delay: -0.9) * _pointMul;
    _circle(canvas, p, 29.5 * 2, 11 * 2, 16, _candleGlow, 0.08 * fc);
    _circle(canvas, p, 29.5 * 2, 11 * 2, 9, _candleGlow, 0.12 * fc);

    // Swaying hanging lantern + glow (3.2s ease-in-out alternate -3deg..+3deg around 86,6)
    final swP = _phase(t, 3.2, alternate: true);
    final swRad =
        (-3.0 + 6.0 * Curves.easeInOut.transform(swP)) * (math.pi / 180.0);
    final fl = _flickOp(t) * _pointMul;

    canvas.save();
    canvas.translate(86, 6);
    canvas.rotate(swRad);
    canvas.translate(-86, -6);
    _circle(canvas, p, 43 * 2, 16.5 * 2, 48, _lanternGlow, 0.06 * fl);
    _circle(canvas, p, 43 * 2, 16.5 * 2, 36, _lanternGlow, 0.07 * fl);
    _circle(canvas, p, 43 * 2, 16.5 * 2, 24, _lanternGlow, 0.09 * fl);
    _circle(canvas, p, 43 * 2, 16.5 * 2, 14, _lanternGlow, 0.12 * fl);
    canvas.drawPicture(_lanternSprite);
    canvas.restore();

    // Torch flame (.flame 0.6s steps(1))
    final dyTorch = _phase(t, 0.6) >= 0.5 ? -1.0 : 0.0;
    _rect(canvas, p, 60.5 * 2, 12.5 * 2 + dyTorch, 2, 3, _flameTip);

    // Torch smoke (.smoke 2.6s linear)
    for (final (sx, d) in const [(121.0, 0.0), (120.0, -1.3)]) {
      final sp = _phase(t, 2.6, delay: d);
      final op = sp < 0.2 ? (sp / 0.2) * 0.6 : (1.0 - (sp - 0.2) / 0.8) * 0.6;
      _rect(
        canvas,
        p,
        sx - 3.0 * sp,
        22.0 - 16.0 * sp,
        2,
        2,
        const Color(0xFF8A8580),
        op,
      );
    }

    // Torch embers (.ember 1.8s linear)
    for (int i = 0; i < 2; i++) {
      final ep = _phase(t, 1.8, delay: i == 0 ? 0.0 : -0.7);
      _rect(
        canvas,
        p,
        120.0 + i * 2 + 2.0 * ep,
        24.0 - 14.0 * ep,
        1,
        1,
        _torchGlow,
        1.0 - ep,
      );
    }

    // Candle flame (.flame delay -0.3s)
    final dyCandle = _phase(t, 0.6, delay: -0.3) >= 0.5 ? -1.0 : 0.0;
    _rect(canvas, p, 29 * 2, 10 * 2 + dyCandle, 2, 4, _candleGlow);
    _rect(
      canvas,
      p,
      29 * 2,
      10.5 * 2 + dyCandle,
      2,
      2,
      const Color(0xFFFFF1B8),
    );
  }

  @override
  void dispose() {
    _roomLayer.dispose();
    _lanternSprite.dispose();
  }
}

// ── 4. AIR FOG ───────────────────────────────────────────────────────────────

class _AirFogCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _backLayer;
  late final ui.Picture _midLayer;
  late final ui.Picture _foreLayer;

  _AirFogCompiled(this.spec) {
    final F = spec.fogColor;

    _backLayer = _recordPicture((c, p) {
      _rect(c, p, 0, 0, _sceneW, _sceneH, F);
      _bands(c, p, [
        (_mix(const Color(0xFF7FA0C2), F, 0.45), 0, 10),
        (_mix(const Color(0xFF7FA0C2), F, 0.60), 10, 10),
        (_mix(const Color(0xFF7FA0C2), F, 0.72), 20, 10),
        (_mix(const Color(0xFF7FA0C2), F, 0.86), 30, 8),
        (F, 38, 10),
      ]);
      // Static sun core drawn in dynamic pass after pulse? Wait: sun core is on top of pulse halo
      for (final (x, y, w) in _mtn) {
        _rect(c, p, x, y, w, 48 - y, _mix(const Color(0xFF7C838C), F, 0.62));
        _rect(c, p, x, y, w, 1, _mix(const Color(0xFF9AA1AA), F, 0.62));
      }
    });

    _midLayer = _recordPicture((c, p) {
      for (final (x, y, w) in const [
        (0.0, 46.0, 40.0),
        (36.0, 44.0, 30.0),
        (64.0, 46.0, 40.0),
        (100.0, 44.0, 30.0),
        (126.0, 46.0, 34.0),
      ]) {
        _rect(c, p, x, y, w, 56 - y, _mix(const Color(0xFF5FA04A), F, 0.45));
        _rect(c, p, x, y, w, 1, _mix(const Color(0xFF79CC5A), F, 0.45));
      }
      for (final (x, g) in const [
        (46.0, 44.0),
        (58.0, 46.0),
        (70.0, 46.0),
        (96.0, 44.0),
        (108.0, 44.0),
      ]) {
        _spruce(c, p, x, g, 1, fog: F, f: 0.45);
      }
    });

    _foreLayer = _recordPicture((c, p) {
      final r = _Rng(5);
      _rect(c, p, 0, 54, _sceneW, 26, _mix(const Color(0xFF3F72AE), F, 0.35));
      _rect(c, p, 0, 54, _sceneW, 2, _mix(const Color(0xFF8DB5E0), F, 0.30));
      _rect(c, p, 0, 64, _sceneW, 16, _mix(const Color(0xFF335F96), F, 0.30));
      for (final (x, t, w) in const [
        (0.0, 50.0, 22.0),
        (22.0, 56.0, 10.0),
        (32.0, 63.0, 8.0),
        (120.0, 63.0, 8.0),
        (128.0, 56.0, 10.0),
        (138.0, 50.0, 22.0),
      ]) {
        _landF(c, p, x, t, w, 0, F, r);
      }
      _spruce(c, p, 14, 50, 2);
      _spruce(c, p, 148, 50, 2);
      _spruce(c, p, 27, 56, 1);
      _spruce(c, p, 133, 56, 1);
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    final F = spec.fogColor;
    canvas.drawPicture(_backLayer);

    // Sun halo + core
    _rect(
      canvas,
      p,
      106,
      8,
      12,
      12,
      const Color(0xFFF4F8FC),
      0.50 * _pulseOp(t),
    );
    _rect(canvas, p, 109, 11, 6, 6, const Color(0xFFF7FAFD), 0.75);

    // .fmist1 (10s alternate -8..+8)
    final m1 = _driftX(t, 10.0, 8.0);
    _rect(canvas, p, -10 + m1, 36, 50, 4, F, 0.70);
    _rect(canvas, p, 48 + m1, 39, 62, 3, F, 0.70);
    _rect(canvas, p, 116 + m1, 35, 54, 4, F, 0.70);

    canvas.drawPicture(_midLayer);

    // .fmist2 (14s alternate-reverse)
    final m2 = _driftX(t, 14.0, 8.0, reverse: true);
    _rect(canvas, p, 10 + m2, 50, 44, 3, F, 0.55);
    _rect(canvas, p, 70 + m2, 51, 50, 3, F, 0.55);
    _rect(canvas, p, 130 + m2, 49, 40, 3, F, 0.55);

    canvas.drawPicture(_foreLayer);

    // Lake .wshim
    final ws = _shimOp(t);
    for (final (x, y, w) in const [
      (50.0, 58.0, 8.0),
      (80.0, 60.0, 12.0),
      (104.0, 57.0, 6.0),
      (66.0, 67.0, 10.0),
      (92.0, 71.0, 8.0),
    ]) {
      _rect(canvas, p, x, y, w, 1, const Color(0xFFE4EEF9), 0.55 * ws);
    }

    _rect(
      canvas,
      p,
      0,
      0,
      _sceneW,
      _sceneH,
      F,
      (0.08 + spec.fogVeilBoost).clamp(0.0, 0.55),
    );
  }

  @override
  void dispose() {
    _backLayer.dispose();
    _midLayer.dispose();
    _foreLayer.dispose();
  }
}

// ── 5. WEATHER ───────────────────────────────────────────────────────────────

class _WeatherCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _skyLayer;
  late final ui.Picture _mtnLayer;
  late final ui.Picture _foreLayer;
  late final ui.Picture _rainFar;
  late final ui.Picture _rainNear;

  _WeatherCompiled(this.spec) {
    final F = spec.fogColor;

    _skyLayer = _recordPicture((c, p) {
      _rect(c, p, 0, 0, _sceneW, _sceneH, F);
      _bands(c, p, [
        (_mix(const Color(0xFF1E2630), F, 0.25), 0, 10),
        (_mix(const Color(0xFF1E2630), F, 0.40), 10, 10),
        (_mix(const Color(0xFF1E2630), F, 0.55), 20, 10),
        (_mix(const Color(0xFF1E2630), F, 0.72), 30, 10),
        (_mix(const Color(0xFF1E2630), F, 0.88), 40, 8),
      ]);
    });

    _mtnLayer = _recordPicture((c, p) {
      for (final (x, y, w) in _mtn) {
        _rect(
          c,
          p,
          x,
          y + 4,
          w,
          48 - y - 4,
          _mix(const Color(0xFF59606A), F, 0.60),
        );
      }
    });

    _foreLayer = _recordPicture((c, p) {
      final r = _Rng(9);
      for (final (x, y, w) in const [
        (0.0, 48.0, 44.0),
        (40.0, 46.0, 34.0),
        (72.0, 48.0, 40.0),
        (108.0, 46.0, 30.0),
        (134.0, 48.0, 30.0),
      ]) {
        _rect(c, p, x, y, w, 58 - y, _mix(const Color(0xFF4C7F3E), F, 0.45));
      }
      for (final (x, g) in const [
        (30.0, 48.0),
        (52.0, 46.0),
        (88.0, 48.0),
        (114.0, 46.0),
        (126.0, 46.0),
      ]) {
        _spruce(c, p, x, g, 1, fog: F, f: 0.50);
      }
      _landF(c, p, 0, 58, _sceneW, 0.18, F, r);
      for (final (x, w) in const [(30.0, 10.0), (86.0, 14.0), (124.0, 8.0)]) {
        _rect(c, p, x, 58, w, 2, const Color(0xFF3E5670));
        _rect(c, p, x + 1, 58, w - 2, 1, const Color(0xFF5A7593));
      }
      _spruce(c, p, 18, 58, 2, fog: F, f: 0.12);
      _spruce(c, p, 142, 58, 2, fog: F, f: 0.12);
      _spruce(c, p, 42, 58, 1, fog: F, f: 0.12);
      _spruce(c, p, 118, 58, 1, fog: F, f: 0.12);
    });

    ui.Picture buildRain(int n, Color col, double op, int seed) {
      return _recordPicture((c, p) {
        final q = _Rng(seed);
        final pts = <(int, int)>[];
        for (int i = 0; i < n; i++) {
          pts.add((q.nextInt(168), q.nextInt(40)));
        }
        for (final ty in const [-40, 0, 40]) {
          for (final (x, y) in pts) {
            _rect(c, p, x - ty / 10.0, (y + ty).toDouble(), 1, 4, col, op);
          }
        }
      });
    }

    _rainFar = buildRain(30, const Color(0xFF8FA6BF), 0.45, 3);
    _rainNear = buildRain(26, const Color(0xFFC3D3E4), 0.75, 4);
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    final F = spec.fogColor;
    canvas.drawPicture(_skyLayer);

    // .fflash lightning (7s steps(1))
    final fp = _phase(t, 7.0);
    if ((fp >= 0.89 && fp < 0.92) || (fp >= 0.94 && fp < 0.96)) {
      _rect(canvas, p, 0, 0, _sceneW, 48, const Color(0xFFC9D6E6), 0.40);
      _rect(canvas, p, 118, 8, 2, 8, const Color(0xFFF4F8FF));
      _rect(canvas, p, 116, 16, 2, 6, const Color(0xFFF4F8FF));
      _rect(canvas, p, 118, 22, 2, 8, const Color(0xFFF4F8FF));
      _rect(canvas, p, 116, 30, 2, 6, const Color(0xFFF4F8FF));
    }

    // Storm clouds .fmist1
    final m1 = _driftX(t, 10.0, 8.0);
    _rect(canvas, p, -8 + m1, 0, 64, 6, const Color(0xFF262D36));
    _rect(canvas, p, 0 + m1, 6, 44, 3, const Color(0xFF2C343E));
    _rect(canvas, p, 66 + m1, 0, 54, 5, const Color(0xFF262D36));
    _rect(canvas, p, 78 + m1, 5, 32, 3, const Color(0xFF2C343E));
    _rect(canvas, p, 124 + m1, 0, 44, 7, const Color(0xFF262D36));
    _rect(canvas, p, 130 + m1, 7, 26, 2, const Color(0xFF2C343E));

    canvas.drawPicture(_mtnLayer);

    // .fmist2
    final m2 = _driftX(t, 14.0, 8.0, reverse: true);
    _rect(canvas, p, -10 + m2, 40, 60, 4, F, 0.60);
    _rect(canvas, p, 56 + m2, 42, 56, 3, F, 0.60);
    _rect(canvas, p, 118 + m2, 39, 52, 4, F, 0.60);

    canvas.drawPicture(_foreLayer);

    // Puddle splash .fspark (1.2s steps(1))
    for (final (x, d) in const [
      (33.0, 0.0),
      (90.0, -0.4),
      (96.0, -0.8),
      (126.0, -0.2),
      (60.0, -0.6),
      (12.0, -1.0),
      (146.0, -0.3),
    ]) {
      final sp = _phase(t, 1.2, delay: d);
      if (sp >= 0.65 && sp < 0.85) {
        _rect(canvas, p, x - 1, 56, 1, 1, const Color(0xFFC3D3E4));
        _rect(canvas, p, x + 1, 56, 1, 1, const Color(0xFFC3D3E4));
        _rect(canvas, p, x, 55, 1, 1, const Color(0xFFE3ECF5));
      }
    }

    _rect(
      canvas,
      p,
      0,
      0,
      _sceneW,
      _sceneH,
      F,
      (0.12 + spec.fogVeilBoost).clamp(0.0, 0.55),
    );

    // Falling rain layers
    final r2 = _phase(t, 0.9);
    canvas.save();
    canvas.translate(-4.0 * r2, 40.0 * r2);
    canvas.drawPicture(_rainFar);
    canvas.restore();

    final r1 = _phase(t, 0.55);
    canvas.save();
    canvas.translate(-4.0 * r1, 40.0 * r1);
    canvas.drawPicture(_rainNear);
    canvas.restore();
  }

  @override
  void dispose() {
    _skyLayer.dispose();
    _mtnLayer.dispose();
    _foreLayer.dispose();
    _rainFar.dispose();
    _rainNear.dispose();
  }
}

// ── 6. UNDERWATER ────────────────────────────────────────────────────────────

class _UnderwaterCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _staticLayer;

  _UnderwaterCompiled(this.spec) {
    final F = spec.fogColor;
    _staticLayer = _recordPicture((c, p) {
      final r = _Rng(21);
      _rect(c, p, 0, 0, _sceneW, _sceneH, F);
      _bands(c, p, [
        (_mix(const Color(0xFF8FE0FF), F, 0.35), 0, 3),
        (_mix(const Color(0xFF5CC4F5), F, 0.35), 3, 13),
        (_mix(const Color(0xFF46ACE8), F, 0.40), 16, 16),
        (_mix(const Color(0xFF3593D6), F, 0.45), 32, 16),
        (_mix(const Color(0xFF2A7CC2), F, 0.50), 48, 14),
        (_mix(const Color(0xFF1D5E9E), F, 0.40), 62, 18),
      ]);

      // Distant underwater ridges & kelp silhouettes
      for (final (x, y, w) in const [
        (0.0, 56.0, 24.0),
        (20.0, 52.0, 18.0),
        (46.0, 58.0, 20.0),
        (70.0, 54.0, 16.0),
        (96.0, 57.0, 22.0),
        (120.0, 52.0, 18.0),
        (140.0, 56.0, 20.0),
      ]) {
        _rect(c, p, x, y, w, 70 - y, _mix(const Color(0xFF6E7B5A), F, 0.70));
      }
      for (final (x, t) in const [
        (28.0, 26.0),
        (60.0, 34.0),
        (86.0, 30.0),
        (150.0, 28.0),
      ]) {
        _rect(c, p, x, t, 2, 56 - t, _mix(const Color(0xFF3F7A2A), F, 0.72));
      }

      // Sand bed
      for (final (x, y, w) in const [
        (0.0, 68.0, 30.0),
        (30.0, 70.0, 40.0),
        (70.0, 69.0, 34.0),
        (104.0, 71.0, 26.0),
        (130.0, 67.0, 30.0),
      ]) {
        _rect(c, p, x, y, w, _sceneH - y, const Color(0xFFD9C98F));
        _rect(c, p, x, y, w, 1, const Color(0xFFE8DBA6));
      }
      for (int i = 0; i < 50; i++) {
        _rect(
          c,
          p,
          r.nextInt(160).toDouble(),
          71.0 + r.nextInt(9),
          2,
          1,
          r.next() < 0.5 ? const Color(0xFFC2AF74) : const Color(0xFFB9A46A),
        );
      }
      _rect(c, p, 76, 66, 6, 3, const Color(0xFF7E8288));
      _rect(c, p, 77, 65, 4, 1, const Color(0xFF9A9EA4));
      _rect(c, p, 84, 67, 3, 2, const Color(0xFF6C7076));

      for (final (x, b) in const [
        (50.0, 70.0),
        (64.0, 69.0),
        (100.0, 71.0),
        (110.0, 71.0),
        (136.0, 67.0),
      ]) {
        _seagrass(c, p, x, b);
      }
      _coral(c, p, 56, 70, const Color(0xFFE2508E), const Color(0xFFF58AB8));
      _coral(c, p, 94, 69, const Color(0xFFF2C94C), const Color(0xFFFFE38A));
      _coral(c, p, 140, 67, const Color(0xFFD6453C), const Color(0xFFF07A6E));
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_staticLayer);

    // Top surface .wshim
    final ws1 = _shimOp(t);
    for (final x in const [4.0, 22.0, 40.0, 62.0, 80.0, 100.0, 122.0, 144.0]) {
      _rect(canvas, p, x, 1, 8, 1, const Color(0xFFA8E2FA), ws1);
    }
    final ws2 = _shimOp(t, delay: -1.0);
    for (final x in const [12.0, 31.0, 52.0, 71.0, 90.0, 112.0, 133.0, 152.0]) {
      _rect(canvas, p, x, 2, 6, 1, const Color(0xFF7FD0F5), ws2);
    }

    // .pulse light shafts
    final pulse = _pulseOp(t);
    void shaft(double x0, double x1, double x2, double x3, double op) {
      p.color = const Color(0xFFBFEAFF).withValues(alpha: op * pulse);
      canvas.drawPath(
        Path()
          ..moveTo(x0, 0)
          ..lineTo(x1, 0)
          ..lineTo(x2, 70)
          ..lineTo(x3, 70)
          ..close(),
        p,
      );
    }

    shaft(40, 50, 34, 20, 0.07);
    shaft(92, 100, 90, 76, 0.06);
    shaft(130, 136, 132, 122, 0.05);

    // Swaying kelp
    _drawKelp(canvas, p, 36, 70, 44, 0.0, t);
    _drawKelp(canvas, p, 43, 70, 32, -1.0, t);
    _drawKelp(canvas, p, 116, 71, 48, -0.6, t);
    _drawKelp(canvas, p, 123, 71, 30, -1.8, t);

    // Swimming fish
    final f1 = -30.0 + 220.0 * _phase(t, 16.0);
    _sprite(canvas, p, f1, 26, _fishTropical, const {
      'o': Color(0xFFF08A24),
      'w': Color(0xFFFFFFFF),
      'k': Color(0xFF1A1A1A),
    });
    final f2 = -30.0 + 220.0 * _phase(t, 24.0, delay: -9.0);
    _sprite(canvas, p, f2, 44, _fishCod, const {
      'c': Color(0xFFB9A27C),
      'd': Color(0xFF8C7656),
      'k': Color(0xFF1A1A1A),
    });

    // .fbub rising bubbles (4s linear)
    for (final (x, y, d) in const [
      (44.0, 66.0, 0.0),
      (48.0, 60.0, -1.3),
      (120.0, 64.0, -2.1),
      (96.0, 68.0, -0.7),
      (70.0, 64.0, -3.0),
    ]) {
      final bp = _phase(t, 4.0, delay: d);
      final op = bp < 0.1 ? bp / 0.1 : 1.0 - (bp - 0.1) / 0.9;
      double dx, dy;
      if (bp < 0.5) {
        final s = bp / 0.5;
        dx = 2.0 * s;
        dy = -30.0 * s;
      } else {
        final s = (bp - 0.5) / 0.5;
        dx = 2.0 - 3.0 * s;
        dy = -30.0 - 30.0 * s;
      }
      _rect(canvas, p, x + dx, y + dy, 2, 2, const Color(0xFFCFF1FF), op);
      _rect(canvas, p, x + dx, y + dy, 1, 1, const Color(0xFFFFFFFF), op);
    }

    _rect(
      canvas,
      p,
      0,
      0,
      _sceneW,
      _sceneH,
      spec.fogColor,
      (0.10 + spec.fogVeilBoost).clamp(0.0, 0.55),
    );
  }

  @override
  void dispose() {
    _staticLayer.dispose();
  }
}

// ── 7. WATER ─────────────────────────────────────────────────────────────────

class _WaterPalette {
  final List<Color> sky;
  final int sun; // 0=moon, 1=sun, 2=swamp
  final Color top;
  final List<Color> w;
  final String floor;
  final double clar;
  const _WaterPalette({
    required this.sky,
    required this.sun,
    required this.top,
    required this.w,
    required this.floor,
    required this.clar,
  });
}

const _waterPalettes = <String, _WaterPalette>{
  'tropical': _WaterPalette(
    sky: [Color(0xFF2EA8F0), Color(0xFF5FC3F5), Color(0xFF9ADCF8)],
    sun: 1,
    top: Color(0xFF8FEAF0),
    w: [
      Color(0xFF33C9DA),
      Color(0xFF25B2CC),
      Color(0xFF1B9DB8),
      Color(0xFF168AA6),
    ],
    floor: 'sand',
    clar: 0.85,
  ),
  'ocean': _WaterPalette(
    sky: [Color(0xFF2F7FD8), Color(0xFF4F98E2), Color(0xFF86BCEB)],
    sun: 1,
    top: Color(0xFF8AB8F2),
    w: [
      Color(0xFF3A78DA),
      Color(0xFF2E66C6),
      Color(0xFF2556B2),
      Color(0xFF1E479C),
    ],
    floor: 'gravel',
    clar: 0.65,
  ),
  'deep': _WaterPalette(
    sky: [Color(0xFF16244F), Color(0xFF203469), Color(0xFF2E4784)],
    sun: 0,
    top: Color(0xFF5A72D0),
    w: [
      Color(0xFF23379A),
      Color(0xFF1A2A7E),
      Color(0xFF132062),
      Color(0xFF0D1648),
    ],
    floor: 'deep',
    clar: 0.40,
  ),
  'river': _WaterPalette(
    sky: [Color(0xFF58B4F0), Color(0xFF86CBF5), Color(0xFFBFE5FA)],
    sun: 1,
    top: Color(0xFFB5E6FA),
    w: [
      Color(0xFF4AAEE6),
      Color(0xFF3C9AD6),
      Color(0xFF3287C6),
      Color(0xFF2A76B4),
    ],
    floor: 'gravel',
    clar: 0.90,
  ),
  'swamp': _WaterPalette(
    sky: [Color(0xFF5E7B3E), Color(0xFF7A9450), Color(0xFF98AE6A)],
    sun: 2,
    top: Color(0xFF9AB46C),
    w: [
      Color(0xFF5A7440),
      Color(0xFF4C6436),
      Color(0xFF3F552D),
      Color(0xFF334625),
    ],
    floor: 'mud',
    clar: 0.30,
  ),
};

const _floorPalettes = <String, ({Color b, Color t, Color s0, Color s1})>{
  'sand': (
    b: Color(0xFFD9C98F),
    t: Color(0xFFE8DBA6),
    s0: Color(0xFFC2AF74),
    s1: Color(0xFFB9A46A),
  ),
  'gravel': (
    b: Color(0xFF8A8580),
    t: Color(0xFFA39E98),
    s0: Color(0xFF6F6A66),
    s1: Color(0xFF9C9690),
  ),
  'mud': (
    b: Color(0xFF4A3B2A),
    t: Color(0xFF5C4A35),
    s0: Color(0xFF3A2E20),
    s1: Color(0xFF5E4C38),
  ),
  'deep': (
    b: Color(0xFF2A2F48),
    t: Color(0xFF363C5A),
    s0: Color(0xFF22263A),
    s1: Color(0xFF3A4060),
  ),
};

class _WaterCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final _WaterPalette _wp;
  late final ui.Picture _skyAndSun;
  late final ui.Picture _waterAndBanks;
  late final ui.Picture _waveCrests;
  late final ui.Picture _waveRipples;
  late final ui.Picture _aboveWater;
  late final double _x0;
  late final double _x1;
  late final double _clar;

  _WaterCompiled(this.spec) {
    final type = spec.waterType;
    _wp = _waterPalettes[type] ?? _waterPalettes['tropical']!;
    _clar = spec.waterClarity.clamp(0.0, 1.0);
    final wave = spec.wavesEnabled ? spec.waterWaveHeight.clamp(0.0, 1.0) : 0.0;
    final dp = type == 'deep';
    final r = _Rng(13);

    _skyAndSun = _recordPicture((c, p) {
      _rect(c, p, 0, 0, _sceneW, _sceneH, _wp.sky[2]);
      _bands(c, p, [
        (_wp.sky[0], 0, 12),
        (_wp.sky[1], 12, 10),
        (_wp.sky[2], 22, 10),
      ]);
      if (_wp.sun == 2) {
        _rect(c, p, 112, 7, 10, 10, const Color(0xFFE4E6B0), 0.50);
      }
      if (dp) {
        for (int i = 0; i < 14; i++) {
          _rect(
            c,
            p,
            r.nextInt(160).toDouble(),
            r.nextInt(24).toDouble(),
            1,
            1,
            const Color(0xFFDDE6FF),
            0.70,
          );
        }
        _rect(c, p, 116, 6, 8, 8, const Color(0xFFE8ECF5));
        _rect(c, p, 118, 8, 2, 2, const Color(0xFFC5CBD8));
        _rect(c, p, 121, 11, 1, 1, const Color(0xFFC5CBD8));
      }
      if (type == 'ocean') {
        final isl = _mix(const Color(0xFF5E9E48), _wp.sky[2], 0.60);
        _rect(c, p, 18, 28, 32, 3, isl);
        _rect(c, p, 24, 26, 16, 2, isl);
      }
    });

    double x0 = 0.0, x1 = _sceneW;
    _waterAndBanks = _recordPicture((c, p) {
      _rect(c, p, 0, 31, _sceneW, 12, _wp.w[0]);
      _rect(c, p, 0, 43, _sceneW, 12, _wp.w[1]);
      _rect(c, p, 0, 55, _sceneW, 12, _wp.w[2]);
      _rect(c, p, 0, 67, _sceneW, 13, _wp.w[3]);

      final f = _floorPalettes[_wp.floor]!;
      for (final (x, y, w) in const [
        (0.0, 71.0, 30.0),
        (30.0, 73.0, 36.0),
        (66.0, 72.0, 30.0),
        (96.0, 74.0, 30.0),
        (126.0, 71.0, 34.0),
      ]) {
        final yy = dp ? y + 5 : y;
        _rect(c, p, x, yy, w, _sceneH - yy, f.b);
        _rect(c, p, x, yy, w, 1, f.t);
      }
      for (int i = 0; i < 40; i++) {
        _rect(
          c,
          p,
          r.nextInt(160).toDouble(),
          (dp ? 78.0 : 74.0) + r.nextInt(dp ? 2 : 6),
          2,
          1,
          i % 2 == 0 ? f.s0 : f.s1,
        );
      }

      if (type == 'tropical') {
        _coral(c, p, 46, 72, const Color(0xFFE2508E), const Color(0xFFF58AB8));
        _coral(c, p, 84, 72, const Color(0xFFF2C94C), const Color(0xFFFFE38A));
        _coral(c, p, 100, 74, const Color(0xFF3D6BE8), const Color(0xFF7FA0F5));
        _seagrass(c, p, 58, 73);
        _seagrass(c, p, 94, 72);
        _seagrass(c, p, 30, 73);
      } else if (type == 'ocean') {
        _seagrass(c, p, 60, 73);
        _seagrass(c, p, 90, 72);
        _seagrass(c, p, 130, 71);
      } else if (type == 'river') {
        _seagrass(c, p, 48, 73);
        _seagrass(c, p, 70, 72);
        _seagrass(c, p, 84, 72);
        _seagrass(c, p, 104, 74);
        _rect(c, p, 60, 72, 6, 1, const Color(0xFFD9C98F));
        _rect(c, p, 92, 73, 8, 1, const Color(0xFFD9C98F));
      } else if (type == 'swamp') {
        _seagrass(c, p, 50, 73, const Color(0xFF3E5C22));
        _seagrass(c, p, 88, 72, const Color(0xFF3E5C22));
        _seagrass(c, p, 110, 74, const Color(0xFF3E5C22));
      }

      if (type == 'river') {
        for (final (x, t, w) in const [
          (0.0, 24.0, 14.0),
          (14.0, 27.0, 8.0),
          (22.0, 33.0, 6.0),
          (28.0, 40.0, 4.0),
          (128.0, 40.0, 4.0),
          (132.0, 33.0, 6.0),
          (138.0, 27.0, 8.0),
          (146.0, 24.0, 14.0),
        ]) {
          _colBlock(c, p, x, t, w, _grassPal, r);
        }
        x0 = 22.0;
        x1 = 138.0;
      } else if (type == 'swamp') {
        _colBlock(c, p, 0, 26, 18, _swampPal, r);
        _colBlock(c, p, 18, 30, 8, _swampPal, r);
        _colBlock(c, p, 144, 29, 16, _swampPal, r);
        x0 = 26.0;
        x1 = 144.0;
      } else if (type == 'tropical') {
        _colBlock(c, p, 112, 33, 6, _sandPal, r);
        _colBlock(c, p, 118, 28, 42, _sandPal, r);
        x1 = 118.0;
      }
    });
    _x0 = x0;
    _x1 = x1;

    final amp = 1 + (wave * 2.0).round();
    _waveCrests = _recordPicture((c, p) {
      for (int i = -16; i < 176; i += 16) {
        for (int k = 0; k < amp; k++) {
          _rect(c, p, i + 2.0 + k * 2, 30.0 - k, 12.0 - k * 4, 1, _wp.w[0]);
        }
        _rect(
          c,
          p,
          i + 2.0 + (amp - 1) * 2,
          30.0 - (amp - 1),
          12.0 - (amp - 1) * 4,
          1,
          _wp.top,
        );
      }
    });

    _waveRipples = _recordPicture((c, p) {
      for (int i = -16; i < 176; i += 16) {
        _rect(c, p, i + 6.0, 35, 6, 1, _wp.top, 0.50);
      }
    });

    _aboveWater = _recordPicture((c, p) {
      if (type == 'swamp') {
        _oak(
          c,
          p,
          9,
          26,
          l: const Color(0xFF4A6B2A),
          d: const Color(0xFF38521F),
          hl: const Color(0xFF5C8236),
          t: const Color(0xFF5A4430),
        );
        for (final (vx, len) in const [
          (1.0, 6.0),
          (4.0, 9.0),
          (15.0, 5.0),
          (19.0, 8.0),
        ]) {
          _rect(c, p, vx, 14, 1, len, const Color(0xFF3E5C22));
        }
      } else if (type == 'river') {
        for (final x in const [18.0, 20.0, 140.0]) {
          _rect(c, p, x, 17, 2, 10, const Color(0xFF7FC24A));
          _rect(c, p, x, 20, 2, 1, const Color(0xFF5E9E38));
          _rect(c, p, x, 24, 2, 1, const Color(0xFF5E9E38));
        }
        _flower(c, p, 5, 24, const Color(0xFFE23B3B), const Color(0xFF7A1E1E));
        _flower(c, p, 10, 24, const Color(0xFFFFD93B), const Color(0xFFE0A11C));
        _flower(
          c,
          p,
          153,
          24,
          const Color(0xFFE23B3B),
          const Color(0xFF7A1E1E),
        );
      } else if (type == 'tropical') {
        for (final x in const [124.0, 129.0]) {
          _rect(c, p, x, 18, 2, 10, const Color(0xFF7FC24A));
          _rect(c, p, x, 21, 2, 1, const Color(0xFF5E9E38));
          _rect(c, p, x, 25, 2, 1, const Color(0xFF5E9E38));
        }
      }
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    final type = spec.waterType;
    final dp = type == 'deep';

    canvas.drawPicture(_skyAndSun);

    // Sun pulse in sky
    if (_wp.sun == 1) {
      _rect(
        canvas,
        p,
        110,
        3,
        16,
        16,
        const Color(0xFFFFF6C8),
        0.22 * _pulseOp(t),
      );
      _rect(canvas, p, 113, 6, 10, 10, const Color(0xFFFFF3B5));
      _rect(canvas, p, 115, 8, 6, 6, const Color(0xFFFFFBE6));
    }

    // Clouds (.wdrift / .wdrift2)
    final clTop = dp
        ? const Color(0xFF33457E)
        : (type == 'swamp' ? const Color(0xFFB4C28E) : const Color(0xFFFFFFFF));
    final clUnder = dp
        ? const Color(0xFF283868)
        : (type == 'swamp' ? const Color(0xFF9DAE77) : const Color(0xFFD3E6F6));
    _cloud(
      canvas,
      p,
      12 + _driftX(t, 10.0, 6.0),
      6,
      26,
      top: clTop,
      under: clUnder,
    );
    _cloud(
      canvas,
      p,
      64 + _driftX(t, 14.0, 6.0, reverse: true),
      3,
      18,
      top: clTop,
      under: clUnder,
    );

    canvas.drawPicture(_waterAndBanks);

    // Animated kelp for ocean / deep
    if (type == 'ocean') {
      _drawKelp(canvas, p, 40, 73, 34, 0.0, t);
      _drawKelp(canvas, p, 47, 73, 24, -1.0, t);
      _drawKelp(canvas, p, 112, 74, 38, -0.7, t);
    } else if (dp) {
      _drawKelp(canvas, p, 30, 76, 46, 0.0, t);
      _drawKelp(canvas, p, 37, 76, 34, -1.2, t);
      _drawKelp(canvas, p, 120, 76, 50, -0.5, t);
      _drawKelp(canvas, p, 127, 76, 30, -1.7, t);
    }

    // Fish / squid
    if (type == 'tropical') {
      _sprite(
        canvas,
        p,
        -30.0 + 220.0 * _phase(t, 15.0),
        46,
        _fishTropical,
        const {
          'o': Color(0xFFF08A24),
          'w': Color(0xFFFFFFFF),
          'k': Color(0xFF1A1A1A),
        },
      );
      _sprite(
        canvas,
        p,
        -30.0 + 220.0 * _phase(t, 22.0, delay: -8.0),
        58,
        _fishTropical,
        const {
          'o': Color(0xFF3D8BE8),
          'w': Color(0xFFF2C94C),
          'k': Color(0xFF1A1A1A),
        },
      );
    } else if (type == 'ocean') {
      _sprite(
        canvas,
        p,
        -30.0 + 220.0 * _phase(t, 15.0, delay: -3.0),
        50,
        _fishCod,
        const {
          'c': Color(0xFFB9A27C),
          'd': Color(0xFF8C7656),
          'k': Color(0xFF1A1A1A),
        },
      );
    } else if (type == 'river') {
      _sprite(
        canvas,
        p,
        -30.0 + 220.0 * _phase(t, 15.0, delay: -5.0),
        52,
        _fishSalmon,
        const {
          's': Color(0xFFC2503C),
          'd': Color(0xFF8E3A2C),
          'k': Color(0xFF1A1A1A),
        },
      );
    } else if (dp) {
      final sqP = _phase(t, 5.0, alternate: true);
      final sqDy = -6.0 * Curves.easeInOut.transform(sqP);
      _sprite(
        canvas,
        p,
        92,
        44 + sqDy,
        const ['.kkk.', 'kkkkk', 'kwkwk', 'kkkkk', 'k.k.k', 'k.k.k', '.k.k.'],
        const {'k': Color(0xFF3A4C8E), 'w': Color(0xFFB4C4F0)},
      );
    }

    // .wbub bubbles (4s linear)
    for (final (x, y, d) in const [
      (44.0, 68.0, 0.0),
      (52.0, 64.0, -1.4),
      (104.0, 70.0, -2.2),
      (124.0, 66.0, -0.8),
    ]) {
      if (x > _x0 && x < _x1) {
        final bp = _phase(t, 4.0, delay: d);
        final op = bp < 0.1 ? bp / 0.1 : 1.0 - (bp - 0.1) / 0.9;
        _rect(
          canvas,
          p,
          x - bp,
          y - 40.0 * bp,
          2,
          2,
          const Color(0xFFCFF1FF),
          op,
        );
        _rect(
          canvas,
          p,
          x - bp,
          y - 40.0 * bp,
          1,
          1,
          const Color(0xFFFFFFFF),
          op,
        );
      }
    }

    // CLARITY veil
    final veilOp = (0.12 + (1.0 - _clar) * 0.75).clamp(0.0, 0.92);
    _rect(canvas, p, _x0, 33, _x1 - _x0, 47, _wp.w[3], veilOp);

    // Caustics / surface shimmer (.wshim)
    if (spec.causticsEnabled) {
      final ws = _shimOp(t);
      for (final (dx, y, w) in const [
        (8.0, 36.0, 6.0),
        (30.0, 39.0, 8.0),
        (60.0, 36.0, 5.0),
        (84.0, 40.0, 7.0),
      ]) {
        if (_x0 + dx + 8 < _x1) {
          _rect(canvas, p, _x0 + dx, y, w, 1, _wp.top, 0.35 * ws);
        }
      }
    }

    // WAVE HEIGHT crests clipped to open water
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(_x0, 0, _x1 - _x0, _sceneH));
    final w1 = spec.wavesEnabled ? -16.0 * _phase(t, 2.4) : 0.0;
    canvas.save();
    canvas.translate(w1, 0);
    canvas.drawPicture(_waveCrests);
    canvas.restore();

    _rect(canvas, p, 0, 31, _sceneW, 1, _wp.top);

    final w2 = spec.wavesEnabled ? -16.0 * _phase(t, 3.6, reverse: true) : 0.0;
    canvas.save();
    canvas.translate(w2, 0);
    canvas.drawPicture(_waveRipples);
    canvas.restore();
    canvas.restore();

    canvas.drawPicture(_aboveWater);

    // Swamp bobbing lily pads (.wbob 2.2s steps(2) alternate)
    if (type == 'swamp') {
      for (int i = 0; i < 3; i++) {
        const xs = [50.0, 82.0, 112.0];
        final bp = _phase(t, 2.2, delay: -i * 0.7, alternate: true);
        final dy = bp >= 0.5 ? 1.0 : 0.0;
        final x = xs[i];
        _rect(canvas, p, x, 30 + dy, 6, 1, const Color(0xFF3E7A26));
        _rect(canvas, p, x + 1, 29 + dy, 4, 1, const Color(0xFF4F9433));
        _rect(canvas, p, x + 2, 29 + dy, 1, 1, const Color(0xFF3E7A26));
      }
    }
  }

  @override
  void dispose() {
    _skyAndSun.dispose();
    _waterAndBanks.dispose();
    _waveCrests.dispose();
    _waveRipples.dispose();
    _aboveWater.dispose();
  }
}

// ── 8. COLOR ─────────────────────────────────────────────────────────────────

class _GradeSpec {
  final double sat, warm, bri, con, ta;
  final Color? tint;
  const _GradeSpec({
    required this.sat,
    required this.warm,
    required this.bri,
    required this.con,
    this.tint,
    this.ta = 0.0,
  });
}

class _MoodSpec {
  final List<Color> sky;
  final Color sun, core;
  final double sy;
  final bool snow, moon, stars;
  final _GradeSpec g;
  const _MoodSpec({
    required this.sky,
    required this.sun,
    required this.core,
    required this.sy,
    this.snow = false,
    this.moon = false,
    this.stars = false,
    required this.g,
  });
}

const _moods = <String, _MoodSpec>{
  'dynamic': _MoodSpec(
    sky: [
      Color(0xFF3E8EE0),
      Color(0xFF5AA3E6),
      Color(0xFF7DB9EE),
      Color(0xFFA7D2F3),
      Color(0xFFCBE6F8),
    ],
    sun: Color(0xFFFFE14A),
    core: Color(0xFFFFF6B0),
    sy: 8,
    g: _GradeSpec(sat: 1.05, warm: 0, bri: 1, con: 1),
  ),
  'vibrant': _MoodSpec(
    sky: [
      Color(0xFF7A2BD9),
      Color(0xFFA435C9),
      Color(0xFFD23FAE),
      Color(0xFFF05A8E),
      Color(0xFFFF8A6A),
    ],
    sun: Color(0xFFFFC83A),
    core: Color(0xFFFFE88A),
    sy: 28,
    g: _GradeSpec(
      sat: 1.4,
      warm: 0.2,
      bri: 1,
      con: 1.12,
      tint: Color(0xFFFF4FA0),
      ta: 0.14,
    ),
  ),
  'savanna': _MoodSpec(
    sky: [
      Color(0xFFB5611C),
      Color(0xFFD3832A),
      Color(0xFFE9A23E),
      Color(0xFFF4C063),
      Color(0xFFFADB94),
    ],
    sun: Color(0xFFFFE680),
    core: Color(0xFFFFF6C8),
    sy: 26,
    g: _GradeSpec(
      sat: 1,
      warm: 0.45,
      bri: 1,
      con: 1.02,
      tint: Color(0xFFF0A040),
      ta: 0.16,
    ),
  ),
  'frost': _MoodSpec(
    sky: [
      Color(0xFF4A60B2),
      Color(0xFF6C84C8),
      Color(0xFF97ACDD),
      Color(0xFFC1D0EE),
      Color(0xFFE1E9F7),
    ],
    sun: Color(0xFFE8EEFF),
    core: Color(0xFFFFFFFF),
    sy: 16,
    snow: true,
    g: _GradeSpec(
      sat: 0.6,
      warm: -0.35,
      bri: 1.06,
      con: 0.98,
      tint: Color(0xFFCFE0FF),
      ta: 0.22,
    ),
  ),
  'moody': _MoodSpec(
    sky: [
      Color(0xFF0A0F22),
      Color(0xFF121934),
      Color(0xFF1B2444),
      Color(0xFF242E50),
      Color(0xFF2E395C),
    ],
    sun: Color(0xFFE8ECF5),
    core: Color(0xFFFFFFFF),
    sy: 8,
    moon: true,
    stars: true,
    g: _GradeSpec(
      sat: 0.55,
      warm: -0.25,
      bri: 0.55,
      con: 1.1,
      tint: Color(0xFF2A3A6A),
      ta: 0.28,
    ),
  ),
};

Color _grade(Color col, _GradeSpec g) {
  double r = ((col.r * 255.0).round() & 0xff) / 255.0;
  double gr = ((col.g * 255.0).round() & 0xff) / 255.0;
  double b = ((col.b * 255.0).round() & 0xff) / 255.0;
  final l = 0.299 * r + 0.587 * gr + 0.114 * b;
  r = l + (r - l) * g.sat;
  gr = l + (gr - l) * g.sat;
  b = l + (b - l) * g.sat;
  r += g.warm * 0.08;
  gr += g.warm * 0.02;
  b -= g.warm * 0.08;
  if (g.tint != null) {
    final tr = ((g.tint!.r * 255.0).round() & 0xff) / 255.0;
    final tg = ((g.tint!.g * 255.0).round() & 0xff) / 255.0;
    final tb = ((g.tint!.b * 255.0).round() & 0xff) / 255.0;
    r += (tr - r) * g.ta;
    gr += (tg - gr) * g.ta;
    b += (tb - b) * g.ta;
  }
  r = (r * g.bri - 0.5) * g.con + 0.5;
  gr = (gr * g.bri - 0.5) * g.con + 0.5;
  b = (b * g.bri - 0.5) * g.con + 0.5;
  return Color.fromARGB(
    255,
    (r * 255.0).round().clamp(0, 255),
    (gr * 255.0).round().clamp(0, 255),
    (b * 255.0).round().clamp(0, 255),
  );
}

class _ColorCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final _MoodSpec _m;
  late final List<Color> _sky;
  late final Color _sunCol;
  late final Color _coreCol;
  late final Color _wc;
  late final ui.Picture _skyLayer;
  late final ui.Picture _terrainLayer;
  late final List<(double x, double y, int idx)> _twStars = [];

  _ColorCompiled(this.spec) {
    _m = _moods[spec.mood] ?? _moods['dynamic']!;
    final r = _Rng(31);
    final kw = ((6500.0 - spec.kelvin) / 3500.0).clamp(-1.0, 1.0) * 0.5;
    final sat = spec.saturation.clamp(0.0, 2.5);
    final g = _GradeSpec(
      sat: _m.g.sat * sat,
      warm: _m.g.warm + kw,
      bri: _m.g.bri * spec.gainMul.clamp(0.4, 2.0),
      con: _m.g.con * spec.contrastMul.clamp(0.4, 2.0),
      tint: _m.g.tint,
      ta: _m.g.ta,
    );
    Color c(Color h) => _grade(h, g);
    Color cs(Color h) =>
        _grade(h, _GradeSpec(sat: sat, warm: kw, bri: 1.0, con: 1.0));

    _sky = _m.sky.map(cs).toList();
    final hz = _sky[4];
    final sy = _m.sy;
    const sn = Color(0xFFF2F6FC);
    _sunCol = cs(_m.sun);
    _coreCol = cs(_m.core);
    _wc = c(const Color(0xFF3F76E4));

    _skyLayer = _recordPicture((cv, p) {
      _rect(cv, p, 0, 0, _sceneW, _sceneH, hz);
      _bands(cv, p, [
        (_sky[0], 0, 11),
        (_sky[1], 11, 11),
        (_sky[2], 22, 11),
        (_sky[3], 33, 11),
        (_sky[4], 44, 14),
      ]);
      if (_m.stars) {
        for (int i = 0; i < 22; i++) {
          final sx = r.nextInt(160).toDouble();
          final syy = r.nextInt(34).toDouble();
          if (i % 3 != 0) {
            _rect(cv, p, sx, syy, 1, 1, const Color(0xFFDDE6FF), 0.80);
          } else {
            _twStars.add((sx, syy, i));
          }
        }
      }
      if (_m.moon) {
        _rect(cv, p, 70, sy, 12, 12, const Color(0xFFE8ECF5));
        _rect(cv, p, 72, sy + 2, 3, 3, const Color(0xFFC5CBD8));
        _rect(cv, p, 77, sy + 6, 2, 2, const Color(0xFFC5CBD8));
        _rect(cv, p, 73, sy + 8, 1, 1, const Color(0xFFC5CBD8));
      } else {
        _rect(cv, p, 69, sy + 1, 14, 14, _sunCol);
        _rect(cv, p, 72, sy + 4, 8, 8, _coreCol);
      }
    });

    _terrainLayer = _recordPicture((cv, p) {
      final farC = _mix(c(const Color(0xFF6E9A6A)), hz, 0.60);
      final farT = _m.snow ? sn : _mix(c(const Color(0xFF8CB884)), hz, 0.60);
      for (final (x, y, w) in const [
        (0.0, 42.0, 18.0),
        (14.0, 39.0, 16.0),
        (28.0, 41.0, 14.0),
        (40.0, 37.0, 18.0),
        (56.0, 40.0, 14.0),
        (68.0, 43.0, 12.0),
        (78.0, 41.0, 14.0),
        (90.0, 38.0, 16.0),
        (104.0, 40.0, 14.0),
        (116.0, 36.0, 18.0),
        (132.0, 40.0, 14.0),
        (144.0, 42.0, 16.0),
      ]) {
        _rect(cv, p, x, y, w, 58 - y, farC);
        _rect(cv, p, x, y, w, 1, farT);
      }

      final midC = _mix(c(const Color(0xFF5E9E48)), hz, 0.30);
      final midT = _m.snow ? sn : _mix(c(const Color(0xFF79CC5A)), hz, 0.30);
      final trC = _mix(c(const Color(0xFF2F6B3A)), hz, 0.40);
      for (final (x, y, w) in const [
        (0.0, 48.0, 30.0),
        (26.0, 46.0, 22.0),
        (44.0, 49.0, 12.0),
        (108.0, 48.0, 14.0),
        (118.0, 45.0, 24.0),
        (138.0, 47.0, 22.0),
      ]) {
        _rect(cv, p, x, y, w, 58 - y, midC);
        _rect(cv, p, x, y, w, 1, midT);
      }
      for (final (x, y) in const [
        (34.0, 46.0),
        (40.0, 46.0),
        (124.0, 45.0),
        (130.0, 45.0),
        (148.0, 47.0),
      ]) {
        _rect(cv, p, x - 1, y - 4, 3, 4, trC);
        _rect(cv, p, x, y - 5, 1, 1, _m.snow ? sn : trC);
      }

      _rect(
        cv,
        p,
        0,
        56,
        _sceneW,
        2,
        _mix(c(const Color(0xFF4E8F3C)), hz, 0.35),
      );
      _rect(cv, p, 0, 58, _sceneW, 22, _wc);
      _rect(cv, p, 0, 58, _sceneW, 2, _mix(_wc, hz, 0.50));
      _rect(cv, p, 0, 68, _sceneW, 12, c(const Color(0xFF3466CF)));
      if (_m.snow) {
        _rect(cv, p, 56, 58, 64, 2, const Color(0xFFDCE8F6));
        _rect(cv, p, 70, 60, 22, 1, const Color(0xFFC6D8EE));
        _rect(cv, p, 96, 59, 1, 1, const Color(0xFFB4C8E2));
      }

      final gp = _m.snow
          ? _ColPal(
              sn,
              const Color(0xFFFFFFFF),
              c(const Color(0xFF8A5A2E)),
              c(const Color(0xFF6F4523)),
              c(const Color(0xFFA26C3B)),
            )
          : _ColPal(
              c(const Color(0xFF5FB548)),
              c(const Color(0xFF79CC5A)),
              c(const Color(0xFF8A5A2E)),
              c(const Color(0xFF6F4523)),
              c(const Color(0xFFA26C3B)),
            );
      for (final (x, t, w) in const [
        (0.0, 56.0, 46.0),
        (46.0, 59.0, 8.0),
        (54.0, 63.0, 6.0),
        (144.0, 60.0, 6.0),
        (150.0, 57.0, 10.0),
      ]) {
        _colBlock(cv, p, x, t, w, gp, r);
      }
      _oak(
        cv,
        p,
        22,
        56,
        l: c(const Color(0xFF4E9F2E)),
        d: c(const Color(0xFF3A7B21)),
        hl: c(const Color(0xFF74C94C)),
        t: c(const Color(0xFF6E4B2A)),
      );
      for (final x in const [49.0, 52.0]) {
        _rect(cv, p, x, 49, 2, 10, c(const Color(0xFF7FC24A)));
        _rect(cv, p, x, 52, 2, 1, c(const Color(0xFF5E9E38)));
        _rect(cv, p, x, 56, 2, 1, c(const Color(0xFF5E9E38)));
      }
      if (_m.snow) {
        _rect(cv, p, 16, 31, 15, 1, sn);
        _rect(cv, p, 14, 34, 2, 1, sn);
        _rect(cv, p, 31, 34, 2, 1, sn);
      } else {
        _flower(
          cv,
          p,
          8,
          56,
          c(const Color(0xFFE23B3B)),
          c(const Color(0xFF7A1E1E)),
        );
        _flower(
          cv,
          p,
          38,
          56,
          c(const Color(0xFFFFD93B)),
          c(const Color(0xFFE0A11C)),
        );
        _flower(
          cv,
          p,
          154,
          57,
          c(const Color(0xFFE23B3B)),
          c(const Color(0xFF7A1E1E)),
        );
        for (final x in const [4.0, 34.0, 42.0]) {
          _rect(cv, p, x, 54, 1, 2, c(const Color(0xFF7DD04B)));
          _rect(cv, p, x + 2, 55, 1, 1, c(const Color(0xFF7DD04B)));
        }
      }
      if (_m.moon) {
        _rect(cv, p, 0, 0, _sceneW, _sceneH, const Color(0xFF05070F), 0.18);
      }
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_skyLayer);

    for (final (sx, syy, idx) in _twStars) {
      _rect(
        canvas,
        p,
        sx,
        syy,
        1,
        1,
        const Color(0xFFFFFFFF),
        _ctwOp(t, delay: -idx * 0.3),
      );
    }

    final pulse = _pulseOp(t);
    final sy = _m.sy;
    if (_m.moon) {
      _rect(
        canvas,
        p,
        66,
        sy - 4,
        20,
        20,
        const Color(0xFFC9D4F0),
        0.12 * pulse,
      );
    } else {
      _rect(canvas, p, 63, sy - 5, 26, 26, _sunCol, 0.18 * pulse);
      _rect(canvas, p, 66, sy - 2, 20, 20, _sunCol, 0.25 * pulse);
    }

    final cc = _m.moon
        ? const Color(0xFF28324F)
        : _mix(const Color(0xFFFFFFFF), _sky[3], 0.30);
    final cu = _mix(cc, _sky[2], 0.40);
    _cloud(canvas, p, 14 + _driftX(t, 10.0, 6.0), 10, 26, top: cc, under: cu);
    _cloud(
      canvas,
      p,
      116 + _driftX(t, 14.0, 6.0, reverse: true),
      17,
      24,
      top: cc,
      under: cu,
    );

    canvas.drawPicture(_terrainLayer);

    // Water shimmer
    final rc = _m.moon ? const Color(0xFFE8ECF5) : _coreCol;
    final ws1 = _shimOp(t);
    for (final (y, w) in const [
      (61.0, 12.0),
      (64.0, 10.0),
      (67.0, 8.0),
      (70.0, 6.0),
      (73.0, 4.0),
    ]) {
      _rect(canvas, p, 76.0 - w / 2.0, y, w, 1, rc, 0.70 * ws1);
    }
    final ws2 = _shimOp(t, delay: -1.0);
    final glCol = _mix(_wc, const Color(0xFFFFFFFF), 0.35);
    for (final (x, y, w) in const [
      (100.0, 63.0, 6.0),
      (124.0, 70.0, 8.0),
      (90.0, 74.0, 5.0),
      (136.0, 64.0, 5.0),
    ]) {
      _rect(canvas, p, x, y, w, 1, glCol, 0.60 * ws2);
    }

    if (_m.moon) {
      const ff = [(12.0, 44.0), (30.0, 40.0), (40.0, 48.0), (8.0, 50.0)];
      for (int i = 0; i < ff.length; i++) {
        _rect(
          canvas,
          p,
          ff[i].$1,
          ff[i].$2,
          1,
          1,
          const Color(0xFFFFE58A),
          _ctwOp(t, delay: -i * 0.6),
        );
      }
    }
  }

  @override
  void dispose() {
    _skyLayer.dispose();
    _terrainLayer.dispose();
  }
}

// ── 9. BIOMES ────────────────────────────────────────────────────────────────

class _BiomesCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _skyLayer;
  late final ui.Picture _worldLayer;
  late final ui.Picture _snowFlakes;
  late final ui.Picture? _focusOverlay;
  late final ui.Picture? _extraPrecip;

  static const _zones = <String, double>{
    'snowy': 0.0,
    'plains': 32.0,
    'desert': 64.0,
    'jungle': 96.0,
    'ocean': 128.0,
  };

  _BiomesCompiled(this.spec) {
    _skyLayer = _recordPicture((c, p) {
      _rect(c, p, 0, 0, _sceneW, _sceneH, const Color(0xFFB9DDF6));
      _bands(c, p, const [
        (Color(0xFF3D8BE0), 0, 12),
        (Color(0xFF4E99E5), 12, 12),
        (Color(0xFF63A8EA), 24, 10),
        (Color(0xFF7DB9EE), 34, 8),
        (Color(0xFF9ACBF2), 42, 8),
        (Color(0xFFB9DDF6), 50, 8),
      ]);
      _rect(c, p, 119, 7, 10, 10, const Color(0xFFFFF3B5));
      _rect(c, p, 121, 9, 6, 6, const Color(0xFFFFFBE6));
    });

    _worldLayer = _recordPicture((c, p) {
      final r = _Rng(77);
      for (final (x, y, w) in _mtn) {
        _rect(
          c,
          p,
          x,
          y + 8,
          w,
          52 - y - 8,
          _mix(const Color(0xFF7C838C), const Color(0xFFB9DDF6), 0.55),
        );
        if (x < 40) {
          _rect(c, p, x, y + 8, w, 2, const Color(0xFFF4F8FC));
        }
      }

      // Snowy
      _colBlock(
        c,
        p,
        0,
        52,
        32,
        const _ColPal(
          Color(0xFFF4F8FC),
          Color(0xFFFFFFFF),
          Color(0xFF8A5A2E),
          Color(0xFF6F4523),
          Color(0xFFA26C3B),
        ),
        r,
      );
      _spruce(c, p, 16, 52, 1, snow: true);

      // Plains
      _colBlock(c, p, 32, 54, 32, _grassPal, r);
      _oak(c, p, 44, 54);
      _flower(c, p, 58, 54, const Color(0xFFE23B3B), const Color(0xFF7A1E1E));
      _flower(c, p, 35, 54, const Color(0xFFFFD93B), const Color(0xFFE0A11C));
      _flower(c, p, 61, 54, const Color(0xFFFFD93B), const Color(0xFFE0A11C));

      // Desert
      _colBlock(c, p, 64, 55, 32, _sandPal, r);
      _rect(c, p, 74, 41, 4, 14, const Color(0xFF4E8A2E));
      _rect(c, p, 74, 41, 1, 14, const Color(0xFF3E7024));
      _rect(c, p, 77, 41, 1, 14, const Color(0xFF62A23E));
      _rect(c, p, 74, 40, 4, 1, const Color(0xFF5E9E3A));
      _rect(c, p, 73, 45, 1, 1, const Color(0xFF2E5A1C));
      _rect(c, p, 78, 49, 1, 1, const Color(0xFF2E5A1C));
      _rect(c, p, 73, 52, 1, 1, const Color(0xFF2E5A1C));
      _rect(c, p, 88, 48, 3, 7, const Color(0xFF4E8A2E));
      _rect(c, p, 88, 48, 1, 7, const Color(0xFF3E7024));
      _rect(c, p, 82, 52, 1, 3, const Color(0xFF8A6436));
      _rect(c, p, 81, 51, 1, 1, const Color(0xFF8A6436));
      _rect(c, p, 83, 50, 1, 2, const Color(0xFF8A6436));
      _rect(c, p, 80, 53, 1, 1, const Color(0xFF8A6436));

      // Jungle
      _colBlock(
        c,
        p,
        96,
        52,
        32,
        const _ColPal(
          Color(0xFF4FC03A),
          Color(0xFF6BD650),
          Color(0xFF8A5A2E),
          Color(0xFF6F4523),
          Color(0xFFA26C3B),
        ),
        r,
      );
      _rect(c, p, 109, 24, 4, 28, const Color(0xFF5A4A2A));
      _rect(c, p, 109, 24, 1, 28, const Color(0xFF4A3C22));
      _rect(c, p, 111, 30, 1, 3, const Color(0xFF4A3C22));
      _rect(c, p, 110, 40, 1, 3, const Color(0xFF4A3C22));
      _rect(c, p, 113, 34, 2, 3, const Color(0xFFB86A2A));
      _rect(c, p, 98, 16, 28, 10, const Color(0xFF2E9A2A));
      _rect(c, p, 102, 12, 20, 4, const Color(0xFF2E9A2A));
      _rect(c, p, 98, 24, 28, 2, const Color(0xFF1F7A1F));
      _rect(c, p, 98, 16, 3, 8, const Color(0xFF1F7A1F));
      _rect(c, p, 112, 12, 8, 2, const Color(0xFF4FC03A));
      _rect(c, p, 118, 16, 6, 4, const Color(0xFF4FC03A));
      for (final (x, y, l) in const [
        (100.0, 26.0, 6.0),
        (105.0, 26.0, 4.0),
        (121.0, 26.0, 7.0),
        (124.0, 26.0, 3.0),
      ]) {
        _rect(c, p, x, y, 1, l, const Color(0xFF2E7A1E));
      }
      _rect(c, p, 98, 48, 6, 4, const Color(0xFF2E9A2A));
      _rect(c, p, 122, 48, 6, 4, const Color(0xFF2E9A2A));

      // Ocean
      _colBlock(c, p, 128, 56, 4, _sandPal, r);
      _rect(c, p, 132, 56, 28, 24, const Color(0xFF3F76E4));
      _rect(c, p, 132, 56, 28, 1, const Color(0xFF7FB0F0));
      _rect(c, p, 132, 66, 28, 14, const Color(0xFF3466CF));
    });

    _snowFlakes = _recordPicture((c, p) {
      final q = _Rng(3);
      final pts = <(int, int)>[];
      for (int i = 0; i < 10; i++) {
        pts.add((1 + q.nextInt(29), q.nextInt(40)));
      }
      for (final ty in const [-40, 0, 40]) {
        for (final (x, y) in pts) {
          _rect(
            c,
            p,
            x.toDouble(),
            (y + ty).toDouble(),
            1,
            1,
            const Color(0xFFFFFFFF),
            0.85,
          );
        }
      }
    });

    final focusX = spec.biomeFocus != null ? _zones[spec.biomeFocus!] : null;
    if (focusX != null) {
      _focusOverlay = _recordPicture((c, p) {
        for (final zx in _zones.values) {
          if (zx != focusX) {
            _rect(c, p, zx, 0, 32, _sceneH, const Color(0xFF0A0F18), 0.55);
          }
        }
        const g = Color(0xFF22C55E);
        _rect(c, p, focusX, 0, 32, 1, g);
        _rect(c, p, focusX, 79, 32, 1, g);
        _rect(c, p, focusX, 0, 1, _sceneH, g);
        _rect(c, p, focusX + 31, 0, 1, _sceneH, g);
      });
    } else {
      _focusOverlay = null;
    }

    if (spec.precipitationType != 'none' && spec.precipitationDensity > 0.01) {
      final pCol = switch (spec.precipitationType) {
        'blue_spores' => const Color(0xFF38BDF8),
        'red_spores' => const Color(0xFFF87171),
        'white_ash' => const Color(0xFFF8FAFC),
        _ => const Color(0xFF94A3B8),
      };
      final count = (spec.precipitationDensity * 24).round().clamp(4, 24);
      final q = _Rng(91);
      final xStart = focusX ?? 0.0;
      final xSpan = focusX != null ? 30 : 158;
      _extraPrecip = _recordPicture((c, p) {
        final pts = <(int, int)>[];
        for (int i = 0; i < count; i++) {
          pts.add((xStart.round() + 1 + q.nextInt(xSpan), q.nextInt(40)));
        }
        for (final ty in const [-40, 0, 40]) {
          for (final (x, y) in pts) {
            _rect(c, p, x.toDouble(), (y + ty).toDouble(), 1, 1, pCol, 0.85);
          }
        }
      });
    } else {
      _extraPrecip = null;
    }
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_skyLayer);

    // Sun pulse + clouds
    _rect(
      canvas,
      p,
      116,
      4,
      16,
      16,
      const Color(0xFFFFF6C8),
      0.20 * _pulseOp(t),
    );
    _cloud(canvas, p, 40 + _driftX(t, 10.0, 6.0), 8, 24);
    _cloud(canvas, p, 92 + _driftX(t, 14.0, 6.0, reverse: true), 14, 20);

    canvas.drawPicture(_worldLayer);

    // Ocean shimmer
    final ws = _shimOp(t);
    _rect(canvas, p, 136, 60, 5, 1, const Color(0xFF9CC4F5), ws);
    _rect(canvas, p, 148, 63, 6, 1, const Color(0xFF9CC4F5), ws);
    _rect(canvas, p, 140, 70, 4, 1, const Color(0xFF7FA8E8), ws);

    // Falling snow over snowy biome (.bsnow 3s linear)
    final snDy = 40.0 * _phase(t, 3.0);
    canvas.save();
    canvas.translate(0, snDy);
    canvas.drawPicture(_snowFlakes);
    canvas.restore();

    if (_extraPrecip != null) {
      final pDy = 40.0 * _phase(t, 3.4);
      canvas.save();
      canvas.translate(0, pDy);
      canvas.drawPicture(_extraPrecip);
      canvas.restore();
    }

    if (_focusOverlay != null) {
      canvas.drawPicture(_focusOverlay);
    }
  }

  @override
  void dispose() {
    _skyLayer.dispose();
    _worldLayer.dispose();
    _snowFlakes.dispose();
    _focusOverlay?.dispose();
    _extraPrecip?.dispose();
  }
}

// ── 10. SURFACE ──────────────────────────────────────────────────────────────

class _SurfaceCompiled extends _CompiledScene {
  final PiglixSceneSpec spec;
  late final ui.Picture _skyLayer;
  late final ui.Picture _floorAndBlocks;
  late final double _k;

  static const _bx = [22.0, 64.0, 106.0];

  _SurfaceCompiled(this.spec) {
    _k = spec.shininess.clamp(0.0, 1.0);
    final metal = spec.metalness.clamp(0.0, 1.0);
    final emissive = spec.emissive.clamp(0.0, 1.0);
    final subsurface = spec.subsurface.clamp(0.0, 1.0);

    _skyLayer = _recordPicture((c, p) {
      _rect(c, p, 0, 0, _sceneW, _sceneH, const Color(0xFFA7D2F3));
      _bands(c, p, const [
        (Color(0xFF3D8BE0), 0, 14),
        (Color(0xFF5AA3E6), 14, 14),
        (Color(0xFF7DB9EE), 28, 14),
        (Color(0xFFA7D2F3), 42, 12),
      ]);
      _rect(c, p, 134, 4, 12, 12, const Color(0xFFFFF3B5));
      _rect(c, p, 137, 7, 6, 6, const Color(0xFFFFFBE6));
    });

    final bakedBlocks = <(double bx, List<Color> grid)>[];
    final r = _Rng(55);
    void bakeBlock(
      double bx,
      void Function(void Function(double, double, double, double, Color)) fn,
    ) {
      final grid = List<Color>.filled(256, const Color(0xFF000000));
      fn((x, y, w, h, col) {
        Color finalCol = col;
        if (metal > 0.01) {
          finalCol = _mix(finalCol, const Color(0xFFE2E8F0), metal * 0.25);
        }
        if (emissive > 0.01) {
          finalCol = _mix(finalCol, const Color(0xFFFDE047), emissive * 0.35);
        }
        final x0 = x.round().clamp(0, 16);
        final y0 = y.round().clamp(0, 16);
        final x1 = (x + w).round().clamp(0, 16);
        final y1 = (y + h).round().clamp(0, 16);
        for (int gy = y0; gy < y1; gy++) {
          for (int gx = x0; gx < x1; gx++) {
            grid[gy * 16 + gx] = finalCol;
          }
        }
      });
      bakedBlocks.add((bx, grid));
    }

    bakeBlock(22, (P) {
      P(0, 0, 16, 16, const Color(0xFFB8945F));
      for (int y = 0; y < 16; y += 4) {
        P(0, y.toDouble(), 16, 1, const Color(0xFFC9A672));
        P(0, y + 3.0, 16, 1, const Color(0xFF7E6239));
        P(
          (y ~/ 4) % 2 != 0 ? 4.0 : 11.0,
          y.toDouble(),
          1,
          3,
          const Color(0xFF7E6239),
        );
      }
      for (int i = 0; i < 10; i++) {
        P(
          r.nextInt(15).toDouble(),
          1.0 + r.nextInt(2) + 4 * r.nextInt(4),
          2,
          1,
          const Color(0xFFA07A45),
        );
      }
    });

    bakeBlock(64, (P) {
      P(0, 0, 16, 16, const Color(0xFF7D7D7D));
      for (int i = 0; i < 40; i++) {
        P(
          r.nextInt(15).toDouble(),
          r.nextInt(16).toDouble(),
          1.0 + r.nextInt(2),
          1,
          r.next() < 0.5 ? const Color(0xFF6A6A6A) : const Color(0xFF8F8F8F),
        );
      }
    });

    bakeBlock(106, (P) {
      P(0, 0, 16, 16, const Color(0xFFD8D8D8));
      P(0, 0, 16, 1, const Color(0xFFF0F0F0));
      P(0, 0, 1, 16, const Color(0xFFEAEAEA));
      P(0, 15, 16, 1, const Color(0xFFA9A9A9));
      P(15, 0, 1, 16, const Color(0xFFB4B4B4));
      P(1, 7, 14, 1, const Color(0xFFC4C4C4));
      P(1, 8, 14, 1, const Color(0xFFE6E6E6));
      P(7, 1, 1, 6, const Color(0xFFC4C4C4));
      P(7, 9, 1, 6, const Color(0xFFC4C4C4));
      P(2, 2, 1, 1, const Color(0xFFFFFFFF));
    });

    _floorAndBlocks = _recordPicture((c, p) {
      // Polished stone floor
      _rect(c, p, 0, 54, _sceneW, 26, const Color(0xFF8E9196));
      _rect(c, p, 0, 54, _sceneW, 1, const Color(0xFFA6A9AE));
      for (int x = 0; x < 160; x += 16) {
        _rect(c, p, x.toDouble(), 54, 1, 26, const Color(0xFF76797E));
      }
      _rect(c, p, 0, 63, _sceneW, 1, const Color(0xFF76797E));
      _rect(c, p, 0, 72, _sceneW, 1, const Color(0xFF76797E));

      // Block floor shadows
      for (final x in _bx) {
        _rect(c, p, x - 8, 54, 34, 3, const Color(0xFF000000), 0.22);
      }

      // Mirror reflection using flattened non-overlapping pre-tinted paints
      // (visually equivalent to saveLayer composite without an offscreen layer).
      if (_k > 0.005) {
        final refAlpha = _k * 0.55;
        c.save();
        c.clipRect(const Rect.fromLTWH(0, 54, _sceneW, 26));
        for (final entry in bakedBlocks) {
          final bx = entry.$1;
          final grid = entry.$2;
          for (int gy = 3; gy < 16; gy++) {
            final ry = 54.0 + (15 - gy) * 2.0;
            for (int gx = 0; gx < 16; gx++) {
              _rect(
                c,
                p,
                bx + gx * 2.0,
                ry,
                2.0,
                2.0,
                grid[gy * 16 + gx],
                refAlpha,
              );
            }
          }
        }
        c.restore();
      }

      // Blocks (drawn directly from baked opaque 16x16 texels)
      for (final entry in bakedBlocks) {
        final bx = entry.$1;
        final grid = entry.$2;
        for (int gy = 0; gy < 16; gy++) {
          for (int gx = 0; gx < 16; gx++) {
            _rect(
              c,
              p,
              bx + gx * 2.0,
              22.0 + gy * 2.0,
              2.0,
              2.0,
              grid[gy * 16 + gx],
            );
          }
        }
      }

      // Specular corner/edge highlights + optional subsurface edge
      for (final x in _bx) {
        _rect(c, p, x, 22, 32, 2, const Color(0xFFFFFFFF), _k * 0.55);
        _rect(c, p, x, 22, 2, 32, const Color(0xFFFFFFFF), _k * 0.30);
        _rect(c, p, x + 22, 25, 6, 4, const Color(0xFFFFFFFF), _k * 0.50);
        if (subsurface > 0.02) {
          _rect(c, p, x, 50, 32, 4, const Color(0xFFFB7185), subsurface * 0.35);
        }
      }

      _rect(c, p, 0, 56, _sceneW, 1, const Color(0xFFFFFFFF), _k * 0.35);
    });
  }

  @override
  void paint(Canvas canvas, double t) {
    final p = _crispPaint();
    canvas.drawPicture(_skyLayer);

    // Drifting cloud (.wdrift)
    _cloud(canvas, p, 10 + _driftX(t, 10.0, 6.0), 8, 24);

    canvas.drawPicture(_floorAndBlocks);

    // Specular sweep (.ssweep 3.8s ease-in-out infinite: 0..60% => -10..220, 60..100% => 220)
    if (_k > 0.005) {
      final sp = _phase(t, 3.8);
      final sx = sp < 0.60
          ? -10.0 + 230.0 * Curves.easeInOut.transform(sp / 0.60)
          : 220.0;

      canvas.save();
      final clip = Path();
      for (final x in _bx) {
        clip.addRect(Rect.fromLTWH(x, 22, 32, 32));
      }
      canvas.clipPath(clip);
      p.color = const Color(0xFFFFFFFF).withValues(alpha: _k * 0.60);
      canvas.translate(sx, 0);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(10, 0)
          ..lineTo(-22, 80)
          ..lineTo(-32, 80)
          ..close(),
        p,
      );
      canvas.restore();
    }
  }

  @override
  void dispose() {
    _skyLayer.dispose();
    _floorAndBlocks.dispose();
  }
}

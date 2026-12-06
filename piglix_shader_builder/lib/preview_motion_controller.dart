import 'dart:async';
import 'dart:ui' show FlutterView;
import 'package:flutter/widgets.dart';

/// UI-level performance tier for editor live-preview animations.
///
/// Note: [performance_tiers.dart] only configures exported `.mcpack` files;
/// this enum governs editor preview tickers on the user's device.
enum PreviewUiTier {
  /// Static previews (0 fps repeating ticker).
  low,

  /// Capped at 30 fps (33 ms frame interval).
  mid,

  /// Full 60 fps (or display vsync) previews.
  high,
}

/// Detects a device's [PreviewUiTier] from display pixel count & DPR.
PreviewUiTier detectPreviewUiTier(BuildContext? context) {
  final FlutterView? view = context != null
      ? View.maybeOf(context)
      : WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view == null) return PreviewUiTier.mid;

  final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 1.0;
  final physicalSize = view.physicalSize;
  final physicalPixels = physicalSize.width * physicalSize.height;
  final shortestDp = physicalSize.shortestSide / dpr;

  if (shortestDp < 340 || (dpr <= 1.5 && physicalPixels < 700000)) {
    return PreviewUiTier.low;
  }
  if (dpr <= 2.25 && physicalPixels < 2100000) {
    return PreviewUiTier.mid;
  }
  return PreviewUiTier.high;
}

/// Coordinates "animate only when idle" behavior for all editor preview banners.
///
/// Pauses preview tickers whenever:
/// - a slider is actively dragged (`beginDrag` until `endDrag` + 500ms idle)
/// - tabs are sliding (`indexIsChanging`)
/// - the preview belongs to an off-screen tab
/// - the app is backgrounded (`!isAppResumed`)
/// - OS reduce-motion / animator-scale-off is active (`reduceMotion`)
/// - UI tier is [PreviewUiTier.low]
class PreviewMotionController extends ChangeNotifier {
  static const Duration dragIdleDelay = Duration(milliseconds: 500);

  PreviewUiTier _tier;
  int _activeTab;
  bool _isDragging = false;
  bool _isDragCoolingDown = false;
  bool _isTabAnimating = false;
  bool _isAppResumed = true;
  bool _reduceMotion = false;
  final bool allowInTests;
  Timer? _dragIdleTimer;
  bool _disposed = false;

  PreviewMotionController({
    PreviewUiTier uiTier = PreviewUiTier.high,
    int initialTab = 0,
    this.allowInTests = false,
  }) : _tier = uiTier,
       _activeTab = initialTab;

  PreviewUiTier get uiTier => _tier;
  int get activeTab => _activeTab;
  bool get isDragging => _isDragging;
  bool get isDragCoolingDown => _isDragCoolingDown;
  bool get isTabAnimating => _isTabAnimating;
  bool get isAppResumed => _isAppResumed;
  bool get reduceMotion => _reduceMotion;

  /// Target frame interval in milliseconds for throttled tickers (`0` for 60fps,
  /// `33` for 30fps cap on [PreviewUiTier.mid]).
  int get minFrameIntervalMs => switch (_tier) {
    PreviewUiTier.low => 1000,
    PreviewUiTier.mid => 33,
    PreviewUiTier.high => 0,
  };

  /// Global animation eligibility regardless of tab index.
  bool get shouldAnimateGlobally =>
      _tier != PreviewUiTier.low &&
      !_isDragging &&
      !_isDragCoolingDown &&
      !_isTabAnimating &&
      _isAppResumed &&
      !_reduceMotion;

  /// Whether previews inside [tabIndex] (or untabbed if null) should animate.
  bool shouldAnimateForTab(int? tabIndex) {
    if (!shouldAnimateGlobally) return false;
    if (tabIndex != null && tabIndex != _activeTab) return false;
    return true;
  }

  void setUiTier(PreviewUiTier tier) {
    if (_tier == tier) return;
    _tier = tier;
    _notifySafe();
  }

  void setActiveTab(int index) {
    if (_activeTab == index) return;
    _activeTab = index;
    _notifySafe();
  }

  void setTabAnimating(bool animating) {
    if (_isTabAnimating == animating) return;
    _isTabAnimating = animating;
    _notifySafe();
  }

  void setAppResumed(bool resumed) {
    if (_isAppResumed == resumed) return;
    _isAppResumed = resumed;
    _notifySafe();
  }

  void setReduceMotion(bool reduce) {
    if (_reduceMotion == reduce) return;
    _reduceMotion = reduce;
    _notifySafe();
  }

  void beginDrag() {
    _dragIdleTimer?.cancel();
    _dragIdleTimer = null;
    final changed = !_isDragging;
    _isDragging = true;
    _isDragCoolingDown = false;
    if (changed) _notifySafe();
  }

  void endDrag() {
    _dragIdleTimer?.cancel();
    final wasIdle = !_isDragging && !_isDragCoolingDown;
    _isDragging = false;
    _isDragCoolingDown = true;
    if (wasIdle) _notifySafe();
    _dragIdleTimer = Timer(dragIdleDelay, () {
      if (_disposed) return;
      _isDragCoolingDown = false;
      _notifySafe();
    });
  }

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _dragIdleTimer?.cancel();
    super.dispose();
  }

  static PreviewMotionController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_PreviewMotionScope>()
        ?.notifier;
  }
}

/// Exposes a [PreviewMotionController] without rebuilding static descendants on
/// every notification when read via [read].
class PreviewMotionScope extends StatelessWidget {
  final PreviewMotionController controller;
  final Widget child;

  const PreviewMotionScope({
    super.key,
    required this.controller,
    required this.child,
  });

  static PreviewMotionController? read(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<_PreviewMotionScope>()
        ?.notifier;
  }

  static PreviewMotionController? watch(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_PreviewMotionScope>()
        ?.notifier;
  }

  @override
  Widget build(BuildContext context) {
    return _PreviewMotionScope(notifier: controller, child: child);
  }
}

class _PreviewMotionScope extends InheritedNotifier<PreviewMotionController> {
  const _PreviewMotionScope({required super.notifier, required super.child});
}

/// Tags a subtree with its editor tab index so previews pause when off-screen.
class PreviewMotionTabScope extends InheritedWidget {
  final int tabIndex;

  const PreviewMotionTabScope({
    super.key,
    required this.tabIndex,
    required super.child,
  });

  static int? readTabIndex(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<PreviewMotionTabScope>()
        ?.tabIndex;
  }

  @override
  bool updateShouldNotify(covariant PreviewMotionTabScope oldWidget) =>
      oldWidget.tabIndex != tabIndex;
}

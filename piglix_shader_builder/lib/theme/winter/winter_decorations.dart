import 'package:flutter/material.dart';
import 'winter_colors.dart';

/// Reusable border radii, gradients, shadows, and container decorations
/// for the Winter-Christmas and Default themes.
abstract final class WinterDecorations {
  static const double cardRadius = 16.0;
  static const double buttonRadius = 15.0;
  static const double chipRadius = 12.0;
  static const double dialogRadius = 24.0;
  static const double previewRadius = 16.0;

  static const BorderRadius cardBorderRadius = BorderRadius.all(
    Radius.circular(cardRadius),
  );
  static const BorderRadius buttonBorderRadius = BorderRadius.all(
    Radius.circular(buttonRadius),
  );
  static const BorderRadius dialogBorderRadius = BorderRadius.all(
    Radius.circular(dialogRadius),
  );
  static const BorderRadius sheetBorderRadius = BorderRadius.vertical(
    top: Radius.circular(dialogRadius),
  );

  /// Deep midnight navy background gradient (#0B1426 -> #14233F) or light frosty.
  static LinearGradient backgroundGradient(WinterColors c) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [c.backgroundDeep, c.backgroundGradientEnd],
  );

  /// AppBar gradient (midnight -> deep red tint in dark mode).
  static LinearGradient appBarGradient(WinterColors c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [c.appBarStart, c.appBarEnd],
  );

  /// Subtle aurora glow gradient behind the main header (pure gradient, zero blur).
  static LinearGradient auroraHeaderGradient(WinterColors c) {
    if (!c.isWinter) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          c.primary.withValues(alpha: 0.08),
          Colors.transparent,
        ],
      );
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: c.isDark
          ? [
              c.secondary.withValues(alpha: 0.20),
              c.iceBlue.withValues(alpha: 0.14),
              c.primary.withValues(alpha: 0.12),
              Colors.transparent,
            ]
          : [
              c.iceBlue.withValues(alpha: 0.22),
              c.secondary.withValues(alpha: 0.10),
              c.primary.withValues(alpha: 0.08),
              Colors.transparent,
            ],
      stops: const [0.0, 0.35, 0.72, 1.0],
    );
  }

  /// Primary Christmas red CTA gradient.
  static LinearGradient primaryButtonGradient(WinterColors c) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: c.isWinter
        ? [c.primaryHover, c.primary]
        : [c.primary, c.primaryHover],
  );

  /// Candy-cane inspired subtle gradient (red / snow white / red).
  static LinearGradient candyCaneGradient(WinterColors c) => LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: c.isWinter
        ? [
            c.primary,
            const Color(0xFFF4F9FF),
            c.primary,
            const Color(0xFFF4F9FF),
            c.primary,
          ]
        : [c.primary, c.primary],
  );

  /// Soft warm gold glow for active/hovered primary buttons & highlights.
  static List<BoxShadow> goldGlow(WinterColors c, {double intensity = 1.0}) {
    final glowColor = c.isWinter ? c.accentGold : c.primary;
    return [
      BoxShadow(
        color: glowColor.withValues(alpha: (0.28 * intensity).clamp(0.0, 1.0)),
        blurRadius: 14 * intensity,
        spreadRadius: 0.5,
        offset: const Offset(0, 3),
      ),
    ];
  }

  /// Soft bottom glow under AppBar.
  static List<BoxShadow> appBarBottomGlow(WinterColors c) => [
    BoxShadow(
      color: (c.isWinter ? c.primary : c.primary).withValues(
        alpha: c.isDark ? 0.18 : 0.10,
      ),
      blurRadius: 12,
      offset: const Offset(0, 3),
    ),
  ];

  /// Lightweight frosted card decoration (semi-transparent surface + 1px ice-blue border).
  static BoxDecoration frostedCard(
    WinterColors c, {
    bool elevated = false,
    bool highlighted = false,
    double radius = cardRadius,
  }) {
    final borderColor = highlighted
        ? (c.isWinter ? c.accentGold : c.primary)
        : c.border;
    return BoxDecoration(
      color: elevated ? c.cardElevated : c.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor,
        width: highlighted ? 1.5 : 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: c.isDark ? 0.28 : 0.08),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
        if (highlighted && c.isWinter)
          BoxShadow(
            color: c.accentGold.withValues(alpha: 0.14),
            blurRadius: 12,
          ),
      ],
    );
  }

  /// Decorative rounded frame for shader/scene preview containers:
  /// thin gold/ice border + faint inner/outer glow, without overlaying the
  /// preview content itself.
  static BoxDecoration previewFrameOuter(WinterColors c) {
    return BoxDecoration(
      color: c.surfaceSolid,
      borderRadius: BorderRadius.circular(previewRadius),
      border: Border.all(
        color: c.isWinter
            ? Color.lerp(c.iceBlue, c.accentGold, 0.42)!
            : c.border,
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: (c.isWinter ? c.iceBlue : Colors.black).withValues(
            alpha: c.isDark ? 0.16 : 0.12,
          ),
          blurRadius: 14,
          spreadRadius: 0.5,
        ),
        if (c.isWinter)
          BoxShadow(
            color: c.accentGold.withValues(alpha: 0.10),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
      ],
    );
  }
}

/// Subtle candy-cane striped underline indicator for [TabBar].
class WinterCandyCaneIndicator extends Decoration {
  final Color primaryColor;
  final Color stripeColor;
  final double thickness;
  final double radius;

  const WinterCandyCaneIndicator({
    required this.primaryColor,
    this.stripeColor = const Color(0xFFF4F9FF),
    this.thickness = 3.0,
    this.radius = 2.0,
  });

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) {
    return _WinterCandyCanePainter(this, onChanged);
  }
}

class _WinterCandyCanePainter extends BoxPainter {
  final WinterCandyCaneIndicator decoration;

  _WinterCandyCanePainter(this.decoration, super.onChanged);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.width <= 0) return;

    final rect = Rect.fromLTWH(
      offset.dx + 4,
      offset.dy + size.height - decoration.thickness - 1,
      (size.width - 8).clamp(8.0, size.width),
      decoration.thickness,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(decoration.radius),
    );

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(rect, Paint()..color = decoration.primaryColor);

    final stripePaint = Paint()
      ..color = decoration.stripeColor.withValues(alpha: 0.85)
      ..strokeWidth = 3.5;
    const step = 10.0;
    for (double x = rect.left - 8; x < rect.right + 8; x += step) {
      canvas.drawLine(
        Offset(x, rect.bottom + 2),
        Offset(x + 6, rect.top - 2),
        stripePaint,
      );
    }
    canvas.restore();
  }
}

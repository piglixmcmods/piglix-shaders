// vv_global_nav_bar.dart
// Unified, shared bottom navigation bar and slider drawer with ultra-fast transitions
// for Home, Shader Presets, and My Shaders (Gallery).

import 'package:flutter/material.dart';
import 'minecraft_icons.dart';
import 'theme/winter/winter.dart';
import 'theme_controller.dart';
import 'legal_screens.dart';
import 'vv_guide_modal.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  NAVIGATION TABS ENUM
// ─────────────────────────────────────────────────────────────────────────────

enum VvNavTab { home, builder, gallery, presets, settings }

// ─────────────────────────────────────────────────────────────────────────────
//  ROUTE TRANSITIONS (FastNavRoute 150ms + WinterPageRoute 270ms fade+slide)
// ─────────────────────────────────────────────────────────────────────────────

class FastNavRoute<T> extends PageRouteBuilder<T> {
  final Widget child;

  FastNavRoute({required this.child, super.settings})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) => child,
        transitionDuration: const Duration(milliseconds: 150),
        reverseTransitionDuration: const Duration(milliseconds: 130),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(opacity: curved, child: child);
        },
      );
}

class WinterPageRoute<T> extends PageRouteBuilder<T> {
  final Widget child;

  WinterPageRoute({required this.child, super.settings})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) => child,
        transitionDuration: const Duration(milliseconds: 270),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final disableAnim =
              MediaQuery.maybeDisableAnimationsOf(context) ?? false;
          if (disableAnim) return child;
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      );
}

Future<T?> fastPush<T>(BuildContext context, Widget page) {
  final route = AppThemeController.isWinterTheme.value
      ? WinterPageRoute<T>(child: page)
      : FastNavRoute<T>(child: page);
  return Navigator.push<T>(context, route);
}

Future<T?> fastPushReplacement<T, TO>(BuildContext context, Widget page) {
  final route = AppThemeController.isWinterTheme.value
      ? WinterPageRoute<T>(child: page)
      : FastNavRoute<T>(child: page);
  return Navigator.pushReplacement<T, TO>(context, route);
}

// ─────────────────────────────────────────────────────────────────────────────
//  PIXELATED CORNER PAINTERS (Authentic Minecraft stepped styling)
// ─────────────────────────────────────────────────────────────────────────────

class PixelatedClipper extends CustomClipper<Path> {
  final double step;
  const PixelatedClipper([this.step = 3.0]);

  static Path createPixelPath(double w, double h, double inset, double s) {
    final l = inset;
    final t = inset;
    final r = w - inset;
    final b = h - inset;
    return Path()
      ..moveTo(l + s * 2, t)
      ..lineTo(r - s * 2, t)
      ..lineTo(r - s * 2, t + s)
      ..lineTo(r - s, t + s)
      ..lineTo(r - s, t + s * 2)
      ..lineTo(r, t + s * 2)
      ..lineTo(r, b - s * 2)
      ..lineTo(r - s, b - s * 2)
      ..lineTo(r - s, b - s)
      ..lineTo(r - s * 2, b - s)
      ..lineTo(r - s * 2, b)
      ..lineTo(l + s * 2, b)
      ..lineTo(l + s * 2, b - s)
      ..lineTo(l + s, b - s)
      ..lineTo(l + s, b - s * 2)
      ..lineTo(l, b - s * 2)
      ..lineTo(l, t + s * 2)
      ..lineTo(l + s, t + s * 2)
      ..lineTo(l + s, t + s)
      ..lineTo(l + s * 2, t + s)
      ..close();
  }

  @override
  Path getClip(Size size) => createPixelPath(size.width, size.height, 0, step);

  @override
  bool shouldReclip(covariant PixelatedClipper oldClipper) =>
      oldClipper.step != step;
}

class PixelatedCardPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;
  final double borderWidth;
  final double step;
  final bool hasShadow;

  const PixelatedCardPainter({
    required this.fillColor,
    required this.borderColor,
    this.borderWidth = 1.5,
    this.step = 3.0,
    this.hasShadow = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (hasShadow) {
      canvas.drawPath(
        PixelatedClipper.createPixelPath(
          w,
          h,
          0,
          step,
        ).shift(const Offset(0, 3)),
        Paint()..color = Colors.black.withValues(alpha: 0.45),
      );
    }
    canvas.drawPath(
      PixelatedClipper.createPixelPath(w, h, 0, step),
      Paint()..color = fillColor,
    );
    canvas.drawPath(
      PixelatedClipper.createPixelPath(w, h, borderWidth * 0.5, step),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    canvas.drawPath(
      PixelatedClipper.createPixelPath(w, h, 0, step),
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  bool shouldRepaint(covariant PixelatedCardPainter old) =>
      old.fillColor != fillColor ||
      old.borderColor != borderColor ||
      old.step != step ||
      old.hasShadow != hasShadow;
}

class PixelatedBorderPainter extends CustomPainter {
  final Color borderColor;
  final double borderWidth;
  final double step;

  const PixelatedBorderPainter({
    required this.borderColor,
    this.borderWidth = 1.5,
    this.step = 3.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final half = borderWidth * 0.5;
    canvas.drawPath(
      PixelatedClipper.createPixelPath(size.width, size.height, half, step),
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth,
    );
  }

  @override
  bool shouldRepaint(covariant PixelatedBorderPainter old) =>
      old.borderColor != borderColor || old.step != step;
}

// ─────────────────────────────────────────────────────────────────────────────
//  SHARED GLOBAL BOTTOM NAVIGATION BAR
// ─────────────────────────────────────────────────────────────────────────────

class VvGlobalBottomNav extends StatelessWidget {
  final VvNavTab currentTab;
  final VoidCallback? onOpenHome;
  final VoidCallback? onOpenBuilder;
  final VoidCallback? onOpenGallery;
  final VoidCallback? onOpenPresets;
  final VoidCallback? onOpenSettings;

  const VvGlobalBottomNav({
    super.key,
    required this.currentTab,
    this.onOpenHome,
    this.onOpenBuilder,
    this.onOpenGallery,
    this.onOpenPresets,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final c = WinterColors.of(context);
    const s = 3.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: c.surfaceSolid,
        border: Border(top: BorderSide(color: c.border, width: 1.0)),
        boxShadow: c.isWinter
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: c.isDark ? 0.30 : 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildItem(
            context: context,
            tab: VvNavTab.home,
            icon: Icons.home_rounded,
            label: 'HOME',
            s: s,
            colors: c,
            onTap:
                onOpenHome ??
                () {
                  if (currentTab != VvNavTab.home) {
                    Navigator.popUntil(context, (route) => route.isFirst);
                  }
                },
          ),
          _buildItem(
            context: context,
            tab: VvNavTab.builder,
            icon: Icons.inventory_2_rounded,
            label: 'BUILDER',
            s: s,
            colors: c,
            onTap: onOpenBuilder,
          ),
          _buildItem(
            context: context,
            tab: VvNavTab.gallery,
            icon: Icons.map_rounded,
            label: 'GALLERY',
            s: s,
            colors: c,
            onTap: onOpenGallery,
          ),
          _buildItem(
            context: context,
            tab: VvNavTab.presets,
            voxelIcon: VoxelIconType.enchantedBook,
            label: 'PRESETS',
            s: s,
            colors: c,
            onTap: onOpenPresets,
          ),
          _buildItem(
            context: context,
            tab: VvNavTab.settings,
            icon: Icons.settings_rounded,
            label: 'SETTINGS',
            s: s,
            colors: c,
            onTap: () {
              if (onOpenSettings != null) {
                onOpenSettings!();
              } else {
                Scaffold.of(context).openDrawer();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildItem({
    required BuildContext context,
    required VvNavTab tab,
    IconData? icon,
    VoxelIconType? voxelIcon,
    required String label,
    required double s,
    required WinterColors colors,
    required VoidCallback? onTap,
  }) {
    final isActive = currentTab == tab;

    if (colors.isWinter) {
      return Flexible(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: isActive ? 10 : 4,
                vertical: 6,
              ),
              decoration: isActive
                  ? BoxDecoration(
                      gradient: WinterDecorations.primaryButtonGradient(colors),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: colors.accentGold.withValues(alpha: 0.85),
                        width: 1.3,
                      ),
                      boxShadow: WinterDecorations.goldGlow(
                        colors,
                        intensity: 0.75,
                      ),
                    )
                  : BoxDecoration(borderRadius: BorderRadius.circular(14)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (voxelIcon != null)
                    AnimatedMinecraftIcon(type: voxelIcon, size: 20)
                  else if (icon != null)
                    Icon(
                      icon,
                      color: isActive
                          ? colors.onPrimary
                          : (tab == VvNavTab.gallery
                                ? colors.iceHighlight
                                : colors.textSecondary),
                      size: 20,
                    ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: isActive ? colors.onPrimary : colors.textSecondary,
                        fontSize: 9.0,
                        fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (isActive) {
      return GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: CustomPaint(
          painter: PixelatedCardPainter(
            fillColor: colors.primary,
            borderColor: colors.primaryHover,
            borderWidth: 1.5,
            step: s,
            hasShadow: true,
          ),
          foregroundPainter: PixelatedBorderPainter(
            borderColor: colors.primaryHover,
            borderWidth: 1.5,
            step: s,
          ),
          child: ClipPath(
            clipper: PixelatedClipper(s),
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (voxelIcon != null)
                    AnimatedMinecraftIcon(type: voxelIcon, size: 20)
                  else if (icon != null)
                    Icon(icon, color: colors.onPrimary, size: 20),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      color: colors.onPrimary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (voxelIcon != null)
              AnimatedMinecraftIcon(type: voxelIcon, size: 20)
            else if (icon != null)
              Icon(
                icon,
                color: tab == VvNavTab.gallery
                    ? colors.iceHighlight
                    : colors.textSecondary,
                size: 20,
              ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 9.0,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  SHARED GLOBAL SLIDER DRAWER (WITH THEME & FESTIVE SETTINGS)
// ─────────────────────────────────────────────────────────────────────────────

class VvGlobalDrawer extends StatelessWidget {
  final VvNavTab? currentTab;
  final VoidCallback? onOpenEditor;
  final VoidCallback? onOpenMyShaders;
  final VoidCallback? onOpenPresets;
  final VoidCallback? onOpenUpload;

  const VvGlobalDrawer({
    super.key,
    this.currentTab,
    this.onOpenEditor,
    this.onOpenMyShaders,
    this.onOpenPresets,
    this.onOpenUpload,
  });

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    final c = WinterColors.of(context);

    return Drawer(
      backgroundColor: c.drawerBg,
      surfaceTintColor: Colors.transparent,
      width: MediaQuery.of(context).size.width > 420
          ? 320
          : MediaQuery.of(context).size.width * 0.82,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDrawerHeader(context, topPadding, c),
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              children: [
                _buildSectionLabel('THEME & FESTIVE SETTINGS', c),
                const SizedBox(height: 6),
                _buildThemeControlsCard(context, c),
                const SizedBox(height: 14),
                Divider(color: c.divider, height: 1),
                const SizedBox(height: 14),

                _buildSectionLabel('EDITOR & TOOLS', c),
                const SizedBox(height: 6),
                _drawerTile(
                  colors: c,
                  icon: Icons.tune_rounded,
                  iconColor: c.isWinter ? c.primary : c.primary,
                  title: 'Shader Editor',
                  onTap: () {
                    Navigator.pop(context);
                    onOpenEditor?.call();
                  },
                ),
                _drawerTile(
                  colors: c,
                  voxelIcon: VoxelIconType.chest,
                  iconColor: c.iceHighlight,
                  title: 'My Shaders',
                  onTap: () {
                    Navigator.pop(context);
                    if (currentTab != VvNavTab.gallery) {
                      onOpenMyShaders?.call();
                    }
                  },
                ),
                _drawerTile(
                  colors: c,
                  voxelIcon: VoxelIconType.enchantedBook,
                  iconColor: c.accentGoldText,
                  title: 'Shader Presets',
                  onTap: () {
                    Navigator.pop(context);
                    if (currentTab != VvNavTab.presets) {
                      onOpenPresets?.call();
                    }
                  },
                ),
                _drawerTile(
                  colors: c,
                  icon: Icons.file_upload_rounded,
                  iconColor: c.secondaryText,
                  title: 'Upload & Edit Pack',
                  onTap: () {
                    Navigator.pop(context);
                    onOpenUpload?.call();
                  },
                ),
                _drawerTile(
                  colors: c,
                  icon: Icons.help_outline_rounded,
                  iconColor: c.iceHighlight,
                  title: 'Activation Guide',
                  onTap: () {
                    Navigator.pop(context);
                    showMinecraftGuideModal(context);
                  },
                ),

                const SizedBox(height: 14),
                Divider(color: c.divider, height: 1),
                const SizedBox(height: 14),

                _buildSectionLabel('LEGAL & POLICIES', c),
                const SizedBox(height: 6),
                _drawerTile(
                  colors: c,
                  icon: Icons.shield_outlined,
                  iconColor: c.secondaryText,
                  title: 'Privacy Policy',
                  onTap: () {
                    Navigator.pop(context);
                    fastPush(context, const LegalPage(type: LegalType.privacy));
                  },
                ),
                _drawerTile(
                  colors: c,
                  icon: Icons.description_outlined,
                  iconColor: c.iceHighlight,
                  title: 'Terms of Service',
                  onTap: () {
                    Navigator.pop(context);
                    fastPush(context, const LegalPage(type: LegalType.terms));
                  },
                ),
                _drawerTile(
                  colors: c,
                  icon: Icons.verified_user_outlined,
                  iconColor: c.accentGoldText,
                  title: 'Trademark & Notice',
                  onTap: () {
                    Navigator.pop(context);
                    fastPush(
                      context,
                      const LegalPage(type: LegalType.trademark),
                    );
                  },
                ),
                _drawerTile(
                  colors: c,
                  icon: Icons.code_rounded,
                  iconColor: c.textSecondary,
                  title: 'Open Source Licenses',
                  onTap: () {
                    Navigator.pop(context);
                    fastPush(
                      context,
                      const LegalPage(type: LegalType.licenses),
                    );
                  },
                ),
              ],
            ),
          ),

          // Footer: "Created by Piglix Labs"
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: BoxDecoration(
              color: c.drawerBg,
              border: Border(top: BorderSide(color: c.border, width: 1.0)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (c.isWinter)
                    WinterSnowflakeIcon(size: 14, color: c.accentGold)
                  else
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: c.primary,
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(width: 8),
                  RichText(
                    text: TextSpan(
                      style: const TextStyle(
                        fontSize: 12.5,
                        letterSpacing: 0.3,
                      ),
                      children: [
                        TextSpan(
                          text: 'Created by ',
                          style: TextStyle(
                            color: c.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        TextSpan(
                          text: 'Piglix Labs',
                          style: TextStyle(
                            color: c.isWinter ? c.primary : c.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThemeControlsCard(BuildContext context, WinterColors c) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppThemeController.isWinterTheme,
        AppThemeController.isDarkMode,
        AppThemeController.festiveEffectsEnabled,
      ]),
      builder: (context, _) {
        final isWinter = AppThemeController.isWinterTheme.value;
        final isDark = AppThemeController.isDarkMode.value;
        final festive = AppThemeController.festiveEffectsEnabled.value;

        return Container(
          decoration: WinterDecorations.frostedCard(c, elevated: true, radius: 16),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            children: [
              _settingsSwitchRow(
                colors: c,
                icon: Icons.ac_unit_rounded,
                iconColor: isWinter ? c.accentGoldText : c.textSecondary,
                title: 'Winter-Christmas Theme',
                subtitle: isWinter ? 'Festive palette active' : 'Default Obsidian',
                value: isWinter,
                onChanged: AppThemeController.setWinterTheme,
              ),
              Divider(color: c.divider, height: 1),
              _settingsSwitchRow(
                colors: c,
                icon: isDark ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                iconColor: isDark ? c.iceHighlight : c.accentGoldText,
                title: isDark ? 'Winter Night (Dark)' : 'Frosty Day (Light)',
                subtitle: 'Switch light / dark surface',
                value: isDark,
                onChanged: (v) =>
                    v ? AppThemeController.setDark() : AppThemeController.setLight(),
              ),
              Divider(color: c.divider, height: 1),
              _settingsSwitchRow(
                colors: c,
                icon: Icons.auto_awesome_rounded,
                iconColor: c.secondaryText,
                title: 'Festive Effects',
                subtitle: festive
                    ? 'Snowfall, lights & ornaments on'
                    : 'All decorations disabled',
                value: festive,
                onChanged: AppThemeController.setFestiveEffects,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _settingsSwitchRow({
    required WinterColors colors,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerHeader(
    BuildContext context,
    double topPadding,
    WinterColors c,
  ) {
    return Container(
      height: 180 + topPadding,
      decoration: BoxDecoration(
        color: c.surfaceSolid,
        border: Border(bottom: BorderSide(color: c.border, width: 1.2)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/hero_sunset.webp',
            fit: BoxFit.cover,
            cacheWidth: 720,
            errorBuilder: (context, error, stackTrace) =>
                Container(color: c.surfaceSolid),
          ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  c.bannerOverlayTop,
                  c.drawerBg.withValues(alpha: 0.62),
                  c.drawerBg,
                ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
          if (c.isWinter)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 140,
              child: WinterAuroraHeader(height: 140),
            ),
          if (c.isWinter)
            const Positioned(
              top: 10,
              left: 8,
              child: WinterHollyCorner(size: 32),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, topPadding + 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c.surfaceSolid.withValues(alpha: 0.88),
                            shape: BoxShape.circle,
                            border: Border.all(color: c.borderStrong, width: 1),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            color: c.textPrimary,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (c.isWinter) ...[
                          WinterSnowflakeIcon(size: 18, color: c.accentGold),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          'Shader ',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          'Generator',
                          style: TextStyle(
                            color: c.primary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'FOR MINECRAFT PE • BEDROCK RTX',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label, WinterColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Text(
        label,
        style: TextStyle(
          color: c.textSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.5,
        ),
      ),
    );
  }

  Widget _drawerTile({
    required WinterColors colors,
    IconData? icon,
    VoxelIconType? voxelIcon,
    required Color iconColor,
    required String title,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: colors.cardElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border, width: 1.0),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          splashColor: iconColor.withValues(alpha: 0.15),
          highlightColor: iconColor.withValues(alpha: 0.08),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  if (voxelIcon != null)
                    AnimatedMinecraftIcon(type: voxelIcon, size: 21)
                  else if (icon != null)
                    Icon(icon, color: iconColor, size: 21),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: colors.textSecondary.withValues(alpha: 0.55),
                    size: 13,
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

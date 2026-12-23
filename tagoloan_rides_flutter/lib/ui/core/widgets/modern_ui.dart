import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme/app_theme.dart';

/// Frosted glassmorphic surface with refined border and ambient shadow.
/// Uses a crisp layered surface (avoiding expensive stacked BackdropFilter passes
/// inside mobile ScrollViews so every phone scrolls smoothly at 60 FPS).
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
    this.gradient,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Gradient? gradient;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient:
            gradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      BrandColors.darkSurface.withValues(alpha: 0.96),
                      BrandColors.darkElevated.withValues(alpha: 0.92),
                    ]
                  : [
                      Colors.white,
                      const Color(0xFFF8FAFF),
                    ],
            ),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color:
              borderColor ??
              (isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : const Color(0xFFE2E8F5)),
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : BrandColors.navy).withValues(
              alpha: isDark ? 0.32 : 0.05,
            ),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Editorial section title with optional trailing badge or action.
class ModernSectionHeader extends StatelessWidget {
  const ModernSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTheme.displayStyle(
                  fontSize: 18,
                  color: isDark ? Colors.white : BrandColors.navy,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );
  }
}

/// Modern KPI metric tile with glowing icon pill and staggered entrance motion.
class AnimatedMetricTile extends StatelessWidget {
  const AnimatedMetricTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.subtitle,
    this.index = 0,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? subtitle;
  final int index;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GlassCard(
          padding: const EdgeInsets.all(16),
          borderRadius: 20,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accent, size: 20),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: AppTheme.displayStyle(
                    fontSize: 22,
                    color: isDark ? Colors.white : BrandColors.navy,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        )
        .animate(delay: Duration(milliseconds: 45 * index))
        .fadeIn(duration: 320.ms)
        .slideY(begin: 0.12, end: 0, curve: Curves.easeOutCubic);
  }
}

class VehicleShowcaseItem {
  const VehicleShowcaseItem({
    required this.id,
    required this.name,
    required this.tagline,
    required this.imageAsset,
    required this.icon,
    required this.badge,
    required this.accent,
  });

  final String id;
  final String name;
  final String tagline;
  final String imageAsset;
  final IconData icon;
  final String badge;
  final Color accent;
}

const List<VehicleShowcaseItem> tagoloanVehicleFleet = [
  VehicleShowcaseItem(
    id: 'motorcycle',
    name: 'Express Motorcycle',
    tagline: 'Zip through National Highway traffic on Honda XRM & Wave RSX',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_xrm_red.jpg',
    icon: Icons.two_wheeler_rounded,
    badge: 'FASTEST · 1 PAX',
    accent: BrandColors.sky,
  ),
  VehicleShowcaseItem(
    id: 'car',
    name: 'Tagoloan Bao-Bao',
    tagline: 'Weather-protected 3-wheeler & sedan comfort for daily commutes',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_baobao_yellow.jpg',
    icon: Icons.electric_rickshaw_rounded,
    badge: 'COMFORT · 4 PAX',
    accent: BrandColors.amber,
  ),
  VehicleShowcaseItem(
    id: 'premium',
    name: 'Barako Executive',
    tagline: 'Heavy-duty Tagoloan cruiser & priority top-rated riders',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_barako_black.jpg',
    icon: Icons.sports_motorsports_rounded,
    badge: 'EXECUTIVE · PRO',
    accent: BrandColors.violet,
  ),
  VehicleShowcaseItem(
    id: 'tricycle',
    name: 'Classic Motorela',
    tagline: 'Iconic Mindanao blue Motorela for Poblacion to Baluarte hops',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_motorela_blue.jpg',
    icon: Icons.electric_rickshaw_rounded,
    badge: 'LOCAL · 2-4 PAX',
    accent: BrandColors.emerald,
  ),
];

/// Interactive animated car & motorcycle showcase with drive-in motion transitions,
/// animated highway speed lines, suspension hover, and interactive vehicle switcher.
class VehicleMotionStage extends StatefulWidget {
  const VehicleMotionStage({
    super.key,
    this.selectedSlug,
    this.onSelectSlug,
    this.autoCycle = true,
    this.height = 240,
    this.compact = false,
  });

  final String? selectedSlug;
  final ValueChanged<String>? onSelectSlug;
  final bool autoCycle;
  final double height;
  final bool compact;

  @override
  State<VehicleMotionStage> createState() => _VehicleMotionStageState();
}

class _VehicleMotionStageState extends State<VehicleMotionStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roadCtrl;
  Timer? _cycleTimer;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncSelected();
    _roadCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    if (widget.autoCycle) {
      _cycleTimer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted) return;
        setState(() {
          _activeIndex = (_activeIndex + 1) % tagoloanVehicleFleet.length;
        });
      });
    }
  }

  @override
  void didUpdateWidget(covariant VehicleMotionStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedSlug != widget.selectedSlug) {
      _syncSelected();
    }
  }

  void _syncSelected() {
    if (widget.selectedSlug == null) return;
    final idx = tagoloanVehicleFleet.indexWhere(
      (v) => v.id == widget.selectedSlug,
    );
    if (idx >= 0) _activeIndex = idx;
  }

  @override
  void dispose() {
    _cycleTimer?.cancel();
    _roadCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = tagoloanVehicleFleet[_activeIndex];

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        gradient: BrandColors.heroGradient,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: BrandColors.primary.withValues(alpha: 0.22),
            blurRadius: 34,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Seamless full-bleed blended car/motorcycle backdrop (no rectangular box!)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 620),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: const Offset(0.18, 0.0),
                  end: Offset.zero,
                ).animate(animation);
                final scale = Tween<double>(
                  begin: 1.07,
                  end: 1.0,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: slide,
                    child: ScaleTransition(scale: scale, child: child),
                  ),
                );
              },
              child: AnimatedBuilder(
                key: ValueKey('bg_${item.id}'),
                animation: _roadCtrl,
                builder: (context, child) {
                  final bob = math.sin(_roadCtrl.value * math.pi * 4) * 2.2;
                  return Transform.translate(
                    offset: Offset(0, bob),
                    child: child,
                  );
                },
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) => const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.transparent,
                      Color(0x33FFFFFF),
                      Color(0xDDFFFFFF),
                      Colors.white,
                    ],
                    stops: [0.06, 0.32, 0.62, 1.0],
                  ).createShader(bounds),
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xCCFFFFFF),
                        Colors.white,
                        Colors.white,
                        Color(0x55FFFFFF),
                      ],
                      stops: [0.0, 0.18, 0.78, 1.0],
                    ).createShader(bounds),
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        BrandColors.navy.withValues(alpha: 0.18),
                        BlendMode.srcATop,
                      ),
                      child: Transform.scale(
                        scale: 1.06,
                        alignment: const Alignment(0.55, 0.0),
                        child: BrandImage(
                          url: item.imageAsset,
                          fit: BoxFit.cover,
                          fallbackIcon: item.icon,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Atmospheric color-blend gradient scrim melting the left copy into the vehicle scene
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    BrandColors.deepSpace.withValues(alpha: 0.94),
                    BrandColors.navy.withValues(alpha: 0.76),
                    BrandColors.navy.withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.36, 0.68, 1.0],
                ),
              ),
            ),
          ),

          // Ambient radial accent glow behind the blended vehicle
          Positioned(
            right: -24,
            top: -18,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    item.accent.withValues(alpha: 0.24),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // Animated high-speed road streaks & horizon
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _roadCtrl,
              builder: (context, _) => CustomPaint(
                painter: _MotionHighwayPainter(
                  progress: _roadCtrl.value,
                  accent: item.accent,
                ),
              ),
            ),
          ),

          // Crisp foreground copy & pill indicators overlaid cleanly over the blended showcase
          Padding(
            padding: EdgeInsets.all(widget.compact ? 14 : 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: BrandColors.deepSpace.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: item.accent.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(item.icon, size: 13, color: Colors.white),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                item.badge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Interactive pill indicators
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: BrandColors.deepSpace.withValues(alpha: 0.48),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(tagoloanVehicleFleet.length, (i) {
                          final selected = i == _activeIndex;
                          return GestureDetector(
                            onTap: () {
                              setState(() => _activeIndex = i);
                              widget.onSelectSlug?.call(
                                tagoloanVehicleFleet[i].id,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 280),
                              margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                              width: selected ? 18 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.36),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 440),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final slide = Tween<Offset>(
                      begin: const Offset(-0.08, 0.0),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: slide, child: child),
                    );
                  },
                  child: FractionallySizedBox(
                    key: ValueKey('copy_${item.id}'),
                    widthFactor: 0.62,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.displayStyle(
                            fontSize: widget.compact ? 18 : 24,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.tagline,
                          maxLines: widget.compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.86),
                            fontSize: widget.compact ? 11.5 : 13,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: widget.compact ? 4 : 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MotionHighwayPainter extends CustomPainter {
  _MotionHighwayPainter({required this.progress, required this.accent});

  final double progress;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    // Speed wind streaks across upper area
    final windPaint = Paint()
      ..color = accent.withValues(alpha: 0.22)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 4; i++) {
      final y = size.height * (0.24 + i * 0.16);
      final shift = ((progress + i * 0.27) % 1.0) * (size.width + 90);
      final x = size.width - shift;
      canvas.drawLine(Offset(x, y), Offset(x + 48 + i * 10, y), windPaint);
    }

    // Bottom scrolling road dashes
    final roadY = size.height - 14;
    canvas.drawLine(
      Offset(0, roadY - 6),
      Offset(size.width, roadY - 6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.08)
        ..strokeWidth = 1.2,
    );
    final dashPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.26)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final offset = (progress * 44) % 44;
    for (double x = size.width - offset; x > -30; x -= 44) {
      canvas.drawLine(Offset(x - 20, roadY), Offset(x, roadY), dashPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MotionHighwayPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}

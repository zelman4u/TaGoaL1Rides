import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/responsive.dart';

@immutable
class CartoonAdSlide {
  const CartoonAdSlide({
    required this.id,
    required this.actionKey,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.imageAsset,
    required this.accent,
    required this.gradient,
  });

  final String id;
  final String actionKey; // 'ride_motorcycle' | 'ride_tricycle' | 'pasugo' | 'rewards' | 'ride_car'
  final String badge;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final String imageAsset;
  final Color accent;
  final List<Color> gradient;
}

const List<CartoonAdSlide> tagoloanCartoonAds = [
  CartoonAdSlide(
    id: 'ad_xrm',
    actionKey: 'ride_motorcycle',
    badge: 'PA-RIDE EXPRESS · XRM 125',
    title: 'Zip Across Tagoloan Faster',
    subtitle: 'Verified local Honda XRM riders ready along National Highway.',
    ctaLabel: 'Book Express',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_xrm_red.jpg',
    accent: Color(0xFF38BDF8),
    gradient: [Color(0xFF0F172A), Color(0xFF1E3A8A)],
  ),
  CartoonAdSlide(
    id: 'ad_baobao',
    actionKey: 'ride_car',
    badge: 'TAGOLOAN BAO-BAO',
    title: 'Rain-Safe 3-Wheeler Comfort',
    subtitle: 'Stay dry and breezy from Poblacion to Baluarte & Sta. Cruz.',
    ctaLabel: 'Ride Bao-Bao',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_baobao_yellow.jpg',
    accent: Color(0xFFF59E0B),
    gradient: [Color(0xFF1E1B4B), Color(0xFF0F172A)],
  ),
  CartoonAdSlide(
    id: 'ad_pasugo',
    actionKey: 'pasugo',
    badge: 'PA-SUGO · WAVE RSX',
    title: 'Craving Food or Groceries?',
    subtitle: 'Let our agile Wave RSX riders buy & deliver straight to your door.',
    ctaLabel: 'Order Pa-Sugo',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_rsx_red.jpg',
    accent: Color(0xFF10B981),
    gradient: [Color(0xFF042F2E), Color(0xFF0F172A)],
  ),
  CartoonAdSlide(
    id: 'ad_motorela',
    actionKey: 'ride_tricycle',
    badge: 'CLASSIC MOTORELA',
    title: 'Iconic Mindanao Motorela',
    subtitle: 'Friendly neighborhood blue Motorelas — now bookable in one tap.',
    ctaLabel: 'Book Motorela',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_motorela_blue.jpg',
    accent: Color(0xFF60A5FA),
    gradient: [Color(0xFF0C4A6E), Color(0xFF172554)],
  ),
  CartoonAdSlide(
    id: 'ad_parade',
    actionKey: 'rewards',
    badge: 'TAGOLOAN REWARDS · BARAKO II',
    title: 'Ride Daily & Earn Vouchers',
    subtitle: 'Unlock Platinum perks, streak bonuses & Rider of the Month badges.',
    ctaLabel: 'View Rewards',
    imageAsset: 'assets/images/cartoon_fleet/cartoon_tagoloan_promo.jpg',
    accent: Color(0xFFA78BFA),
    gradient: [Color(0xFF311042), Color(0xFF0F172A)],
  ),
];

/// Interactive 3D Cartoon Advertisement Carousel featuring authentic Tagoloan
/// Motorelas, Bao-Baos, XRM 125, Wave RSX, and Barako II 175 in lively 60 FPS motion.
class CartoonAdBannerCarousel extends StatefulWidget {
  const CartoonAdBannerCarousel({
    super.key,
    this.onActionTap,
    this.height,
    this.autoCycle = true,
  });

  final ValueChanged<String>? onActionTap;
  final double? height;
  final bool autoCycle;

  @override
  State<CartoonAdBannerCarousel> createState() =>
      _CartoonAdBannerCarouselState();
}

class _CartoonAdBannerCarouselState extends State<CartoonAdBannerCarousel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motionCtrl;
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _motionCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    if (widget.autoCycle) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted) return;
        setState(() => _index = (_index + 1) % tagoloanCartoonAds.length);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = AppResponsive.isCompactPhone(context);
    final slide = tagoloanCartoonAds[_index];
    final targetHeight = widget.height ?? (compact ? 172.0 : 196.0);

    return Container(
      height: targetHeight,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: slide.gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: slide.accent.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: slide.accent.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Animated 3D-tilted running cartoon vehicle art
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 580),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) {
                final slideIn = Tween<Offset>(
                  begin: const Offset(0.16, 0),
                  end: Offset.zero,
                ).animate(anim);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: slideIn, child: child),
                );
              },
              child: AnimatedBuilder(
                key: ValueKey(slide.id),
                animation: _motionCtrl,
                builder: (context, child) {
                  final t = _motionCtrl.value * math.pi * 2;
                  final bobY = math.sin(t * 2) * 2.6;
                  final tiltY = math.sin(t) * 0.045;
                  return Transform(
                    alignment: Alignment.centerRight,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0014)
                      ..rotateY(tiltY)
                      ..translateByDouble(0.0, bobY, 0.0, 1.0),
                    child: child,
                  );
                },
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.transparent,
                        Color(0x55FFFFFF),
                        Colors.white,
                      ],
                      stops: [0.0, 0.34, 0.68],
                    ).createShader(rect),
                    blendMode: BlendMode.dstIn,
                    child: Image.asset(
                      slide.imageAsset,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      alignment: Alignment.centerRight,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Readability vignette on left + live road streaks along bottom
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    slide.gradient.first.withValues(alpha: 0.94),
                    slide.gradient.first.withValues(alpha: 0.72),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.52, 0.92],
                ),
              ),
            ),
          ),

          // Animated highway speed streaks & headlight pulse
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _motionCtrl,
                builder: (_, _) => CustomPaint(
                  painter: _AdHighwayLinesPainter(
                    progress: _motionCtrl.value,
                    accent: slide.accent,
                  ),
                ),
              ),
            ),
          ),

          // Foreground Promo Copy, CTA & Interactive Switcher Dots
          Padding(
            padding: EdgeInsets.all(compact ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: slide.accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: slide.accent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    slide.badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: slide.accent,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: compact ? 188 : 265,
                  ),
                  child: Text(
                    slide.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displayStyle(
                      fontSize: compact ? 15.5 : 18.5,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: compact ? 188 : 265,
                  ),
                  child: Text(
                    slide.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      height: 1.25,
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    if (widget.onActionTap != null)
                      Flexible(
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            backgroundColor: slide.accent,
                            foregroundColor: BrandColors.navy,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => widget.onActionTap!(slide.actionKey),
                          child: Text(
                            slide.ctaLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    const Spacer(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(tagoloanCartoonAds.length, (i) {
                        final active = i == _index;
                        return GestureDetector(
                          onTap: () => setState(() => _index = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            margin: const EdgeInsets.only(left: 5),
                            width: active ? 18 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: active
                                  ? slide.accent
                                  : Colors.white.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        );
                      }),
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
}

class _AdHighwayLinesPainter extends CustomPainter {
  _AdHighwayLinesPainter({required this.progress, required this.accent});

  final double progress;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final roadY = size.height - 10;
    final dashPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    const seg = 52.0;
    final offset = progress * seg;
    for (double x = -seg; x < size.width + seg; x += seg) {
      final dx = x - offset;
      canvas.drawLine(Offset(dx, roadY), Offset(dx + 22, roadY), dashPaint);
    }

    // Subtle animated speed wind streaks in upper right
    final windPaint = Paint()
      ..color = accent.withValues(alpha: 0.22)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 3; i++) {
      final y = size.height * (0.24 + i * 0.22);
      final span = size.width * 0.55;
      final sx =
          size.width - ((progress * 1.4 + i * 0.33) % 1.0) * (span + 60) + 30;
      canvas.drawLine(Offset(sx, y), Offset(sx + 28, y), windPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AdHighwayLinesPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}

/// Sleek animated highway strip showing miniature 3D cartoon Tagoloan vehicles
/// (Red XRM, Yellow Bao-Bao, Blue Motorela, Crimson RSX, Black Barako) actively
/// cruising across the road with spinning wheels, headlights, and exhaust puffs!
class RunningMotorsParadeStrip extends StatefulWidget {
  const RunningMotorsParadeStrip({
    super.key,
    this.label = 'TAGOLOAN LIVE FLEET · MOTORELA · BAO-BAO · XRM · RSX · BARAKO',
    this.height = 76,
  });

  final String label;
  final double height;

  @override
  State<RunningMotorsParadeStrip> createState() =>
      _RunningMotorsParadeStripState();
}

class _RunningMotorsParadeStripState extends State<RunningMotorsParadeStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0B1120), Color(0xFF172554), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BrandColors.sky.withValues(alpha: 0.28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) => CustomPaint(
                painter: _RunningFleetParadePainter(progress: _ctrl.value),
              ),
            ),
          ),
          Positioned(
            top: 7,
            left: 12,
            right: 12,
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: BrandColors.emerald,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RunningFleetParadePainter extends CustomPainter {
  _RunningFleetParadePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final roadTop = size.height * 0.64;

    // Asphalt highway band
    canvas.drawRect(
      Rect.fromLTWH(0, roadTop, size.width, size.height - roadTop),
      Paint()..color = const Color(0xFF1E293B),
    );

    // Scrolling dashed center lane markings
    final lanePaint = Paint()
      ..color = const Color(0x99FBBF24)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    const laneStep = 36.0;
    final laneOffset = (progress * 18 * laneStep) % laneStep;
    final laneY = roadTop + (size.height - roadTop) * 0.54;
    for (double x = -laneStep; x < size.width + laneStep; x += laneStep) {
      canvas.drawLine(
        Offset(x - laneOffset, laneY),
        Offset(x - laneOffset + 15, laneY),
        lanePaint,
      );
    }

    // 4 stylized miniature cartoon Tagoloan vehicles cruising across the road
    final totalTrack = size.width + 240;
    final vehicles = <({double phase, String kind, Color color, Color accent})>[
      (
        phase: 0.0,
        kind: 'motorela',
        color: const Color(0xFF0284C7),
        accent: const Color(0xFFF59E0B),
      ),
      (
        phase: 0.26,
        kind: 'xrm',
        color: const Color(0xFFEF4444),
        accent: const Color(0xFF38BDF8),
      ),
      (
        phase: 0.52,
        kind: 'baobao',
        color: const Color(0xFFFACC15),
        accent: const Color(0xFF0F172A),
      ),
      (
        phase: 0.77,
        kind: 'barako',
        color: const Color(0xFF1E293B),
        accent: const Color(0xFFF43F5E),
      ),
    ];

    for (final v in vehicles) {
      final t = (progress + v.phase) % 1.0;
      final cx = -60 + t * totalTrack;
      final bounce = math.sin((progress * 32 + v.phase * 10) * math.pi) * 1.4;
      final wheelAngle = progress * math.pi * 40;
      _drawCartoonMiniVehicle(
        canvas,
        Offset(cx, roadTop + 4 + bounce),
        v.kind,
        v.color,
        v.accent,
        wheelAngle,
      );
    }
  }

  void _drawCartoonMiniVehicle(
    Canvas canvas,
    Offset base,
    String kind,
    Color bodyColor,
    Color accentColor,
    double wheelAngle,
  ) {
    final x = base.dx;
    final y = base.dy;

    // Ground shadow
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, y + 6), width: 38, height: 7),
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );

    // Exhaust puff behind vehicle
    final puffPaint = Paint()..color = Colors.white.withValues(alpha: 0.26);
    canvas.drawCircle(Offset(x - 24, y - 3), 3.0, puffPaint);
    canvas.drawCircle(Offset(x - 30, y - 5), 2.0, puffPaint);

    // Headlight beam forward
    final beam = Path()
      ..moveTo(x + 17, y - 9)
      ..lineTo(x + 42, y - 16)
      ..lineTo(x + 42, y - 2)
      ..close();
    canvas.drawPath(
      beam,
      Paint()
        ..shader = LinearGradient(
          colors: [const Color(0x88FEF08A), const Color(0x00FEF08A)],
        ).createShader(Rect.fromLTWH(x + 17, y - 16, 26, 15)),
    );

    if (kind == 'motorela' || kind == 'baobao') {
      // Cartoon canopy body
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 16, y - 22, 32, 20),
          const Radius.circular(6),
        ),
        Paint()..color = bodyColor,
      );
      // Roof cap
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 17, y - 25, 31, 6),
          const Radius.circular(4),
        ),
        Paint()..color = accentColor,
      );
      // Windshield
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 4, y - 19, 10, 9),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFFBAE6FD),
      );
      // Passenger window cutout
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 12, y - 18, 12, 8),
          const Radius.circular(2.5),
        ),
        Paint()..color = const Color(0xFF0F172A),
      );
    } else {
      // Sporty cartoon motorcycle (XRM / Barako)
      // Chassis / Tank
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 14, y - 14, 28, 9),
          const Radius.circular(5),
        ),
        Paint()..color = bodyColor,
      );
      // Accent fairing & fender
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 2, y - 18, 13, 7),
          const Radius.circular(4),
        ),
        Paint()..color = accentColor,
      );
      // Cartoon rider helmet & torso
      canvas.drawCircle(
        Offset(x - 1, y - 24),
        5.2,
        Paint()..color = accentColor,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 7, y - 19, 11, 7),
          const Radius.circular(3),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
    }

    // Glowing headlight dot
    canvas.drawCircle(
      Offset(x + 16, y - 9),
      2.6,
      Paint()..color = const Color(0xFFFEF08A),
    );

    // Two spinning spoked wheels
    _drawSpinningWheel(canvas, Offset(x - 11, y + 1), 6.0, wheelAngle);
    _drawSpinningWheel(canvas, Offset(x + 12, y + 1), 6.0, wheelAngle);
  }

  void _drawSpinningWheel(
    Canvas canvas,
    Offset center,
    double r,
    double angle,
  ) {
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFF020617));
    canvas.drawCircle(
      center,
      r * 0.56,
      Paint()..color = const Color(0xFFCBD5E1),
    );
    final spokePaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.2;
    for (int i = 0; i < 3; i++) {
      final a = angle + i * (math.pi / 3);
      canvas.drawLine(
        Offset(center.dx - math.cos(a) * r * 0.5, center.dy - math.sin(a) * r * 0.5),
        Offset(center.dx + math.cos(a) * r * 0.5, center.dy + math.sin(a) * r * 0.5),
        spokePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RunningFleetParadePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

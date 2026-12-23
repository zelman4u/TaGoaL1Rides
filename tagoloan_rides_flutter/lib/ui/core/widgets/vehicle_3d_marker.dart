import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 3D perspective running car / motorcycle model for Google Map live tracking.
/// Features extruded 3D body depth, ground shadow, forward LED headlight cones,
/// glowing taillights, directional GPS rotation, and pulsing active-passenger aura.
class Vehicle3DMapModel extends StatelessWidget {
  const Vehicle3DMapModel({
    super.key,
    required this.vehicleSlug,
    this.headingDeg = 0,
    this.hasPassenger = false,
    this.isMoving = true,
    this.size = 56,
    this.pulsePhase = 0,
  });

  final String vehicleSlug;
  final double headingDeg;
  final bool hasPassenger;
  final bool isMoving;
  final double size;
  final double pulsePhase;

  @override
  Widget build(BuildContext context) {
    final headingRad = (headingDeg * math.pi) / 180.0;
    final vibration = isMoving ? math.sin(pulsePhase * math.pi * 16) * 0.6 : 0.0;
    final haloScale = 0.85 + math.sin(pulsePhase * math.pi * 2) * 0.2;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (hasPassenger)
            Transform.scale(
              scale: haloScale,
              child: Container(
                width: size * 0.94,
                height: size * 0.94,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      BrandColors.emerald.withValues(alpha: 0.36),
                      BrandColors.primary.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0022)
              ..rotateX(0.38)
              ..rotateZ(headingRad),
            child: Transform.translate(
              offset: Offset(0, vibration),
              child: CustomPaint(
                size: Size(size * 0.78, size * 0.78),
                painter: _Vehicle3DPainter(
                  slug: vehicleSlug,
                  hasPassenger: hasPassenger,
                  isMoving: isMoving,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Vehicle3DPainter extends CustomPainter {
  _Vehicle3DPainter({
    required this.slug,
    required this.hasPassenger,
    required this.isMoving,
  });

  final String slug;
  final bool hasPassenger;
  final bool isMoving;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (slug == 'tricycle') {
      _paint3DMotorelaBaoBao(canvas, w, h);
    } else if (slug == 'motorcycle') {
      _paint3DMoto(canvas, w, h);
    } else {
      _paint3DCar(canvas, w, h);
    }
  }

  /// Distinct 3D cartoon Tagoloan Motorela / Bao-Bao 3-wheeler marker
  /// with glowing dual headlights, yellow/blue roof canopy, front tire, and rear wheels.
  void _paint3DMotorelaBaoBao(Canvas canvas, double w, double h) {
    final canopyColor = hasPassenger
        ? const Color(0xFF0284C7) // Classic Tagoloan Blue Motorela when carrying passenger
        : const Color(0xFFF59E0B); // Vibrant Yellow Bao-Bao when cruising available
    final canopyHighlight = hasPassenger
        ? const Color(0xFF38BDF8)
        : const Color(0xFFFDE047);

    // Forward dual headlight beam
    if (isMoving || hasPassenger) {
      final beam = Path()
        ..moveTo(w * 0.30, h * 0.18)
        ..lineTo(w * 0.14, -h * 0.20)
        ..lineTo(w * 0.86, -h * 0.20)
        ..lineTo(w * 0.70, h * 0.18)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0x99FEF08A), Color(0x00FEF08A)],
          ).createShader(Rect.fromLTWH(0, -h * 0.20, w, h * 0.40)),
      );
    }

    // 3D Ground Shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.20, w * 0.62, h * 0.72),
        Radius.circular(w * 0.20),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.36)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3 Tires: 1 front center + 2 rear
    final tire = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.44, h * 0.08, w * 0.12, h * 0.16),
        const Radius.circular(4),
      ),
      tire,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.15, h * 0.64, w * 0.11, h * 0.19),
        const Radius.circular(3),
      ),
      tire,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.74, h * 0.64, w * 0.11, h * 0.19),
        const Radius.circular(3),
      ),
      tire,
    );

    // Glossy 3D Canopy Roof
    final roof = Rect.fromLTWH(w * 0.22, h * 0.20, w * 0.56, h * 0.66);
    canvas.drawRRect(
      RRect.fromRectAndRadius(roof, Radius.circular(w * 0.16)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [canopyHighlight, canopyColor, BrandColors.navy],
        ).createShader(roof),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(roof, Radius.circular(w * 0.16)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Curved front windshield
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.29, h * 0.27, w * 0.42, h * 0.13),
        Radius.circular(w * 0.06),
      ),
      Paint()..color = const Color(0xFF0F172A),
    );

    // Glowing dual front headlights & rear taillight bar
    final headPaint = Paint()..color = const Color(0xFFFEF08A);
    canvas.drawCircle(Offset(w * 0.34, h * 0.21), w * 0.048, headPaint);
    canvas.drawCircle(Offset(w * 0.66, h * 0.21), w * 0.048, headPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.32, h * 0.81, w * 0.36, h * 0.045),
        const Radius.circular(2),
      ),
      Paint()..color = BrandColors.rose,
    );
  }

  void _paint3DCar(Canvas canvas, double w, double h) {
    final bodyPrimary = hasPassenger
        ? BrandColors.primary
        : (slug == 'premium'
              ? BrandColors.violet
              : const Color(0xFF1E40AF));
    final bodyRoof = hasPassenger
        ? const Color(0xFF38BDF8)
        : (slug == 'premium'
              ? const Color(0xFFA78BFA)
              : const Color(0xFF60A5FA));

    // Forward LED headlight beam cones
    if (isMoving || hasPassenger) {
      final leftBeam = Path()
        ..moveTo(w * 0.30, h * 0.16)
        ..lineTo(w * 0.14, -h * 0.22)
        ..lineTo(w * 0.42, -h * 0.22)
        ..close();
      final rightBeam = Path()
        ..moveTo(w * 0.70, h * 0.16)
        ..lineTo(w * 0.58, -h * 0.22)
        ..lineTo(w * 0.86, -h * 0.22)
        ..close();
      final beamPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            const Color(0xAAFEF08A),
            const Color(0x00FEF08A),
          ],
        ).createShader(Rect.fromLTWH(0, -h * 0.22, w, h * 0.42));
      canvas.drawPath(leftBeam, beamPaint);
      canvas.drawPath(rightBeam, beamPaint);
    }

    // 3D Ground Shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.20, h * 0.19, w * 0.68, h * 0.76),
        Radius.circular(w * 0.22),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 4 Tires protruding slightly
    final tirePaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.15, h * 0.22, w * 0.10, h * 0.18),
        const Radius.circular(3),
      ),
      tirePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.75, h * 0.22, w * 0.10, h * 0.18),
        const Radius.circular(3),
      ),
      tirePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.15, h * 0.64, w * 0.10, h * 0.18),
        const Radius.circular(3),
      ),
      tirePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.75, h * 0.64, w * 0.10, h * 0.18),
        const Radius.circular(3),
      ),
      tirePaint,
    );

    // 3D Extruded Lower Chassis Depth
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.18, h * 0.15, w * 0.64, h * 0.75),
        Radius.circular(w * 0.20),
      ),
      Paint()..color = BrandColors.navy,
    );

    // Main Metallic Upper Car Body
    final bodyRect = Rect.fromLTWH(w * 0.20, h * 0.12, w * 0.60, h * 0.73);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.19)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bodyRoof, bodyPrimary, BrandColors.navy],
        ).createShader(bodyRect),
    );

    // White Crisp Outline
    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.19)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Panoramic Front Windshield
    final frontGlass = Path()
      ..moveTo(w * 0.29, h * 0.34)
      ..lineTo(w * 0.71, h * 0.34)
      ..lineTo(w * 0.66, h * 0.45)
      ..lineTo(w * 0.34, h * 0.45)
      ..close();
    canvas.drawPath(frontGlass, Paint()..color = const Color(0xFF0F172A));
    canvas.drawPath(
      frontGlass,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x88E0F2FE), Color(0x110F172A)],
        ).createShader(Rect.fromLTWH(w * 0.29, h * 0.34, w * 0.42, h * 0.12)),
    );

    // 3D Elevated Cabin Roof
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.32, h * 0.44, w * 0.36, h * 0.21),
        Radius.circular(w * 0.08),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.92), bodyRoof],
        ).createShader(Rect.fromLTWH(w * 0.32, h * 0.44, w * 0.36, h * 0.21)),
    );

    // Rear Glass
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.33, h * 0.66, w * 0.34, h * 0.09),
        Radius.circular(w * 0.04),
      ),
      Paint()..color = const Color(0xFF0F172A),
    );

    // Glowing Headlights & Taillights
    final headPaint = Paint()..color = const Color(0xFFFEF08A);
    canvas.drawCircle(Offset(w * 0.31, h * 0.17), w * 0.048, headPaint);
    canvas.drawCircle(Offset(w * 0.69, h * 0.17), w * 0.048, headPaint);

    final tailPaint = Paint()..color = BrandColors.rose;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.27, h * 0.80, w * 0.13, h * 0.04),
        const Radius.circular(2),
      ),
      tailPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.60, h * 0.80, w * 0.13, h * 0.04),
        const Radius.circular(2),
      ),
      tailPaint,
    );

    // Passenger-on-board green roof beacon
    if (hasPassenger) {
      canvas.drawCircle(
        Offset(w * 0.50, h * 0.54),
        w * 0.07,
        Paint()..color = BrandColors.emerald,
      );
      canvas.drawCircle(
        Offset(w * 0.50, h * 0.54),
        w * 0.07,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  void _paint3DMoto(Canvas canvas, double w, double h) {
    // Headlight cone
    if (isMoving || hasPassenger) {
      final beam = Path()
        ..moveTo(w * 0.50, h * 0.14)
        ..lineTo(w * 0.25, -h * 0.24)
        ..lineTo(w * 0.75, -h * 0.24)
        ..close();
      canvas.drawPath(
        beam,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xAAFEF08A), Color(0x00FEF08A)],
          ).createShader(Rect.fromLTWH(0, -h * 0.24, w, h * 0.40)),
      );
    }

    // Shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.34, h * 0.18, w * 0.38, h * 0.70),
        Radius.circular(w * 0.18),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Wheels
    final wheelPaint = Paint()..color = const Color(0xFF0F172A);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.43, h * 0.10, w * 0.14, h * 0.22),
        const Radius.circular(4),
      ),
      wheelPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.43, h * 0.68, w * 0.14, h * 0.22),
        const Radius.circular(4),
      ),
      wheelPaint,
    );

    // Handlebars
    canvas.drawLine(
      Offset(w * 0.26, h * 0.32),
      Offset(w * 0.74, h * 0.32),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );

    // 3D Chassis
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.36, h * 0.24, w * 0.28, h * 0.54),
        Radius.circular(w * 0.14),
      ),
      Paint()
        ..color = hasPassenger ? BrandColors.primary : BrandColors.sky,
    );

    // Rider Helmet
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.48),
      w * 0.13,
      Paint()..color = BrandColors.navy,
    );
    canvas.drawCircle(
      Offset(w * 0.50, h * 0.48),
      w * 0.13,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Passenger Helmet when carrying passenger!
    if (hasPassenger) {
      canvas.drawCircle(
        Offset(w * 0.50, h * 0.68),
        w * 0.11,
        Paint()..color = BrandColors.emerald,
      );
      canvas.drawCircle(
        Offset(w * 0.50, h * 0.68),
        w * 0.11,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Vehicle3DPainter oldDelegate) =>
      oldDelegate.slug != slug ||
      oldDelegate.hasPassenger != hasPassenger ||
      oldDelegate.isMoving != isMoving;
}

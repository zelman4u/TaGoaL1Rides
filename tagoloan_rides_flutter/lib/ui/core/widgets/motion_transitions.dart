import 'dart:math' as math;

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Systematic modern operations motion & transition kit used across
/// Tagoloan Rides (Buy-Again ↔ Make New Order transitions, nearest-store
/// suggestion cards, rider availability commitment flows, and post-service
/// 1-minute cooldown countdowns).
class SystematicFadeSlideSwitcher extends StatelessWidget {
  const SystematicFadeSlideSwitcher({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 320),
    this.transitionType = SharedAxisTransitionType.horizontal,
  });

  final Widget child;
  final Duration duration;
  final SharedAxisTransitionType transitionType;

  @override
  Widget build(BuildContext context) {
    return PageTransitionSwitcher(
      duration: duration,
      transitionBuilder: (child, primaryAnimation, secondaryAnimation) =>
          SharedAxisTransition(
            animation: primaryAnimation,
            secondaryAnimation: secondaryAnimation,
            transitionType: transitionType,
            fillColor: Colors.transparent,
            child: child,
          ),
      child: child,
    );
  }
}

/// Staggered entrance animation for operational cards (recommendations, saved
/// orders, alternative nearest-store picks, and dispatch items).
class SystematicStaggerCard extends StatelessWidget {
  const SystematicStaggerCard({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delayMs = (index * 55).clamp(0, 280);
    return child
        .animate(delay: Duration(milliseconds: delayMs))
        .fadeIn(duration: 280.ms, curve: Curves.easeOutCubic)
        .slideY(begin: 0.06, end: 0, duration: 300.ms, curve: Curves.easeOutCubic);
  }
}

/// Animated tactile spring scale wrapper for high-intent operational buttons
/// (e.g. "Buy Again", "Order from Nearest Store", "Go Available").
class SystematicPressScale extends StatefulWidget {
  const SystematicPressScale({
    super.key,
    required this.onTap,
    required this.child,
    this.enabled = true,
  });

  final VoidCallback? onTap;
  final Widget child;
  final bool enabled;

  @override
  State<SystematicPressScale> createState() => _SystematicPressScaleState();
}

class _SystematicPressScaleState extends State<SystematicPressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.enabled && widget.onTap != null
          ? (_) => setState(() => _pressed = true)
          : null,
      onTapUp: widget.enabled && widget.onTap != null
          ? (_) => setState(() => _pressed = false)
          : null,
      onTapCancel: () {
        if (_pressed) setState(() => _pressed = false);
      },
      onTap: widget.enabled ? widget.onTap : null,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Smooth animated circular progress ring for Rider 1-minute post-service
/// cooldown timer (00:60 → 00:00) with crisp tabular countdown display.
class SystematicCooldownRing extends StatelessWidget {
  const SystematicCooldownRing({
    super.key,
    required this.remainingSeconds,
    this.totalSeconds = 60,
    this.size = 54,
    this.accentColor = const Color(0xFFF59E0B),
  });

  final int remainingSeconds;
  final int totalSeconds;
  final double size;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final safeRem = remainingSeconds.clamp(0, totalSeconds);
    final progress = totalSeconds > 0 ? safeRem / totalSeconds : 0.0;
    final mins = safeRem ~/ 60;
    final secs = (safeRem % 60).toString().padLeft(2, '0');

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: progress),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        builder: (context, animatedProgress, _) {
          return CustomPaint(
            painter: _CooldownRingPainter(
              progress: animatedProgress,
              accentColor: accentColor,
            ),
            child: Center(
              child: Text(
                '$mins:$secs',
                style: TextStyle(
                  fontSize: size * 0.24,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CooldownRingPainter extends CustomPainter {
  const _CooldownRingPainter({
    required this.progress,
    required this.accentColor,
  });

  final double progress;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 6) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5,
    );

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = accentColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CooldownRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accentColor != accentColor;
}

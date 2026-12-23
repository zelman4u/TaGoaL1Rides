import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Seamless edge-to-edge dark violet Tagoloan Rides launch screen.
///
/// Modern, elegant word-by-word riding-left opening animation:
///  1. Starts cleanly AFTER the first painted frame so Web & Mobile users
///     always watch the full riding motion from frame 0.
///  2. Word 1 ("TAGOLOAN") glides smoothly from right -> left across center
///     like a sleek motorcycle cruising along a dark-violet night highway,
///     complete with an aerodynamic forward lean, subtle suspension float,
///     headlight glow, and twin golden-violet speed wake trails.
///  3. Word 2 ("RIDES") launches word-by-word right behind in metallic gold,
///     riding smoothly to the left over a glowing golden road horizon line.
///  4. Both words cruise seamlessly leftward as the borderless blended
///     Tagoloan Rides emblem glides into center stage — zero boxes or frames.
class MotorcycleSplashLoader extends StatefulWidget {
  const MotorcycleSplashLoader({
    super.key,
    this.title = 'TAGOLOAN RIDES',
    this.subtitle = 'Starting your ride experience...',
  });

  final String title;
  final String subtitle;

  @override
  State<MotorcycleSplashLoader> createState() => _MotorcycleSplashLoaderState();
}

class _MotorcycleSplashLoaderState extends State<MotorcycleSplashLoader>
    with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _cruiseCtrl;

  static const Color _violetDeep = Color(0xFF12052C);
  static const Color _violetMid = Color(0xFF1D0A45);
  static const Color _violetGlow = Color(0xFF3E188A);
  static const Color _goldAccent = Color(0xFFFFC107);
  static const Color _goldLight = Color(0xFFFFF3B0);
  static const Color _goldBright = Color(0xFFFFD54F);

  static const String _word1 = 'TAGOLOAN';
  static const String _word2 = 'RIDES';

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    _cruiseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();

    // Begin kinetic riding sequence right after the first painted frame so
    // Flutter Web cold loads never skip the beginning of the animation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _introCtrl.forward();
    });
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _cruiseCtrl.dispose();
    super.dispose();
  }

  /// Renders a single word riding smoothly from right -> center -> left with
  /// an aerodynamic forward lean, luminous headlight bloom, and tapered speed wake.
  Widget _buildRidingWord({
    required String word,
    required double t,
    required double enterStart,
    required double enterEnd,
    required double exitStart,
    required double exitEnd,
    required double stageWidth,
    required double fontSize,
    required bool isGold,
    required double cruisePhase,
  }) {
    final enterRaw =
        ((t - enterStart) / (enterEnd - enterStart)).clamp(0.0, 1.0);
    final enterEase = Curves.easeOutCubic.transform(enterRaw);

    final exitRaw = ((t - exitStart) / (exitEnd - exitStart)).clamp(0.0, 1.0);
    final exitEase = Curves.easeInCubic.transform(exitRaw);

    // Continuous unmistakable leftward motion:
    //  - glides in from right (+0.85 * stageWidth -> +18)
    //  - cruises steadily leftward across center (+18 -> -26)
    //  - accelerates smoothly away to the left (-26 -> -0.82 * stageWidth)
    final cruiseProgress =
        ((t - enterStart) / (exitEnd - enterStart)).clamp(0.0, 1.0);
    final enterDx = (1.0 - enterEase) * (stageWidth * 0.82);
    final cruiseDx = 18.0 - cruiseProgress * 44.0;
    final exitDx = -exitEase * (stageWidth * 0.78);
    final totalDx = enterDx + cruiseDx + exitDx;

    // Gentle motorcycle suspension glide while cruising
    final roadBob = math.sin(cruisePhase * math.pi * 4 + (isGold ? 1.4 : 0.0)) *
        (1.0 - exitEase) *
        2.0;

    // Sleek forward lean into the leftward riding direction
    final leanX = -(0.18 * (1.0 - enterEase) + 0.08 + 0.16 * exitEase);

    // Crisp fade-in as word enters from right, dissolves gracefully as it rides off left
    final fadeIn = Curves.easeOut.transform((enterRaw * 2.5).clamp(0.0, 1.0));
    final fadeOut = 1.0 - Curves.easeIn.transform(exitRaw);
    final opacity = (fadeIn * fadeOut).clamp(0.0, 1.0);

    // Wake trails lengthen during fast entry/exit and stay sleek while cruising
    final wakeFactor =
        ((1.0 - enterEase) * 0.95 + exitEase * 0.95 + 0.35).clamp(0.0, 1.0);

    final textWidget = Text(
      word,
      maxLines: 1,
      style: TextStyle(
        fontSize: fontSize,
        fontWeight: FontWeight.w900,
        letterSpacing: isGold ? 6.5 : 3.4,
        height: 1.04,
        color: Colors.white,
        shadows: [
          Shadow(
            color: (isGold ? _goldAccent : const Color(0xFF9D7BFF)).withValues(
              alpha: 0.68,
            ),
            blurRadius: 22,
            offset: const Offset(-2, 4),
          ),
          const Shadow(
            color: Color(0xBB080218),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
    );

    final styledWord = isGold
        ? ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [_goldLight, _goldBright, Color(0xFFF59E0B)],
              stops: [0.0, 0.52, 1.0],
            ).createShader(bounds),
            child: textWidget,
          )
        : ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Colors.white, Color(0xFFF3E8FF), Color(0xFFC4B5FD)],
              stops: [0.0, 0.6, 1.0],
            ).createShader(bounds),
            child: textWidget,
          );

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(totalDx, roadBob),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Soft leading headlight beam on the left nose of the riding word
            Container(
              width: 14 * wakeFactor,
              height: 4,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [
                    (isGold ? _goldLight : Colors.white)
                        .withValues(alpha: 0.72 * wakeFactor),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.skewX(leanX),
              child: styledWord,
            ),
            // Twin tapered aerodynamic light trails streaming off the right tail
            SizedBox(width: 8 * wakeFactor),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SpeedWakeLine(
                  width: (isGold ? 54 : 68) * wakeFactor,
                  height: 2.4,
                  color: isGold ? _goldBright : const Color(0xFFD8B4FE),
                  opacity: 0.85 * wakeFactor,
                ),
                const SizedBox(height: 5),
                _SpeedWakeLine(
                  width: (isGold ? 34 : 44) * wakeFactor,
                  height: 1.5,
                  color: isGold ? _goldAccent : const Color(0xFF8B5CF6),
                  opacity: 0.56 * wakeFactor,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _violetDeep,
      body: SizedBox.expand(
        child: AnimatedBuilder(
          animation: Listenable.merge([_introCtrl, _cruiseCtrl]),
          builder: (context, _) {
            final t = _introCtrl.value;
            final cruise = _cruiseCtrl.value;
            final pulse = (math.sin(cruise * math.pi * 2) + 1.0) * 0.5;

            // Golden horizon road line sweeps under the riding words
            final horizonT = ((t - 0.08) / 0.68).clamp(0.0, 1.0);

            // Radiant reveal ring right as the riding words hand off to the emblem
            final revealRingT = ((t - 0.66) / 0.26).clamp(0.0, 1.0);

            // Official blended Tagoloan Rides emblem glides smoothly in from right -> center
            final logoRaw = ((t - 0.68) / 0.26).clamp(0.0, 1.0);
            final logoEase = Curves.easeOutCubic.transform(logoRaw);
            final logoDx = (1.0 - logoEase) * 42.0;
            final logoScale = logoRaw <= 0
                ? 0.84
                : (0.84 + Curves.easeOutBack.transform(logoRaw) * 0.16) *
                      (logoRaw >= 1.0
                          ? (0.99 + math.sin(cruise * math.pi * 2) * 0.015)
                          : 1.0);
            final logoOpacity = Curves.easeOutCubic.transform(
              (logoRaw * 1.45).clamp(0.0, 1.0),
            );

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Seamless dark-violet night highway atmosphere + continuous leftward streaks
                CustomPaint(
                  size: Size.infinite,
                  painter: _DarkVioletRidingBackdropPainter(
                    cruise: cruise,
                    pulse: pulse,
                    ringProgress: revealRingT,
                    logoReveal: logoOpacity,
                  ),
                ),

                // 2. Center stage: Word-by-word "TAGOLOAN" -> "RIDES" riding left -> blended emblem
                SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final short = constraints.maxHeight < 500;
                      final narrow = constraints.maxWidth < 360;
                      final logoSize = math
                          .min(
                            constraints.maxWidth * 0.64,
                            constraints.maxHeight * 0.44,
                          )
                          .clamp(160.0, 280.0);
                      final word1Size = narrow ? 30.0 : (short ? 32.0 : 42.0);
                      final word2Size = narrow ? 36.0 : (short ? 38.0 : 50.0);

                      return Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: short ? 14 : 28,
                        ),
                        child: Column(
                          children: [
                            const Spacer(flex: 3),
                            SizedBox(
                              height: logoSize,
                              width: double.infinity,
                              child: ClipRect(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Act 1 & 2: Word-by-word "TAGOLOAN" then "RIDES" riding to the left
                                    if (t < 0.88)
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            _buildRidingWord(
                                              word: _word1,
                                              t: t,
                                              enterStart: 0.00,
                                              enterEnd: 0.34,
                                              exitStart: 0.56,
                                              exitEnd: 0.78,
                                              stageWidth: constraints.maxWidth,
                                              fontSize: word1Size,
                                              isGold: false,
                                              cruisePhase: cruise,
                                            ),
                                            const SizedBox(height: 6),
                                            _buildRidingWord(
                                              word: _word2,
                                              t: t,
                                              enterStart: 0.20,
                                              enterEnd: 0.52,
                                              exitStart: 0.64,
                                              exitEnd: 0.85,
                                              stageWidth: constraints.maxWidth,
                                              fontSize: word2Size,
                                              isGold: true,
                                              cruisePhase: cruise,
                                            ),
                                            const SizedBox(height: 14),
                                            // Sleek glowing golden road horizon gliding left beneath
                                            Opacity(
                                              opacity:
                                                  (math.sin(horizonT * math.pi) *
                                                          0.92)
                                                      .clamp(0.0, 1.0),
                                              child: Container(
                                                width:
                                                    (constraints.maxWidth * 0.62)
                                                        .clamp(150.0, 260.0),
                                                height: 2.2,
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                  gradient: const LinearGradient(
                                                    colors: [
                                                      Colors.transparent,
                                                      _goldLight,
                                                      _goldAccent,
                                                      Color(0xFF8B5CF6),
                                                      Colors.transparent,
                                                    ],
                                                    stops: [
                                                      0.0,
                                                      0.22,
                                                      0.50,
                                                      0.80,
                                                      1.0,
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                    // Act 3: Official transparent blended Tagoloan Rides emblem (ZERO box!)
                                    if (logoOpacity > 0.005)
                                      Opacity(
                                        opacity: logoOpacity,
                                        child: Transform.translate(
                                          offset: Offset(logoDx, 0),
                                          child: Transform.scale(
                                            scale: logoScale,
                                            child: Image.asset(
                                              'assets/images/branding/tagoloan_rides_logo.png',
                                              width: logoSize,
                                              height: logoSize,
                                              fit: BoxFit.contain,
                                              filterQuality: FilterQuality.high,
                                              errorBuilder: (_, _, _) => Icon(
                                                Icons.two_wheeler_rounded,
                                                size: logoSize * 0.45,
                                                color: _goldAccent,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(flex: 2),
                            // Minimal refined status & slim gold progress track
                            Text(
                              widget.title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: short ? 13.5 : 15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                                color: Colors.white.withValues(alpha: 0.92),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.subtitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: short ? 11.5 : 12.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.68),
                              ),
                            ),
                            SizedBox(height: short ? 10 : 14),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: (constraints.maxWidth * 0.52).clamp(
                                  130,
                                  210,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  minHeight: 3.5,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.14,
                                  ),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        _goldAccent,
                                      ),
                                ),
                              ),
                            ),
                            SizedBox(height: short ? 6 : 16),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SpeedWakeLine extends StatelessWidget {
  const _SpeedWakeLine({
    required this.width,
    required this.height,
    required this.color,
    required this.opacity,
  });

  final double width;
  final double height;
  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    if (width <= 1 || opacity <= 0.01) return const SizedBox.shrink();
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            color.withValues(alpha: opacity),
            color.withValues(alpha: 0.0),
          ],
        ),
      ),
    );
  }
}

class _DarkVioletRidingBackdropPainter extends CustomPainter {
  const _DarkVioletRidingBackdropPainter({
    required this.cruise,
    required this.pulse,
    required this.ringProgress,
    required this.logoReveal,
  });

  final double cruise;
  final double pulse;
  final double ringProgress;
  final double logoReveal;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width * 0.5, size.height * 0.46);
    final baseRadius = math.max(size.width, size.height);

    // 1. Rich seamless dark-violet radial canvas
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.08),
          radius: 0.96,
          colors: [
            _MotorcycleSplashLoaderState._violetGlow,
            _MotorcycleSplashLoaderState._violetMid,
            _MotorcycleSplashLoaderState._violetDeep,
          ],
          stops: [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // 2. Subtle ambient violet-gold glow behind center stage
    final glowRadius = baseRadius * (0.26 + pulse * 0.03 + logoReveal * 0.09);
    canvas.drawCircle(
      center,
      glowRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF7C3AED).withValues(
              alpha: 0.24 + logoReveal * 0.12 + pulse * 0.05,
            ),
            const Color(0xFFFFB703).withValues(
              alpha: 0.07 + logoReveal * 0.08 + pulse * 0.03,
            ),
            Colors.transparent,
          ],
          stops: const [0.0, 0.46, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: glowRadius)),
    );

    // 3. Sleek night-highway speed streaks gliding continuously to the LEFT
    for (int i = 0; i < 8; i++) {
      final yFrac = 0.22 + (i * 0.075);
      final y = size.height * yFrac;
      final streakLen = 62.0 + (i % 3) * 38.0;
      final speed = 1.0 + (i % 2) * 0.4;
      final phase = (cruise * speed + i * 0.16) % 1.0;
      // Moves right -> left cleanly across the entire screen
      final x = size.width + streakLen - phase * (size.width + streakLen * 2.2);
      final isGoldStreak = i == 2 || i == 5;
      final baseColor = isGoldStreak
          ? const Color(0xFFFFD54F)
          : const Color(0xFFA78BFA);
      final streakRect = Rect.fromLTWH(x, y, streakLen, isGoldStreak ? 1.8 : 1.1);
      canvas.drawRRect(
        RRect.fromRectAndRadius(streakRect, const Radius.circular(999)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              baseColor.withValues(alpha: isGoldStreak ? 0.34 : 0.20),
              baseColor.withValues(alpha: 0.0),
            ],
          ).createShader(streakRect),
      );
    }

    // 4. Elegant luminous reveal ring right as the riding words morph into the logo
    if (ringProgress > 0 && ringProgress < 1) {
      final eased = Curves.easeOutCubic.transform(ringProgress);
      final ringRadius =
          28.0 + eased * (math.min(size.width, size.height) * 0.48);
      final ringAlpha = (1.0 - eased).clamp(0.0, 1.0);
      canvas.drawCircle(
        center,
        ringRadius,
        Paint()
          ..color = const Color(0xFFFFC107).withValues(alpha: ringAlpha * 0.38)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6 * (1.0 - eased * 0.6),
      );
      canvas.drawCircle(
        center,
        ringRadius * 0.74,
        Paint()
          ..color = const Color(0xFFA78BFA).withValues(alpha: ringAlpha * 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DarkVioletRidingBackdropPainter oldDelegate) =>
      oldDelegate.cruise != cruise ||
      oldDelegate.pulse != pulse ||
      oldDelegate.ringProgress != ringProgress ||
      oldDelegate.logoReveal != logoReveal;
}

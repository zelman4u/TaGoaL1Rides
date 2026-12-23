import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';

/// A single live contextual stop anchored to an actual widget on screen via [GlobalKey].
/// Supports real app transitions ([onBeforeShow]) such as switching tabs, toggling service
/// modes (Rush Board / Pa-Ride / Pa-Sugo), and auto-scrolling the target into view before
/// gliding the glowing spotlight & animated pointer directly onto it.
class GuidedTourStop {
  const GuidedTourStop({
    required this.targetKey,
    required this.stepBadge,
    required this.title,
    required this.description,
    required this.icon,
    this.accent = BrandColors.primary,
    this.stepId,
    this.stepBadgeCeb,
    this.titleCeb,
    this.descriptionCeb,
    this.pointerLabel,
    this.pointerLabelCeb,
    this.onBeforeShow,
    this.autoScroll = true,
  });

  final GlobalKey targetKey;
  final String stepBadge;
  final String title;
  final String description;
  final IconData icon;
  final Color accent;
  final String? stepId;
  final String? stepBadgeCeb;
  final String? titleCeb;
  final String? descriptionCeb;
  final String? pointerLabel;
  final String? pointerLabelCeb;
  final Future<void> Function()? onBeforeShow;
  final bool autoScroll;

  String badgeFor(String lang) =>
      lang == 'ceb' && (stepBadgeCeb?.isNotEmpty ?? false)
          ? stepBadgeCeb!
          : stepBadge;

  String titleFor(String lang) =>
      lang == 'ceb' && (titleCeb?.isNotEmpty ?? false) ? titleCeb! : title;

  String descriptionFor(String lang) =>
      lang == 'ceb' && (descriptionCeb?.isNotEmpty ?? false)
          ? descriptionCeb!
          : description;

  String? pointerFor(String lang) =>
      lang == 'ceb' && (pointerLabelCeb?.isNotEmpty ?? false)
          ? pointerLabelCeb
          : pointerLabel;
}

/// Outcome returned when the live animated app tour exits or finishes.
class GuidedTourResult {
  const GuidedTourResult({
    required this.completed,
    required this.skipped,
    required this.lastStepIndex,
    required this.language,
    this.openPractice = false,
    this.openFullGuide = false,
  });

  final bool completed;
  final bool skipped;
  final int lastStepIndex;
  final String language;
  final bool openPractice;
  final bool openFullGuide;
}

/// Launches the live, animated, screen-transitioning app introduction tour directly
/// over the running Passenger or Rider portal.
///
/// Unlike a static modal, the spotlight cutout smoothly glides across the screen from
/// widget to widget, switches real tabs/service views via [GuidedTourStop.onBeforeShow],
/// scrolls targets into view, and physically points to each real UI control with a
/// pulsing halo ring, directional speech-bubble arrow, and bouncing pointer badge.
Future<bool> showInteractiveGuidedTour(
  BuildContext context, {
  required List<GuidedTourStop> stops,
  VoidCallback? onCompleted,
  int initialStep = 0,
  String initialLanguage = 'en',
  Future<void> Function(int stepIndex, String? stepId, String language)?
      onStepChanged,
  Future<void> Function(int stepIndex, String language)? onSkipped,
  VoidCallback? onOpenPractice,
  VoidCallback? onOpenFullGuide,
  bool showLanguageToggle = true,
}) async {
  final result = await showLiveAppIntroductionTour(
    context,
    stops: stops,
    initialStep: initialStep,
    initialLanguage: initialLanguage,
    onStepChanged: onStepChanged,
    onSkipped: onSkipped,
    onOpenPractice: onOpenPractice,
    onOpenFullGuide: onOpenFullGuide,
    showLanguageToggle: showLanguageToggle,
  );
  if (result.completed) {
    onCompleted?.call();
    return true;
  }
  return false;
}

/// Detailed variant returning [GuidedTourResult] (completed / skipped / step / language /
/// post-tour action) for backend-synced first-time onboarding.
Future<GuidedTourResult> showLiveAppIntroductionTour(
  BuildContext context, {
  required List<GuidedTourStop> stops,
  int initialStep = 0,
  String initialLanguage = 'en',
  Future<void> Function(int stepIndex, String? stepId, String language)?
      onStepChanged,
  Future<void> Function(int stepIndex, String language)? onSkipped,
  VoidCallback? onOpenPractice,
  VoidCallback? onOpenFullGuide,
  bool showLanguageToggle = true,
}) async {
  if (stops.isEmpty) {
    return GuidedTourResult(
      completed: false,
      skipped: false,
      lastStepIndex: 0,
      language: initialLanguage,
    );
  }
  final safeInitial = initialStep.clamp(0, stops.length - 1);
  final res = await showGeneralDialog<GuidedTourResult>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Live Interactive App Introduction',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogCtx, _, _) => _InteractiveGuidedTourOverlay(
      stops: stops,
      initialStep: safeInitial,
      initialLanguage: initialLanguage,
      onStepChanged: onStepChanged,
      onSkipped: onSkipped,
      onOpenPractice: onOpenPractice,
      onOpenFullGuide: onOpenFullGuide,
      showLanguageToggle: showLanguageToggle,
    ),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
  return res ??
      GuidedTourResult(
        completed: false,
        skipped: true,
        lastStepIndex: safeInitial,
        language: initialLanguage,
      );
}

class _InteractiveGuidedTourOverlay extends StatefulWidget {
  const _InteractiveGuidedTourOverlay({
    required this.stops,
    required this.initialStep,
    required this.initialLanguage,
    this.onStepChanged,
    this.onSkipped,
    this.onOpenPractice,
    this.onOpenFullGuide,
    this.showLanguageToggle = true,
  });

  final List<GuidedTourStop> stops;
  final int initialStep;
  final String initialLanguage;
  final Future<void> Function(int stepIndex, String? stepId, String language)?
      onStepChanged;
  final Future<void> Function(int stepIndex, String language)? onSkipped;
  final VoidCallback? onOpenPractice;
  final VoidCallback? onOpenFullGuide;
  final bool showLanguageToggle;

  @override
  State<_InteractiveGuidedTourOverlay> createState() =>
      _InteractiveGuidedTourOverlayState();
}

class _InteractiveGuidedTourOverlayState
    extends State<_InteractiveGuidedTourOverlay>
    with TickerProviderStateMixin {
  late int _index;
  late String _lang;
  bool _transitioning = false;

  /// Smooth spotlight glide between previous target Rect and current target Rect.
  late final AnimationController _glideCtrl;
  late final Animation<double> _glideCurve;

  /// Gentle continuous pulse for halo glow + bouncing directional pointer.
  late final AnimationController _pulseCtrl;

  Rect? _fromRect;
  Rect? _toRect;
  Color _fromAccent = BrandColors.primary;
  Color _toAccent = BrandColors.primary;

  @override
  void initState() {
    super.initState();
    _index = widget.initialStep;
    _lang = widget.initialLanguage;
    _fromAccent = widget.stops[_index].accent;
    _toAccent = widget.stops[_index].accent;

    _glideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _glideCurve = CurvedAnimation(
      parent: _glideCtrl,
      curve: Curves.easeInOutCubicEmphasized,
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activateStop(_index, initial: true);
    });
  }

  @override
  void dispose() {
    _glideCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Rect? _resolveTargetRect(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return null;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize || !ro.attached) return null;
    final offset = ro.localToGlobal(Offset.zero);
    if (!offset.dx.isFinite || !offset.dy.isFinite) return null;
    return offset & ro.size;
  }

  Rect? _currentAnimatedRect() {
    if (_toRect == null) return null;
    if (_fromRect == null) return _toRect;
    return Rect.lerp(_fromRect, _toRect, _glideCurve.value);
  }

  Future<void> _activateStop(int nextIndex, {bool initial = false}) async {
    if (!mounted) return;
    final stop = widget.stops[nextIndex];
    final previousVisible = _currentAnimatedRect() ?? _toRect;
    final previousAccent = _toAccent;

    setState(() {
      _index = nextIndex;
      _transitioning = true;
    });

    // 1. Run real app screen / tab / sub-mode transition!
    if (stop.onBeforeShow != null) {
      try {
        await stop.onBeforeShow!();
      } catch (_) {}
      // Give PageTransitionSwitcher / setState a beat to mount the new tab widgets
      await Future<void>.delayed(const Duration(milliseconds: 220));
    }
    if (!mounted) return;

    // 2. Smoothly scroll target widget into view if inside a Scrollable
    if (stop.autoScroll) {
      final ctx = stop.targetKey.currentContext;
      if (ctx != null && ctx.mounted) {
        try {
          await Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: 0.28,
          );
          await Future<void>.delayed(const Duration(milliseconds: 40));
        } catch (_) {}
      }
    }
    if (!mounted) return;

    // 3. Resolve exact screen coordinates of the real widget & glide spotlight onto it
    Rect? resolved = _resolveTargetRect(stop.targetKey);
    if (resolved == null) {
      // One extra frame retry if layout just settled
      await Future<void>.delayed(const Duration(milliseconds: 90));
      if (!mounted) return;
      resolved = _resolveTargetRect(stop.targetKey);
    }

    final screen = MediaQuery.sizeOf(context);
    final inflated = resolved != null
        ? _clampRectToScreen(resolved.inflate(6), screen)
        : null;

    setState(() {
      _fromRect = initial ? inflated : (previousVisible ?? inflated);
      _toRect = inflated;
      _fromAccent = initial ? stop.accent : previousAccent;
      _toAccent = stop.accent;
      _transitioning = false;
    });

    if (!initial) {
      _glideCtrl
        ..reset()
        ..forward();
    } else {
      _glideCtrl.value = 1.0;
    }

    // 4. Sync step progress to backend if callback provided
    if (widget.onStepChanged != null) {
      try {
        await widget.onStepChanged!(nextIndex, stop.stepId, _lang);
      } catch (_) {}
    }
  }

  Rect _clampRectToScreen(Rect r, Size screen) {
    final left = r.left.clamp(4.0, math.max(4.0, screen.width - 24)).toDouble();
    final top = r.top.clamp(4.0, math.max(4.0, screen.height - 24)).toDouble();
    final right = r.right.clamp(left + 16, screen.width - 4.0).toDouble();
    final bottom = r.bottom.clamp(top + 16, screen.height - 4.0).toDouble();
    // Keep very tall cards capped so the tooltip always has comfortable room
    final maxH = screen.height * 0.44;
    final clampedBottom = (bottom - top) > maxH ? top + maxH : bottom;
    return Rect.fromLTRB(left, top, right, clampedBottom);
  }

  Future<void> _next() async {
    if (_transitioning) return;
    if (_index >= widget.stops.length - 1) {
      Navigator.of(context).pop(
        GuidedTourResult(
          completed: true,
          skipped: false,
          lastStepIndex: _index,
          language: _lang,
        ),
      );
    } else {
      await _activateStop(_index + 1);
    }
  }

  Future<void> _back() async {
    if (_transitioning || _index <= 0) return;
    await _activateStop(_index - 1);
  }

  Future<void> _exitTour({bool skipped = true}) async {
    if (skipped && widget.onSkipped != null) {
      try {
        await widget.onSkipped!(_index, _lang);
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context).pop(
      GuidedTourResult(
        completed: false,
        skipped: skipped,
        lastStepIndex: _index,
        language: _lang,
      ),
    );
  }

  void _finishAndOpenPractice() {
    Navigator.of(context).pop(
      GuidedTourResult(
        completed: true,
        skipped: false,
        lastStepIndex: _index,
        language: _lang,
        openPractice: true,
      ),
    );
    widget.onOpenPractice?.call();
  }

  void _finishAndOpenFullGuide() {
    Navigator.of(context).pop(
      GuidedTourResult(
        completed: false,
        skipped: false,
        lastStepIndex: _index,
        language: _lang,
        openFullGuide: true,
      ),
    );
    widget.onOpenFullGuide?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final stop = widget.stops[_index];
    final isLast = _index == widget.stops.length - 1;
    final compact = screen.width < 380;
    final isCeb = _lang == 'ceb';

    // Also resolve live target on very first build before post-frame completes
    final fallbackLive = _toRect ?? _resolveTargetRect(stop.targetKey)?.inflate(6);

    return Material(
      color: Colors.transparent,
      child: AnimatedBuilder(
        animation: Listenable.merge([_glideCtrl, _pulseCtrl]),
        builder: (context, _) {
          final liveHole = _currentAnimatedRect() ??
              (fallbackLive != null
                  ? _clampRectToScreen(fallbackLive, screen)
                  : null);
          final activeAccent =
              Color.lerp(_fromAccent, _toAccent, _glideCurve.value) ??
                  stop.accent;
          final pulse = _pulseCtrl.value;

          // Decide whether the coachmark bubble sits BELOW or ABOVE the highlighted widget
          final spaceBelow = liveHole != null
              ? screen.height - liveHole.bottom - pad.bottom
              : screen.height;
          final spaceAbove =
              liveHole != null ? liveHole.top - pad.top : 0.0;
          final placeBelow = liveHole == null ||
              spaceBelow >= 240 ||
              spaceBelow >= spaceAbove;

          final horizontalInset = compact ? 12.0 : 20.0;
          final cardMaxWidth = math.min(460.0, screen.width - horizontalInset * 2);
          final cardLeft = (screen.width - cardMaxWidth) / 2;

          // Compute exact X position for the directional arrow tail pointing at target center
          final targetCenterX = liveHole != null
              ? liveHole.center.dx
              : screen.width / 2;
          final arrowXInCard = (targetCenterX - cardLeft)
              .clamp(28.0, cardMaxWidth - 28.0);

          final cardTop = placeBelow
              ? (liveHole != null
                    ? (liveHole.bottom + 20).clamp(
                        pad.top + 14,
                        math.max(pad.top + 14, screen.height - pad.bottom - 245),
                      )
                    : pad.top + 72)
              : null;

          final cardBottom = !placeBelow
              ? (screen.height - liveHole.top + 20).clamp(
                  pad.bottom + 14,
                  math.max(pad.bottom + 14, screen.height - pad.top - 245),
                )
              : null;

          final bobOffset = math.sin(pulse * math.pi) * 6.0;
          final pointerText = stop.pointerFor(_lang) ??
              (isCeb ? 'Tan-awa dinhi' : 'Look right here');

          return Stack(
            children: [
              // 1. Animated morphing spotlight backdrop + pulsing glowing halo ring
              Positioned.fill(
                child: CustomPaint(
                  painter: _SpotlightBackdropPainter(
                    hole: liveHole,
                    accent: activeAccent,
                    pulse: pulse,
                  ),
                ),
              ),

              // 2. Tap directly on the highlighted real widget to advance!
              if (liveHole != null && liveHole.width > 0 && liveHole.height > 0)
                Positioned.fromRect(
                  rect: liveHole,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _next,
                    child: const SizedBox.expand(),
                  ),
                ),

              // 3. Bouncing floating pointer chip physically pointing at the highlighted widget
              if (liveHole != null && liveHole.width > 0 && liveHole.height > 0)
                Positioned(
                  left: (targetCenterX - 88).clamp(
                    10.0,
                    math.max(10.0, screen.width - 186),
                  ),
                  top: placeBelow
                      ? (liveHole.bottom + 2 - bobOffset).clamp(
                          pad.top + 8,
                          screen.height - 44,
                        )
                      : null,
                  bottom: !placeBelow
                      ? (screen.height - liveHole.top + 2 - bobOffset).clamp(
                          pad.bottom + 8,
                          screen.height - 44,
                        )
                      : null,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: activeAccent,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: activeAccent.withValues(alpha: 0.45),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            placeBelow
                                ? LucideIcons.arrowUp
                                : LucideIcons.arrowDown,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 145),
                            child: Text(
                              pointerText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 4. Floating Coachmark Card with Directional Pointer Tail
              AnimatedPositioned(
                duration: const Duration(milliseconds: 340),
                curve: Curves.easeOutCubic,
                left: horizontalInset,
                right: horizontalInset,
                top: cardTop != null ? cardTop + 14 : null,
                bottom: cardBottom != null ? cardBottom + 14 : null,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: cardMaxWidth),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Upward arrow pointing directly at the highlighted widget above
                        if (placeBelow && liveHole != null)
                          SizedBox(
                            height: 10,
                            child: CustomPaint(
                              painter: _PointerTrianglePainter(
                                tipX: arrowXInCard,
                                pointingUp: true,
                                fillColor: isDark
                                    ? BrandColors.darkSurface
                                    : Colors.white,
                                borderColor: activeAccent.withValues(alpha: 0.55),
                              ),
                            ),
                          ),
                        Container(
                          padding: EdgeInsets.all(compact ? 13 : 16),
                          decoration: BoxDecoration(
                            color:
                                isDark ? BrandColors.darkSurface : Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: activeAccent.withValues(alpha: 0.52),
                              width: 1.6,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.34),
                                blurRadius: 28,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0.03, 0),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: Column(
                              key: ValueKey('${_index}_$_lang'),
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Progress strip + EN/Bisaya toggle + Close
                                Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: activeAccent.withValues(
                                          alpha: 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        stop.icon,
                                        size: 17,
                                        color: activeAccent,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${stop.badgeFor(_lang)} · ${_index + 1}/${widget.stops.length}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.4,
                                              color: activeAccent,
                                            ),
                                          ),
                                          Text(
                                            stop.titleFor(_lang),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTheme.displayStyle(
                                              fontSize: compact ? 14.5 : 16,
                                              color: isDark
                                                  ? Colors.white
                                                  : BrandColors.navy,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (widget.showLanguageToggle)
                                      InkWell(
                                        borderRadius: BorderRadius.circular(999),
                                        onTap: () => setState(
                                          () => _lang = _lang == 'en'
                                              ? 'ceb'
                                              : 'en',
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: activeAccent.withValues(
                                              alpha: 0.12,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            _lang == 'ceb' ? 'Bisaya' : 'EN',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: activeAccent,
                                            ),
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 2),
                                    IconButton(
                                      tooltip: isCeb ? 'I-skip ang Tour' : 'Exit Tour',
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 30,
                                        minHeight: 30,
                                      ),
                                      onPressed: () => _exitTour(skipped: true),
                                      icon: const Icon(LucideIcons.x, size: 17),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    minHeight: 4,
                                    value: (_index + 1) / widget.stops.length,
                                    backgroundColor:
                                        activeAccent.withValues(alpha: 0.14),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      activeAccent,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  stop.descriptionFor(_lang),
                                  style: TextStyle(
                                    fontSize: compact ? 12.2 : 12.8,
                                    height: 1.44,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                // Action row (zero-overflow responsive Wrap)
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 6,
                                  runSpacing: 8,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_index > 0)
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                            ),
                                            onPressed: _back,
                                            child: Text(
                                              isCeb ? 'Balik' : 'Back',
                                            ),
                                          ),
                                        if (!isLast) ...[
                                          if (_index > 0)
                                            const SizedBox(width: 4),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                            ),
                                            onPressed: _next,
                                            child: Text(
                                              isCeb
                                                  ? 'Laktawi'
                                                  : 'Skip Step',
                                            ),
                                          ),
                                        ],
                                        if (isLast &&
                                            widget.onOpenPractice != null)
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                            ),
                                            onPressed: _finishAndOpenPractice,
                                            icon: const Icon(
                                              LucideIcons.flaskConical,
                                              size: 13,
                                            ),
                                            label: Text(
                                              isCeb ? 'Praktis' : 'Practice',
                                            ),
                                          ),
                                      ],
                                    ),
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: activeAccent,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                      onPressed: _next,
                                      icon: Icon(
                                        isLast
                                            ? LucideIcons.circleCheck
                                            : LucideIcons.arrowRight,
                                        size: 15,
                                      ),
                                      label: Text(
                                        isLast
                                            ? (isCeb
                                                  ? 'Human & Sugdi'
                                                  : 'Finish Tour')
                                            : (isCeb ? 'Sunod' : 'Next'),
                                      ),
                                    ),
                                  ],
                                ),
                                if (widget.onOpenFullGuide != null && _index == 0) ...[
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: InkWell(
                                      onTap: _finishAndOpenFullGuide,
                                      child: Text(
                                        isCeb
                                            ? 'Gusto ug kompleto nga 13/14-step nga giya? Ablihi dinhi →'
                                            : 'Prefer the full step-by-step illustrated guide? Open here →',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: activeAccent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        // Downward arrow pointing directly at the highlighted widget below
                        if (!placeBelow)
                          SizedBox(
                            height: 10,
                            child: CustomPaint(
                              painter: _PointerTrianglePainter(
                                tipX: arrowXInCard,
                                pointingUp: false,
                                fillColor: isDark
                                    ? BrandColors.darkSurface
                                    : Colors.white,
                                borderColor: activeAccent.withValues(alpha: 0.55),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SpotlightBackdropPainter extends CustomPainter {
  const _SpotlightBackdropPainter({
    this.hole,
    required this.accent,
    this.pulse = 0.0,
  });

  final Rect? hole;
  final Color accent;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    if (hole != null && hole!.width > 0 && hole!.height > 0) {
      final rrect = RRect.fromRectAndRadius(hole!, const Radius.circular(18));
      final holePath = Path()..addRRect(rrect);
      final combined = Path.combine(PathOperation.difference, full, holePath);
      canvas.drawPath(
        combined,
        Paint()..color = Colors.black.withValues(alpha: 0.68),
      );

      // Soft pulsing outer glow ring
      final outerInflate = 3.0 + pulse * 6.0;
      final outerRRect = RRect.fromRectAndRadius(
        hole!.inflate(outerInflate),
        Radius.circular(18 + outerInflate * 0.5),
      );
      canvas.drawRRect(
        outerRRect,
        Paint()
          ..color = accent.withValues(alpha: 0.42 - pulse * 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );

      // Crisp inner highlight border
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
    } else {
      canvas.drawPath(
        full,
        Paint()..color = Colors.black.withValues(alpha: 0.68),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightBackdropPainter oldDelegate) =>
      oldDelegate.hole != hole ||
      oldDelegate.accent != accent ||
      oldDelegate.pulse != pulse;
}

class _PointerTrianglePainter extends CustomPainter {
  const _PointerTrianglePainter({
    required this.tipX,
    required this.pointingUp,
    required this.fillColor,
    required this.borderColor,
  });

  final double tipX;
  final bool pointingUp;
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    const halfWidth = 10.0;
    final clampedX =
        tipX.clamp(16.0, math.max(16.0, size.width - 16.0)).toDouble();
    final path = Path();
    if (pointingUp) {
      path
        ..moveTo(clampedX - halfWidth, size.height)
        ..lineTo(clampedX, 0)
        ..lineTo(clampedX + halfWidth, size.height)
        ..close();
    } else {
      path
        ..moveTo(clampedX - halfWidth, 0)
        ..lineTo(clampedX, size.height)
        ..lineTo(clampedX + halfWidth, 0)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = fillColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _PointerTrianglePainter oldDelegate) =>
      oldDelegate.tipX != tipX ||
      oldDelegate.pointingUp != pointingUp ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor;
}

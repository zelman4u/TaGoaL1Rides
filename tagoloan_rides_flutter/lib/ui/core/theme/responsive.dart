import 'package:flutter/material.dart';

/// Window-size adaptive helpers following Flutter responsive layout guidelines.
/// All decisions are strictly derived from `MediaQuery.sizeOf(context)` / `LayoutBuilder`
/// rather than hardware checks so every phone model, foldable, and tablet renders consistently.
class AppResponsive {
  AppResponsive._();

  static const double compactPhoneMax = 360.0;
  static const double phoneMax = 600.0;
  static const double tabletMax = 1024.0;

  static bool isCompactPhone(BuildContext context) =>
      MediaQuery.sizeOf(context).width < compactPhoneMax;

  static bool isTabletOrLarger(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= phoneMax;

  static double pagePadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < compactPhoneMax) return 12.0;
    if (w < phoneMax) return 16.0;
    return 24.0;
  }

  /// Scales map preview height cleanly across short landscape phones,
  /// compact 5-inch phones, tall Pro Max phones, and tablets.
  static double adaptiveMapHeight(
    BuildContext context, {
    double minHeight = 185,
    double maxHeight = 290,
  }) {
    final h = MediaQuery.sizeOf(context).height;
    return (h * 0.30).clamp(minHeight, maxHeight);
  }

  /// Scales showcase stage height cleanly across screen heights.
  static double adaptiveShowcaseHeight(
    BuildContext context, {
    double minHeight = 148,
    double maxHeight = 210,
  }) {
    final h = MediaQuery.sizeOf(context).height;
    return (h * 0.22).clamp(minHeight, maxHeight);
  }
}

/// Constrains mobile portal views (Passenger & Rider) to a comfortable max width
/// on tablets/foldables/desktops while filling 100% width with SafeArea respect on phones.
class ResponsivePortalBody extends StatelessWidget {
  const ResponsivePortalBody({
    super.key,
    required this.child,
    this.maxWidth = 720,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}

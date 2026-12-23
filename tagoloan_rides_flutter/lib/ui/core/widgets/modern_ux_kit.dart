import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadBadge, ShadCard, ShadSlateColorScheme, ShadTheme, ShadThemeData;
import 'package:skeletonizer/skeletonizer.dart';
import 'package:toastification/toastification.dart';
import 'package:wolt_modal_sheet/wolt_modal_sheet.dart';

import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Builds the Tagoloan Ride `ShadThemeData` synced to light/dark Material brightness.
ShadThemeData buildTagoloanShadTheme({required bool isDark}) {
  return ShadThemeData(
    brightness: isDark ? Brightness.dark : Brightness.light,
    colorScheme: isDark
        ? const ShadSlateColorScheme.dark(
            primary: BrandColors.primary,
            background: BrandColors.darkBg,
            card: BrandColors.darkSurface,
          )
        : const ShadSlateColorScheme.light(
            primary: BrandColors.primary,
            background: BrandColors.lightBg,
            card: Colors.white,
          ),
  );
}

/// Modern floating animated toast notification powered by `toastification` + `lucide_icons_flutter`.
/// Automatically falls back to `ScaffoldMessenger` if mounted in an isolated test harness
/// without a `ToastificationWrapper` ancestor.
void showModernToast(
  BuildContext context,
  String message, {
  bool isError = false,
  bool isSuccess = false,
  String? title,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 760;
  final type = isError
      ? ToastificationType.error
      : (isSuccess ? ToastificationType.success : ToastificationType.info);
  final icon = isError
      ? LucideIcons.circleAlert
      : (isSuccess ? LucideIcons.circleCheck : LucideIcons.sparkles);
  final heading =
      title ??
      (isError
          ? 'Action Required'
          : (isSuccess ? 'Success' : 'Tagoloan Ride'));

  final hasWrapper =
      context.findAncestorWidgetOfExactType<ToastificationWrapper>() != null;

  if (hasWrapper) {
    try {
      toastification.show(
        context: context,
        type: type,
        style: ToastificationStyle.flatColored,
        title: Text(
          heading,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
        description: Text(
          message,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
        ),
        icon: Icon(icon, size: 20),
        alignment: isWide ? Alignment.topRight : Alignment.topCenter,
        autoCloseDuration: Duration(seconds: isError ? 5 : 4),
        borderRadius: BorderRadius.circular(14),
        showProgressBar: true,
        dragToClose: true,
        pauseOnHover: true,
      );
      return;
    } catch (_) {}
  }

  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: isError ? BrandColors.rose : BrandColors.navy,
      content: Text(message),
    ),
  );
}

/// Modern shimmer skeleton placeholder powered by `skeletonizer` (replaces raw loading spinners).
class ModernDashboardSkeleton extends StatelessWidget {
  const ModernDashboardSkeleton({super.key, this.cardCount = 4});

  final int cardCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Skeletonizer(
      enabled: true,
      effect: ShimmerEffect(
        baseColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
        highlightColor: isDark
            ? const Color(0xFF334155)
            : const Color(0xFFF8FAFC),
        duration: const Duration(milliseconds: 1300),
      ),
      child: ListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tagoloan Ride Live Dashboard',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 8),
                  Text('Syncing live fleet telemetry, rewards, and orders...'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (int i = 0; i < cardCount; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const ListTile(
                  leading: CircleAvatar(child: Icon(Icons.bolt_rounded)),
                  title: Text('Loading Tagoloan Ride data record'),
                  subtitle: Text('Preparing live fares, badges & dispatch status'),
                  trailing: Icon(Icons.chevron_right_rounded),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Responsive bottom-sheet (mobile) / centered dialog (desktop) powered by `wolt_modal_sheet`.
Future<void> showModernWoltSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget child,
  Widget? trailingAction,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return WoltModalSheet.show<void>(
    context: context,
    pageListBuilder: (modalCtx) => [
      WoltModalSheetPage(
        backgroundColor: isDark ? BrandColors.darkSurface : Colors.white,
        surfaceTintColor: Colors.transparent,
        hasTopBarLayer: true,
        topBarTitle: Text(
          title,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.displayStyle(
            fontSize: 16.5,
            color: isDark ? Colors.white : BrandColors.navy,
          ),
        ),
        isTopBarLayerAlwaysVisible: true,
        trailingNavBarWidget: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (trailingAction != null) trailingAction,
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(modalCtx).pop(),
              icon: const Icon(LucideIcons.x, size: 18),
            ),
            const SizedBox(width: 6),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (subtitle != null && subtitle.isNotEmpty) ...[
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    ],
  );
}

/// Offline-safe 60 FPS Lottie vector motion widget (`radar_pulse` or `celebration_spark`).
class ModernLottieBadge extends StatelessWidget {
  const ModernLottieBadge({
    super.key,
    required this.assetPath,
    this.size = 44,
    this.fallbackIcon = LucideIcons.sparkles,
    this.fallbackColor = BrandColors.primary,
  });

  final String assetPath;
  final double size;
  final IconData fallbackIcon;
  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Lottie.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        repeat: true,
        errorBuilder: (_, _, _) =>
            Icon(fallbackIcon, size: size * 0.65, color: fallbackColor),
      ),
    );
  }
}

/// Celebratory multi-color `confetti` burst overlay for tier upgrades, rewards, and milestones.
class ConfettiBurstOverlay extends StatefulWidget {
  const ConfettiBurstOverlay({
    super.key,
    required this.child,
    this.autoPlay = true,
  });

  final Widget child;
  final bool autoPlay;

  @override
  State<ConfettiBurstOverlay> createState() => _ConfettiBurstOverlayState();
}

class _ConfettiBurstOverlayState extends State<ConfettiBurstOverlay> {
  late final ConfettiController _confettiCtrl;

  @override
  void initState() {
    super.initState();
    _confettiCtrl = ConfettiController(
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.autoPlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _confettiCtrl.play();
      });
    }
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        widget.child,
        IgnorePointer(
          child: ConfettiWidget(
            confettiController: _confettiCtrl,
            blastDirectionality: BlastDirectionality.explosive,
            emissionFrequency: 0.06,
            numberOfParticles: 18,
            maxBlastForce: 18,
            minBlastForce: 6,
            gravity: 0.25,
            blastDirection: -math.pi / 2,
            colors: const [
              BrandColors.primary,
              BrandColors.sky,
              BrandColors.emerald,
              BrandColors.amber,
              BrandColors.violet,
            ],
          ),
        ),
      ],
    );
  }
}

/// Sleek executive status card powered by `shadcn_ui` (`ShadCard` + `ShadBadge`) with safe theme fallback.
class ModernShadCallout extends StatelessWidget {
  const ModernShadCallout({
    super.key,
    required this.title,
    required this.description,
    this.badgeText,
    this.icon = LucideIcons.sparkles,
    this.trailing,
  });

  final String title;
  final String description;
  final String? badgeText;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasShad = ShadTheme.maybeOf(context) != null;

    final card = ShadCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      radius: BorderRadius.circular(18),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: BrandColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 19, color: BrandColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: AppTheme.displayStyle(
                        fontSize: 14,
                        color: isDark ? Colors.white : BrandColors.navy,
                      ),
                    ),
                    if (badgeText != null && badgeText!.isNotEmpty)
                      ShadBadge.secondary(
                        child: Text(
                          badgeText!,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );

    if (hasShad) return card;
    return ShadTheme(
      data: buildTagoloanShadTheme(isDark: isDark),
      child: card,
    );
  }
}

/// Tactile Grab/Angkas-style 3-service quick-tile selector (`Pa-Ride`, `Pa-Sugo`, `Pa-Deliver`)
/// or 2-mode Rider Dispatch switcher with smooth spring color/elevation transitions.
class MobileServiceOption {
  const MobileServiceOption({
    required this.value,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.badge,
  });

  final String value;
  final String label;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final String? badge;
}

class MobileServiceQuickTiles extends StatelessWidget {
  const MobileServiceQuickTiles({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.onSelected,
  });

  final List<MobileServiceOption> options;
  final String selectedValue;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F5);

    return Row(
      children: [
        for (int i = 0; i < options.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: _ServiceTileButton(
              option: options[i],
              selected: options[i].value == selectedValue,
              isDark: isDark,
              compact: compact,
              borderColor: borderColor,
              onTap: () => onSelected(options[i].value),
            ),
          ),
        ],
      ],
    );
  }
}

class _ServiceTileButton extends StatelessWidget {
  const _ServiceTileButton({
    required this.option,
    required this.selected,
    required this.isDark,
    required this.compact,
    required this.borderColor,
    required this.onTap,
  });

  final MobileServiceOption option;
  final bool selected;
  final bool isDark;
  final bool compact;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 11,
            vertical: compact ? 10 : 12,
          ),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    colors: [
                      option.accent,
                      option.accent.withValues(alpha: 0.82),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: selected
                ? null
                : (isDark ? BrandColors.darkSurface : Colors.white),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? option.accent : borderColor,
              width: selected ? 1.4 : 1.0,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: option.accent.withValues(alpha: 0.32),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.18 : 0.03,
                      ),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: compact ? 30 : 34,
                    height: compact ? 30 : 34,
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.22)
                          : option.accent.withValues(
                              alpha: isDark ? 0.18 : 0.11,
                            ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      option.icon,
                      size: compact ? 16 : 18,
                      color: selected ? Colors.white : option.accent,
                    ),
                  ),
                  if (option.badge != null && option.badge!.isNotEmpty)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.24)
                              : option.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          option.badge!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: selected ? Colors.white : option.accent,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: compact ? 7 : 9),
              Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.displayStyle(
                  fontSize: compact ? 12.5 : 13.5,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.white : BrandColors.navy),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                option.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 9.5 : 10.5,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? Colors.white.withValues(alpha: 0.85)
                      : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sleek floating pill bottom navigation bar powered by `lucide_icons_flutter`
/// with smooth active pill transitions, safe-area support, and zero overflow down to 320px phones.
class FloatingNavItem {
  const FloatingNavItem({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final int badgeCount;
}

class ModernFloatingNavBar extends StatelessWidget {
  const ModernFloatingNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<FloatingNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFDCE5F5);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isDark ? BrandColors.darkSurface : Colors.white,
        border: Border(top: BorderSide(color: borderColor, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.06),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 4 : 8,
                vertical: compact ? 5 : 7,
              ),
              child: Row(
                children: [
                  for (int i = 0; i < items.length; i++)
                    Expanded(
                      child: _FloatingNavButton(
                        item: items[i],
                        selected: i == selectedIndex,
                        isDark: isDark,
                        compact: compact,
                        onTap: () => onSelected(i),
                      ),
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

class _FloatingNavButton extends StatelessWidget {
  const _FloatingNavButton({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.compact,
    required this.onTap,
  });

  final FloatingNavItem item;
  final bool selected;
  final bool isDark;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = isDark ? BrandColors.sky : BrandColors.primary;
    final inactiveColor = isDark ? Colors.white54 : const Color(0xFF64748B);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 6,
            vertical: compact ? 7 : 8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: isDark ? 0.18 : 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge(
                isLabelVisible: item.badgeCount > 0,
                label: Text('${item.badgeCount}'),
                child: Icon(
                  item.icon,
                  size: compact ? 19 : 21,
                  color: selected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 10 : 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? activeColor : inactiveColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact 3-tile mobile KPI summary strip powered by `shadcn_ui` `ShadCard`
/// for Rider Dispatch & Passenger glanceable live stats.
class MobileQuickStatStrip extends StatelessWidget {
  const MobileQuickStatStrip({super.key, required this.stats});

  final List<({String label, String value, IconData icon, Color accent})> stats;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final hasShad = ShadTheme.maybeOf(context) != null;

    final row = Row(
      children: [
        for (int i = 0; i < stats.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: ShadCard(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 9 : 12,
                vertical: compact ? 9 : 11,
              ),
              radius: BorderRadius.circular(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        stats[i].icon,
                        size: compact ? 13 : 14,
                        color: stats[i].accent,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          stats[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: compact ? 9.5 : 10.5,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? Colors.white60
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    stats[i].value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(
                      fontSize: compact ? 13.5 : 15,
                      color: isDark ? Colors.white : BrandColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );

    if (hasShad) return row;
    return ShadTheme(
      data: buildTagoloanShadTheme(isDark: isDark),
      child: row,
    );
  }
}

/// Unified modern animated Create / Edit / Action CRUD modal used consistently
/// across Admin, Passenger, Rider, Pa-Sugo, Gamification, and Messenger.
/// Features a gradient accent header, crisp Lucide icon badge, smooth Fade + Scale + Slide
/// transition, scrollable responsive form body, and built-in busy state.
Future<T?> showModernCrudModal<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  IconData icon = LucideIcons.sparkles,
  Color accentColor = BrandColors.primary,
  required Widget Function(BuildContext ctx, StateSetter setModalState)
  bodyBuilder,
  required String primaryLabel,
  IconData primaryIcon = LucideIcons.check,
  Color? primaryColor,
  Future<T?> Function(BuildContext ctx)? onPrimary,
  bool Function()? validate,
  T? primaryResult,
  String cancelLabel = 'Cancel',
  bool showCancel = true,
  double maxWidth = 520,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black.withValues(alpha: 0.56),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (dialogCtx, _, _) => _ModernCrudModalCard<T>(
      title: title,
      subtitle: subtitle,
      icon: icon,
      accentColor: accentColor,
      bodyBuilder: bodyBuilder,
      primaryLabel: primaryLabel,
      primaryIcon: primaryIcon,
      primaryColor: primaryColor ?? accentColor,
      onPrimary: onPrimary,
      validate: validate,
      primaryResult: primaryResult,
      cancelLabel: cancelLabel,
      showCancel: showCancel,
      maxWidth: maxWidth,
    ),
    transitionBuilder: (ctx, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

class _ModernCrudModalCard<T> extends StatefulWidget {
  const _ModernCrudModalCard({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.bodyBuilder,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.primaryColor,
    this.onPrimary,
    this.validate,
    this.primaryResult,
    required this.cancelLabel,
    required this.showCancel,
    required this.maxWidth,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accentColor;
  final Widget Function(BuildContext ctx, StateSetter setModalState)
  bodyBuilder;
  final String primaryLabel;
  final IconData primaryIcon;
  final Color primaryColor;
  final Future<T?> Function(BuildContext ctx)? onPrimary;
  final bool Function()? validate;
  final T? primaryResult;
  final String cancelLabel;
  final bool showCancel;
  final double maxWidth;

  @override
  State<_ModernCrudModalCard<T>> createState() => _ModernCrudModalCardState<T>();
}

class _ModernCrudModalCardState<T> extends State<_ModernCrudModalCard<T>> {
  bool _busy = false;
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _handlePrimary() async {
    if (_busy) return;
    if (widget.validate != null && !widget.validate!()) return;
    if (widget.onPrimary == null) {
      Navigator.of(context).pop<T>(widget.primaryResult);
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await widget.onPrimary!(context);
      if (mounted) {
        Navigator.of(context).pop<T>(result);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.fromLTRB(
          16,
          18,
          16,
          18 + viewInsets.bottom,
        ),
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: widget.maxWidth,
                maxHeight: screen.height * 0.88,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? BrandColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.5 : 0.18,
                      ),
                      blurRadius: 34,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Modern Gradient Accent Header
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            widget.accentColor.withValues(
                              alpha: isDark ? 0.24 : 0.12,
                            ),
                            isDark
                                ? BrandColors.darkElevated
                                : const Color(0xFFF8FAFC),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border(
                          bottom: BorderSide(color: borderColor),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: widget.accentColor.withValues(
                                alpha: isDark ? 0.26 : 0.14,
                              ),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              widget.icon,
                              color: widget.accentColor,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  style: AppTheme.displayStyle(
                                    fontSize: 17,
                                    color: isDark
                                        ? Colors.white
                                        : BrandColors.navy,
                                  ),
                                ),
                                if (widget.subtitle != null &&
                                    widget.subtitle!.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.subtitle!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white60
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: _busy
                                ? null
                                : () => Navigator.of(context).pop(),
                            icon: const Icon(LucideIcons.x, size: 18),
                          ),
                        ],
                      ),
                    ),

                    // Scrollable Form Body
                    Flexible(
                      child: Scrollbar(
                        controller: _scrollCtrl,
                        thumbVisibility: false,
                        child: SingleChildScrollView(
                          controller: _scrollCtrl,
                          padding: EdgeInsets.all(screen.width < 360 ? 14 : 20),
                          child: StatefulBuilder(
                            builder: (ctx, setModalState) =>
                                widget.bodyBuilder(ctx, setModalState),
                          ),
                        ),
                      ),
                    ),

                    // Unified Action Footer
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? BrandColors.darkElevated
                            : const Color(0xFFF8FAFC),
                        border: Border(top: BorderSide(color: borderColor)),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          if (widget.showCancel)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 11,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: Text(widget.cancelLabel),
                            ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: widget.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _busy ? null : _handlePrimary,
                            icon: _busy
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(widget.primaryIcon, size: 16),
                            label: Text(widget.primaryLabel),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified modern animated confirmation modal for Delete, Ban, Refund, and Cancel actions.
Future<bool> showModernConfirmModal(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  IconData icon = LucideIcons.triangleAlert,
  bool isDanger = true,
  String cancelLabel = 'Cancel',
}) async {
  final res = await showModernCrudModal<bool>(
    context,
    title: title,
    subtitle: isDanger ? 'Please confirm this action' : 'Confirm operation',
    icon: icon,
    accentColor: isDanger ? BrandColors.rose : BrandColors.primary,
    primaryLabel: confirmLabel,
    primaryIcon: isDanger ? LucideIcons.trash2 : LucideIcons.check,
    primaryColor: isDanger ? BrandColors.rose : BrandColors.primary,
    primaryResult: true,
    cancelLabel: cancelLabel,
    maxWidth: 440,
    bodyBuilder: (_, _) => Text(
      message,
      style: const TextStyle(fontSize: 13.5, height: 1.5),
    ),
  );
  return res == true;
}

/// Unified, overflow-proof mobile transaction & order card used consistently
/// across Passenger Trips, Rider History, and Pa-Sugo History so every card
/// shares identical radius, padding, badge placement, route layout, and button bar.
class MobileTransactionCard extends StatelessWidget {
  const MobileTransactionCard({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.statusLabel,
    this.statusColor,
    required this.routeOrDetail,
    this.metaLine,
    required this.amountLabel,
    this.amountSublabel,
    this.amountColor,
    this.actions = const [],
    this.onTap,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String statusLabel;
  final Color? statusColor;
  final String routeOrDetail;
  final String? metaLine;
  final String amountLabel;
  final String? amountSublabel;
  final Color? amountColor;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 360;
    final subtleText = isDark ? Colors.white60 : const Color(0xFF64748B);

    final content = GlassCard(
      padding: EdgeInsets.all(compact ? 13 : 15),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(
                        fontSize: compact ? 13.5 : 14.5,
                        color: isDark ? Colors.white : BrandColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      routeOrDetail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: statusLabel, color: statusColor),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF4F7FC),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                if (metaLine != null && metaLine!.isNotEmpty)
                  Expanded(
                    child: Text(
                      metaLine!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                        color: subtleText,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      amountLabel,
                      style: AppTheme.monoStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: amountColor ?? BrandColors.primary,
                      ),
                    ),
                    if (amountSublabel != null && amountSublabel!.isNotEmpty)
                      Text(
                        amountSublabel!,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: subtleText,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

/// Unified, overflow-proof financial / points ledger row used consistently across
/// Passenger Wallet Ledger, Rider Payout & Deduction Ledger, and Rewards Points Ledger.
class MobileLedgerRow extends StatelessWidget {
  const MobileLedgerRow({
    super.key,
    required this.isCredit,
    required this.title,
    required this.subtitle,
    required this.amountText,
    this.timestamp,
  });

  final bool isCredit;
  final String title;
  final String subtitle;
  final String amountText;
  final String? timestamp;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isCredit ? BrandColors.emerald : BrandColors.rose;
    final subtle = isDark ? Colors.white60 : const Color(0xFF64748B);

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      borderRadius: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              isCredit
                  ? LucideIcons.arrowDownLeft
                  : LucideIcons.arrowUpRight,
              size: 18,
              color: accent,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.25,
                    color: isDark ? Colors.white : BrandColors.navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timestamp != null && timestamp!.isNotEmpty
                      ? '$subtitle · $timestamp'
                      : subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.8,
                    fontWeight: FontWeight.w600,
                    color: subtle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              amountText,
              style: AppTheme.monoStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

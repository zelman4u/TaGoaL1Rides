import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';

/// Consistent top header banner for every Admin module.
class AdminModuleHeader extends StatelessWidget {
  const AdminModuleHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 780;
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTheme.displayStyle(
                fontSize: 22,
                color: isDark ? Colors.white : BrandColors.navy,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ],
        );

        if (trailing == null) return heading;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: heading),
              const SizedBox(width: 16),
              trailing!,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: trailing!,
            ),
          ],
        );
      },
    );
  }
}

/// Compact summary KPI strip rendered above module tables.
class AdminSummaryStrip extends StatelessWidget {
  const AdminSummaryStrip({super.key, required this.items});

  final List<({String label, String value, IconData icon, Color color})> items;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 960
            ? items.length.clamp(2, 4)
            : (constraints.maxWidth >= 560 ? 2 : 1);
        final cardWidth =
            ((constraints.maxWidth - (cols - 1) * 12) / cols).floorToDouble();
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: items.map((item) {
            return SizedBox(
              width: cardWidth,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isDark ? BrandColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? BrandColors.darkBorder
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: item.color.withValues(
                          alpha: isDark ? 0.18 : 0.11,
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(item.icon, color: item.color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white60
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.value,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.monoStyle(
                              fontSize: 18,
                              color: isDark ? Colors.white : BrandColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

/// High-contrast semantic status / role pill badge for table cells.
class AdminPillBadge extends StatelessWidget {
  const AdminPillBadge({
    super.key,
    required this.label,
    this.color,
    this.icon,
  });

  final String label;
  final Color? color;
  final IconData? icon;

  Color _resolveColor() {
    if (color != null) return color!;
    final lower = label.toLowerCase();
    if (lower.contains('active') ||
        lower.contains('approved') ||
        lower.contains('completed') ||
        lower.contains('paid') ||
        lower.contains('resolved') ||
        lower.contains('credit') ||
        lower.contains('verified')) {
      return BrandColors.emerald;
    }
    if (lower.contains('pending') ||
        lower.contains('needs') ||
        lower.contains('investigating') ||
        lower.contains('arriving') ||
        lower.contains('assigned') ||
        lower.contains('searching') ||
        lower.contains('gold')) {
      return BrandColors.amber;
    }
    if (lower.contains('suspend') ||
        lower.contains('reject') ||
        lower.contains('cancel') ||
        lower.contains('ban') ||
        lower.contains('sos') ||
        lower.contains('debit') ||
        lower.contains('expired') ||
        lower.contains('suspicious') ||
        lower.contains('open')) {
      return BrandColors.rose;
    }
    if (lower.contains('rider') ||
        lower.contains('started') ||
        lower.contains('refund') ||
        lower.contains('platinum')) {
      return BrandColors.violet;
    }
    return BrandColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final c = _resolveColor();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cleanLabel = label.replaceAll('_', ' ').toUpperCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.2 : 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: isDark ? 0.45 : 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: c),
            const SizedBox(width: 4),
          ] else ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              cleanLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isDark ? c.withValues(alpha: 0.95) : c,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dynamic-height, zero-overlap, full-width Admin data table card with:
/// - Auto-sizing row heights (rows NEVER clip or eat adjacent rows)
/// - Compact table-scoped button styling (every button stays cleanly clickable)
/// - Visible horizontal scrollbar when viewport is narrower than table content
/// - Crisp header row, zebra striping, record count badge, and empty state
class AdminDataTableCard extends StatefulWidget {
  const AdminDataTableCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.countLabel,
    this.toolbar,
    required this.columns,
    required this.rows,
    this.onRowTap,
    this.emptyTitle = 'No records found',
    this.emptySubtitle =
        'Records will appear here automatically once available.',
    this.minRowHeight = 56,
    this.maxRowHeight = 76,
    this.minTableWidth,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final String? countLabel;
  final Widget? toolbar;
  final List<String> columns;
  final List<List<Widget>> rows;
  final ValueChanged<int>? onRowTap;
  final String emptyTitle;
  final String emptySubtitle;
  final double minRowHeight;
  final double maxRowHeight;
  final double? minTableWidth;

  @override
  State<AdminDataTableCard> createState() => _AdminDataTableCardState();
}

class _AdminDataTableCardState extends State<AdminDataTableCard> {
  final ScrollController _horizontalCtrl = ScrollController();
  int? _hoveredRow;

  @override
  void dispose() {
    _horizontalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final isDark = baseTheme.brightness == Brightness.dark;
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    final headerBg =
        isDark ? BrandColors.darkElevated : const Color(0xFFF8FAFC);
    final stripeBg = isDark
        ? Colors.white.withValues(alpha: 0.025)
        : const Color(0xFFFAFBFD);

    // Compact table-scoped button theme so buttons inside cells never balloon to 50px height
    final tableTheme = baseTheme.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: BrandColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          minimumSize: const Size(0, 34),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          minimumSize: const Size(0, 34),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          side: BorderSide(color: borderColor),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
    );

    final computedMinWidth =
        widget.minTableWidth ?? math.max(760.0, widget.columns.length * 155.0);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? BrandColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Card Header Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: LayoutBuilder(
              builder: (context, c) {
                final titleBlock = Row(
                  children: [
                    if (widget.icon != null) ...[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: BrandColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          widget.icon,
                          color: BrandColors.primary,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                widget.title,
                                style: AppTheme.displayStyle(
                                  fontSize: 15.5,
                                  color: isDark
                                      ? Colors.white
                                      : BrandColors.navy,
                                ),
                              ),
                              if (widget.countLabel != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: BrandColors.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    widget.countLabel!,
                                    style: AppTheme.monoStyle(
                                      fontSize: 11,
                                      color: BrandColors.primary,
                                    ),
                                  ),
                                ),
                              if (widget.onRowTap != null &&
                                  widget.rows.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: BrandColors.sky.withValues(
                                      alpha: isDark ? 0.16 : 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.touch_app_rounded,
                                        size: 11.5,
                                        color: BrandColors.primary,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Click row for details',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: BrandColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          if (widget.subtitle != null) ...[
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
                  ],
                );

                if (widget.toolbar == null) return titleBlock;
                if (c.maxWidth >= 960) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: titleBlock),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: c.maxWidth * 0.52,
                        ),
                        child: widget.toolbar!,
                      ),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: 12),
                    widget.toolbar!,
                  ],
                );
              },
            ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),

          // Table Body or Empty State
          if (widget.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 36,
                    color: isDark ? Colors.white30 : const Color(0xFF94A3B8),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.emptyTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.emptySubtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            )
          else
            Theme(
              data: tableTheme,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final targetWidth = math.max(
                    constraints.maxWidth,
                    computedMinWidth,
                  );
                  return Scrollbar(
                    controller: _horizontalCtrl,
                    thumbVisibility: targetWidth > constraints.maxWidth + 4,
                    child: SingleChildScrollView(
                      controller: _horizontalCtrl,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: targetWidth,
                        child: Table(
                          defaultVerticalAlignment:
                              TableCellVerticalAlignment.middle,
                          border: TableBorder(
                            horizontalInside: BorderSide(
                              color: borderColor.withValues(alpha: 0.75),
                              width: 1,
                            ),
                          ),
                          defaultColumnWidth: const IntrinsicColumnWidth(
                            flex: 1.0,
                          ),
                          children: [
                            // Header Row
                            TableRow(
                              decoration: BoxDecoration(color: headerBg),
                              children: widget.columns
                                  .map(
                                    (col) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 13,
                                      ),
                                      child: Text(
                                        col.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                          color: isDark
                                              ? Colors.white70
                                              : const Color(0xFF475569),
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            // Data Rows (auto-height — never clips or overlaps!)
                            for (int i = 0; i < widget.rows.length; i++)
                              TableRow(
                                decoration: BoxDecoration(
                                  color: widget.onRowTap != null &&
                                          _hoveredRow == i
                                      ? BrandColors.primary.withValues(
                                          alpha: isDark ? 0.16 : 0.07,
                                        )
                                      : (i.isOdd
                                            ? stripeBg
                                            : Colors.transparent),
                                ),
                                children: [
                                  for (int j = 0; j < widget.columns.length; j++)
                                    widget.onRowTap != null
                                        ? MouseRegion(
                                            cursor: SystemMouseCursors.click,
                                            onEnter: (_) {
                                              if (_hoveredRow != i) {
                                                setState(() => _hoveredRow = i);
                                              }
                                            },
                                            onExit: (_) {
                                              if (_hoveredRow == i) {
                                                setState(
                                                  () => _hoveredRow = null,
                                                );
                                              }
                                            },
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () => widget.onRowTap!(i),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 14,
                                                    ),
                                                child: Align(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  child:
                                                      j < widget.rows[i].length
                                                      ? widget.rows[i][j]
                                                      : const SizedBox.shrink(),
                                                ),
                                              ),
                                            ),
                                          )
                                        : Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 14,
                                            ),
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: j < widget.rows[i].length
                                                  ? widget.rows[i][j]
                                                  : const SizedBox.shrink(),
                                            ),
                                          ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// Clean white/dark surface container for structured Admin forms & panels.
class AdminSurfacePanel extends StatelessWidget {
  const AdminSurfacePanel({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.trailing,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? BrandColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: LayoutBuilder(
              builder: (context, c) {
                final titleRow = Row(
                  children: [
                    if (icon != null) ...[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: BrandColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(icon, color: BrandColors.primary, size: 18),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: AppTheme.displayStyle(
                              fontSize: 15.5,
                              color: isDark ? Colors.white : BrandColors.navy,
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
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
                  ],
                );
                if (trailing == null) return titleRow;
                if (c.maxWidth >= 640) {
                  return Row(
                    children: [
                      Expanded(child: titleRow),
                      const SizedBox(width: 12),
                      trailing!,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleRow,
                    const SizedBox(height: 12),
                    trailing!,
                  ],
                );
              },
            ),
          ),
          Divider(height: 1, thickness: 1, color: borderColor),
          Padding(padding: const EdgeInsets.all(18), child: child),
        ],
      ),
    );
  }
}

/// Helper to format ISO timestamps neatly into `YYYY-MM-DD HH:mm`.
String formatAdminTimestamp(String iso) {
  if (iso.isEmpty) return '—';
  if (iso.length >= 16) {
    return iso.substring(0, 16).replaceFirst('T', ' ');
  }
  return iso;
}

/// Structured key-value detail field displayed inside [showAdminRecordModal].
class AdminDetailField {
  const AdminDetailField({
    required this.label,
    required this.value,
    this.monospace = false,
    this.fullWidth = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool monospace;
  final bool fullWidth;
  final Color? valueColor;
}

enum AdminModalActionTone {
  primary,
  secondary,
  success,
  warning,
  danger,
  dangerOutline,
}

/// Operation button displayed in the footer bar of [showAdminRecordModal].
class AdminModalAction {
  const AdminModalAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.tone = AdminModalActionTone.secondary,
    this.closeOnComplete = true,
    this.confirmTitle,
    this.confirmMessage,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final Future<void> Function() onPressed;
  final AdminModalActionTone tone;
  final bool closeOnComplete;
  final String? confirmTitle;
  final String? confirmMessage;
  final bool enabled;
}

/// Modern, smoothly animated Admin record detail & operations popup modal.
/// Opens with a silky Fade + Scale + Slide entrance transition so admins can
/// inspect any row's full information and trigger Edit/Approve/Delete/Review
/// actions immediately without scrolling to the side of a wide table.
Future<void> showAdminRecordModal(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? statusBadge,
  Color? statusColor,
  IconData icon = Icons.info_outline_rounded,
  Color accentColor = BrandColors.primary,
  String? avatarUrl,
  List<AdminDetailField> fields = const [],
  Widget? customBody,
  List<AdminModalAction> actions = const [],
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black.withValues(alpha: 0.56),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (dialogCtx, _, _) => _AdminRecordModalCard(
      title: title,
      subtitle: subtitle,
      statusBadge: statusBadge,
      statusColor: statusColor,
      icon: icon,
      accentColor: accentColor,
      avatarUrl: avatarUrl,
      fields: fields,
      customBody: customBody,
      actions: actions,
    ),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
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

class _AdminRecordModalCard extends StatefulWidget {
  const _AdminRecordModalCard({
    required this.title,
    this.subtitle,
    this.statusBadge,
    this.statusColor,
    required this.icon,
    required this.accentColor,
    this.avatarUrl,
    required this.fields,
    this.customBody,
    required this.actions,
  });

  final String title;
  final String? subtitle;
  final String? statusBadge;
  final Color? statusColor;
  final IconData icon;
  final Color accentColor;
  final String? avatarUrl;
  final List<AdminDetailField> fields;
  final Widget? customBody;
  final List<AdminModalAction> actions;

  @override
  State<_AdminRecordModalCard> createState() => _AdminRecordModalCardState();
}

class _AdminRecordModalCardState extends State<_AdminRecordModalCard> {
  String? _busyActionLabel;
  final ScrollController _bodyScrollCtrl = ScrollController();

  @override
  void dispose() {
    _bodyScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _runAction(AdminModalAction action) async {
    if (_busyActionLabel != null || !action.enabled) return;

    if (action.confirmMessage != null) {
      final isDanger =
          action.tone == AdminModalActionTone.danger ||
          action.tone == AdminModalActionTone.dangerOutline;
      final confirmed = await showModernConfirmModal(
        context,
        title: action.confirmTitle ?? 'Confirm Action',
        message: action.confirmMessage!,
        confirmLabel: action.label,
        icon: isDanger ? LucideIcons.triangleAlert : action.icon,
        isDanger: isDanger,
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _busyActionLabel = action.label);
    try {
      await action.onPressed();
      if (mounted && action.closeOnComplete) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _busyActionLabel = null);
      }
    }
  }

  Widget _buildActionButton(AdminModalAction action) {
    final busy = _busyActionLabel == action.label;
    final disabled = !action.enabled || _busyActionLabel != null;
    final iconWidget = busy
        ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Icon(action.icon, size: 17);

    switch (action.tone) {
      case AdminModalActionTone.primary:
        return FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: BrandColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: disabled ? null : () => _runAction(action),
          icon: iconWidget,
          label: Text(action.label),
        );
      case AdminModalActionTone.success:
        return FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: BrandColors.emerald,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: disabled ? null : () => _runAction(action),
          icon: iconWidget,
          label: Text(action.label),
        );
      case AdminModalActionTone.warning:
        return FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: BrandColors.amber,
            foregroundColor: BrandColors.navy,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: disabled ? null : () => _runAction(action),
          icon: busy
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: BrandColors.navy,
                  ),
                )
              : Icon(action.icon, size: 17),
          label: Text(action.label),
        );
      case AdminModalActionTone.danger:
        return FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: BrandColors.rose,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: disabled ? null : () => _runAction(action),
          icon: iconWidget,
          label: Text(action.label),
        );
      case AdminModalActionTone.dangerOutline:
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: BrandColors.rose,
            side: BorderSide(color: BrandColors.rose.withValues(alpha: 0.55)),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: disabled ? null : () => _runAction(action),
          icon: busy
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: BrandColors.rose,
                  ),
                )
              : Icon(action.icon, size: 17),
          label: Text(action.label),
        );
      case AdminModalActionTone.secondary:
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: disabled ? null : () => _runAction(action),
          icon: busy
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(action.icon, size: 17),
          label: Text(action.label),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    final tileBg = isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 680,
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
                      blurRadius: 36,
                      offset: const Offset(0, 16),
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
                      padding: const EdgeInsets.fromLTRB(22, 18, 14, 16),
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
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (widget.avatarUrl != null &&
                              widget.avatarUrl!.isNotEmpty)
                            BrandImage(
                              url: widget.avatarUrl!,
                              width: 48,
                              height: 48,
                              borderRadius: BorderRadius.circular(14),
                              fallbackIcon: widget.icon,
                            )
                          else
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: widget.accentColor.withValues(
                                  alpha: isDark ? 0.25 : 0.14,
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                widget.icon,
                                color: widget.accentColor,
                                size: 23,
                              ),
                            ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      widget.title,
                                      style: AppTheme.displayStyle(
                                        fontSize: 18,
                                        color: isDark
                                            ? Colors.white
                                            : BrandColors.navy,
                                      ),
                                    ),
                                    if (widget.statusBadge != null &&
                                        widget.statusBadge!.isNotEmpty)
                                      AdminPillBadge(
                                        label: widget.statusBadge!,
                                        color: widget.statusColor,
                                      ),
                                  ],
                                ),
                                if (widget.subtitle != null &&
                                    widget.subtitle!.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    widget.subtitle!,
                                    style: TextStyle(
                                      fontSize: 12.5,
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
                            onPressed: _busyActionLabel != null
                                ? null
                                : () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),

                    // Scrollable Details Body
                    Flexible(
                      child: Scrollbar(
                        controller: _bodyScrollCtrl,
                        thumbVisibility: false,
                        child: SingleChildScrollView(
                          controller: _bodyScrollCtrl,
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.fields.isNotEmpty)
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final twoCols = constraints.maxWidth >= 460;
                                    final halfWidth = twoCols
                                        ? ((constraints.maxWidth - 12) / 2)
                                              .floorToDouble()
                                        : constraints.maxWidth;
                                    return Wrap(
                                      spacing: 12,
                                      runSpacing: 12,
                                      children: [
                                        for (final f in widget.fields)
                                          SizedBox(
                                            width: f.fullWidth || !twoCols
                                                ? constraints.maxWidth
                                                : halfWidth,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 11,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: tileBg,
                                                borderRadius:
                                                    BorderRadius.circular(13),
                                                border: Border.all(
                                                  color: borderColor.withValues(
                                                    alpha: 0.7,
                                                  ),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    f.label.toUpperCase(),
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: 0.6,
                                                      color: isDark
                                                          ? Colors.white54
                                                          : const Color(
                                                              0xFF64748B,
                                                            ),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  SelectableText(
                                                    f.value.isEmpty
                                                        ? '—'
                                                        : f.value,
                                                    style: f.monospace
                                                        ? AppTheme.monoStyle(
                                                            fontSize: 13,
                                                            color:
                                                                f.valueColor ??
                                                                (isDark
                                                                    ? Colors
                                                                          .white
                                                                    : BrandColors
                                                                          .navy),
                                                          )
                                                        : TextStyle(
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color:
                                                                f.valueColor ??
                                                                (isDark
                                                                    ? Colors
                                                                          .white
                                                                    : BrandColors
                                                                          .navy),
                                                          ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              if (widget.customBody != null) ...[
                                if (widget.fields.isNotEmpty)
                                  const SizedBox(height: 16),
                                widget.customBody!,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Operations Footer Bar
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? BrandColors.darkElevated
                            : const Color(0xFFF8FAFC),
                        border: Border(top: BorderSide(color: borderColor)),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final action in widget.actions)
                            _buildActionButton(action),
                          TextButton(
                            onPressed: _busyActionLabel != null
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: const Text('Close'),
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

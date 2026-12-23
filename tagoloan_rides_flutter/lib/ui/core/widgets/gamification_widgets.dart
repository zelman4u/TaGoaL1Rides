import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../data/models/models.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';
import 'modern_ux_kit.dart';

/// Returns metallic visual tokens for Bronze / Silver / Gold / Platinum tiers.
({List<Color> gradient, Color accent, Color border, String label})
tierVisualStyle(String slug) {
  switch (slug.toLowerCase()) {
    case 'silver':
      return (
        gradient: const [Color(0xFF475569), Color(0xFF94A3B8), Color(0xFFCBD5E1)],
        accent: const Color(0xFF94A3B8),
        border: const Color(0xFFE2E8F0),
        label: 'SILVER',
      );
    case 'gold':
      return (
        gradient: const [Color(0xFF92400E), Color(0xFFD97706), Color(0xFFFBBF24)],
        accent: const Color(0xFFF59E0B),
        border: const Color(0xFFFDE68A),
        label: 'GOLD',
      );
    case 'platinum':
      return (
        gradient: const [Color(0xFF1E1B4B), Color(0xFF4F46E5), Color(0xFF38BDF8)],
        accent: const Color(0xFF38BDF8),
        border: const Color(0xFFBAE6FD),
        label: 'PLATINUM',
      );
    default:
      return (
        gradient: const [Color(0xFF5C2D0C), Color(0xFFA15826), Color(0xFFD99559)],
        accent: const Color(0xFFCD7F32),
        border: const Color(0xFFF3C59B),
        label: 'BRONZE',
      );
  }
}

IconData achievementIcon(String iconKey) {
  switch (iconKey) {
    case 'trophy':
    case 'crown':
      return Icons.emoji_events_rounded;
    case 'motorcycle':
      return Icons.two_wheeler_rounded;
    case 'heart':
    case 'favorite':
      return Icons.favorite_rounded;
    case 'shield':
    case 'safety':
      return Icons.verified_user_rounded;
    case 'clock':
    case 'reliable':
      return Icons.schedule_rounded;
    case 'rocket':
    case 'rising':
      return Icons.rocket_launch_rounded;
    case 'sparkle':
    case 'perfect':
      return Icons.auto_awesome_rounded;
    case 'flame':
    case 'streak':
      return Icons.local_fire_department_rounded;
    case 'compass':
      return Icons.explore_rounded;
    default:
      return Icons.workspace_premium_rounded;
  }
}

/// 3D-inspired metallic badge emblem.
/// Visually distinct between Passenger (shield/diamond) and Rider (motorcycle crest).
class TierBadgeEmblem extends StatelessWidget {
  const TierBadgeEmblem({
    super.key,
    required this.tierSlug,
    required this.role,
    this.size = 48,
    this.showLabel = false,
  });

  final String tierSlug;
  final String role;
  final double size;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final style = tierVisualStyle(tierSlug);
    final isRider = role == 'rider';
    final IconData icon = isRider
        ? (tierSlug == 'platinum'
            ? Icons.military_tech_rounded
            : Icons.two_wheeler_rounded)
        : (tierSlug == 'platinum'
            ? Icons.diamond_rounded
            : tierSlug == 'gold'
                ? Icons.shield_rounded
                : Icons.workspace_premium_rounded);

    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: isRider ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isRider ? null : BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: style.gradient,
        ),
        border: Border.all(color: style.border.withValues(alpha: 0.85), width: 2),
        boxShadow: [
          BoxShadow(
            color: style.accent.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: size * 0.08,
            left: size * 0.14,
            right: size * 0.14,
            child: Container(
              height: size * 0.24,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(size),
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.42),
                    Colors.white.withValues(alpha: 0.0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),
          Icon(icon, color: Colors.white, size: size * 0.52),
        ],
      ),
    );

    if (!showLabel) return badge;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: style.gradient),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '${style.label} ${isRider ? 'RIDER' : 'MEMBER'}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ],
    );
  }
}

/// Hero membership / achievement tier progress card.
class TierProgressCard extends StatelessWidget {
  const TierProgressCard({
    super.key,
    required this.dashboard,
    this.onCopyReferral,
  });

  final GamificationDashboard dashboard;
  final VoidCallback? onCopyReferral;

  @override
  Widget build(BuildContext context) {
    final acc = dashboard.account;
    final tier = dashboard.currentTier;
    final nextTier = dashboard.nextTier;
    final style = tierVisualStyle(tier.slug);
    final isRider = acc.role == 'rider';
    final progress = (dashboard.progressToNextPct / 100.0).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            BrandColors.deepSpace,
            style.gradient.first,
            style.gradient[1].withValues(alpha: 0.9),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: style.accent.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TierBadgeEmblem(tierSlug: tier.slug, role: acc.role, size: 54),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            tier.name,
                            style: AppTheme.displayStyle(
                              fontSize: 20,
                              color: Colors.white,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${tier.pointsMultiplier.toStringAsFixed(2)}x PTS',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      dashboard.currentRank != null
                          ? 'Ranked #${dashboard.currentRank} this month · ${dashboard.completedRides} verified rides'
                          : '${dashboard.completedRides} verified rides completed',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (dashboard.promoCampaign.active) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: BrandColors.amber.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: BrandColors.amber.withValues(alpha: 0.55),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.bolt_rounded,
                    color: BrandColors.amber,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${dashboard.promoCampaign.name} · ${dashboard.promoCampaign.multiplier.toStringAsFixed(1)}x Bonus Points Active',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              _MetricPill(
                label: 'Available',
                value: '${acc.availablePoints} pts',
              ),
              const SizedBox(width: 8),
              _MetricPill(
                label: 'Lifetime',
                value: '${acc.lifetimePoints} pts',
              ),
              const SizedBox(width: 8),
              _MetricPill(
                label: isRider ? 'Monthly Score' : 'Streak',
                value: isRider
                    ? (dashboard.riderPerformance?.score ?? acc.monthlyScore)
                        .toStringAsFixed(1)
                    : '${acc.currentStreak}d',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  nextTier != null
                      ? 'Progress to ${nextTier.name}'
                      : 'Maximum Tier Achieved!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${dashboard.progressToNextPct}%',
                style: AppTheme.monoStyle(color: Colors.white, fontSize: 12.5),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(style.border),
            ),
          ),
          if (nextTier != null) ...[
            const SizedBox(height: 6),
            Text(
              'Need ${dashboard.pointsToNextTier} more pts & ${dashboard.ridesToNextTier} more ride${dashboard.ridesToNextTier == 1 ? '' : 's'} to unlock ${nextTier.name}.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 11.5,
              ),
            ),
          ],
          if (tier.benefits.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: tier.benefits
                  .map(
                    (b) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '✓ $b',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (!isRider && acc.referralCode.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.card_giftcard_rounded,
                    color: BrandColors.amber,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Refer a Friend · Earn Bonus Points',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 11,
                          ),
                        ),
                        Text(
                          acc.referralCode,
                          style: AppTheme.monoStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: acc.referralCode));
                      onCopyReferral?.call();
                    },
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'Copy',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ).animate().fadeIn(duration: 320.ms).slideY(begin: 0.04, end: 0);
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.74),
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: AppTheme.monoStyle(color: Colors.white, fontSize: 13.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rider-exclusive weighted monthly performance breakdown card.
class RiderPerformanceScoreCard extends StatelessWidget {
  const RiderPerformanceScoreCard({super.key, required this.metrics});
  final RiderPerformanceMetrics metrics;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.speed_rounded,
                color: BrandColors.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Weighted Rider Performance Score',
                  style: AppTheme.displayStyle(fontSize: 15.5),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: BrandColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${metrics.score.toStringAsFixed(1)} pts',
                  style: AppTheme.monoStyle(
                    color: BrandColors.primary,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Rider of the Month uses a weighted score across verified rides, passenger ratings, reliability, and safety — excluding cancelled or disputed trips.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ScoreChip(
                icon: Icons.two_wheeler_rounded,
                label: 'Verified Rides',
                value: '${metrics.verifiedRides}',
                color: BrandColors.primary,
              ),
              _ScoreChip(
                icon: Icons.star_rounded,
                label: 'Rating',
                value: metrics.rating.toStringAsFixed(2),
                color: BrandColors.amber,
              ),
              _ScoreChip(
                icon: Icons.verified_rounded,
                label: 'Reliability',
                value: '${metrics.completionRatePct.toStringAsFixed(0)}%',
                color: BrandColors.emerald,
              ),
              _ScoreChip(
                icon: Icons.health_and_safety_rounded,
                label: 'Safety Score',
                value: '${metrics.safetyScore.toStringAsFixed(0)}/100',
                color: BrandColors.violet,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScoreChip extends StatelessWidget {
  const _ScoreChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).textTheme.bodySmall?.color,
                ),
              ),
              Text(
                value,
                style: AppTheme.monoStyle(fontSize: 12.5, color: color),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Digital badges collection grid (Unlocked + Locked achievements).
class AchievementBadgeGrid extends StatelessWidget {
  const AchievementBadgeGrid({
    super.key,
    required this.unlocked,
    required this.allDefs,
  });

  final List<AchievementBadge> unlocked;
  final List<AchievementDef> allDefs;

  @override
  Widget build(BuildContext context) {
    final unlockedSlugs = unlocked.map((u) => u.slug).toSet();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: BrandColors.amber,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Achievement Collection',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(fontSize: 16),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${unlockedSlugs.length}/${allDefs.length} unlocked',
                style: AppTheme.monoStyle(
                  fontSize: 12,
                  color: BrandColors.primary,
                ),
              ),
            ],
          ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 680
                    ? 4
                    : (constraints.maxWidth >= 480
                        ? 3
                        : (constraints.maxWidth >= 240 ? 2 : 1));
                final tileW =
                    ((constraints.maxWidth - (cols - 1) * 10) / cols)
                        .floorToDouble();
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: allDefs.map((def) {
                    final isUnlocked = unlockedSlugs.contains(def.slug);
                    return SizedBox(
                      width: tileW,
                      child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: isUnlocked
                          ? BrandColors.amber.withValues(
                              alpha: isDark ? 0.14 : 0.09,
                            )
                          : (isDark
                              ? BrandColors.darkElevated
                              : Colors.grey.shade100),
                      border: Border.all(
                        color: isUnlocked
                            ? BrandColors.amber.withValues(alpha: 0.55)
                            : Colors.grey.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: isUnlocked
                                  ? BrandColors.amber
                                  : Colors.grey.shade400,
                              child: Icon(
                                achievementIcon(def.iconKey),
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            const Spacer(),
                            if (def.limitedTime)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: BrandColors.violet.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'LIMITED',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    color: BrandColors.violet,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          def.name,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: isUnlocked
                                ? null
                                : Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.color,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          def.description,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(fontSize: 10.5),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isUnlocked
                              ? '✓ Unlocked · +${def.bonusPoints} pts'
                              : 'Locked · +${def.bonusPoints} pts',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: isUnlocked
                                ? BrandColors.emerald
                                : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
    );
  }
}

/// Daily / Weekly / Monthly challenges list.
class ChallengesListSection extends StatelessWidget {
  const ChallengesListSection({super.key, required this.challenges});
  final List<GamificationChallenge> challenges;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flag_rounded, color: BrandColors.emerald),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Daily & Weekly Challenges',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(fontSize: 16),
                ),
              ),
            ],
          ),
            const SizedBox(height: 10),
            if (challenges.isEmpty)
              Text(
                'No active challenges right now. Check back soon!',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              ...challenges.map((c) {
                final ratio = (c.currentCount / c.targetCount).clamp(0.0, 1.0);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: BrandColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              c.cadence.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: BrandColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              c.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          Text(
                            '+${c.bonusPoints} pts',
                            style: AppTheme.monoStyle(
                              fontSize: 12,
                              color: BrandColors.emerald,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        c.description,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 7,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  c.completed
                                      ? BrandColors.emerald
                                      : BrandColors.primary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            c.completed
                                ? 'Done ✓'
                                : '${c.currentCount}/${c.targetCount}',
                            style: AppTheme.monoStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
    );
  }
}

/// Rewards Wallet: Redeemable Vouchers + My Redeemed Vouchers + Points Ledger.
class RewardsWalletSection extends StatelessWidget {
  const RewardsWalletSection({
    super.key,
    required this.dashboard,
    required this.onRedeemVoucher,
    required this.onUseVoucher,
    this.busyVoucherId,
  });

  final GamificationDashboard dashboard;
  final ValueChanged<RewardVoucher> onRedeemVoucher;
  final ValueChanged<VoucherRedemption> onUseVoucher;
  final String? busyVoucherId;

  static const _tierOrder = {
    'bronze': 0,
    'silver': 1,
    'gold': 2,
    'platinum': 3,
  };

  @override
  Widget build(BuildContext context) {
    final acc = dashboard.account;
    final myRank = _tierOrder[acc.currentTierSlug] ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.confirmation_number_rounded,
                    color: BrandColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Rewards Store & Vouchers',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${acc.availablePoints} pts',
                      style: AppTheme.monoStyle(
                        fontSize: 12,
                        color: BrandColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (dashboard.availableVouchers.isEmpty)
                Text(
                  'No vouchers available right now.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                ...dashboard.availableVouchers.map((v) {
                  final reqRank = _tierOrder[v.minTierSlug] ?? 0;
                  final tierOk = myRank >= reqRank;
                  final ptsOk = acc.availablePoints >= v.pointsCost;
                  final canRedeem = tierOk && ptsOk && v.stock > 0;
                  final busy = busyVoucherId == v.id;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Theme.of(context).dividerColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: BrandColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  '₱${v.discountPhp.toStringAsFixed(0)}',
                                  style: AppTheme.monoStyle(
                                    color: BrandColors.primary,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    v.description,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${v.pointsCost} pts · Min ${v.minTierSlug.toUpperCase()} · ${v.stock} left',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: tierOk
                                          ? BrandColors.emerald
                                          : BrandColors.amber,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(38),
                          ),
                          onPressed: canRedeem && !busy
                              ? () => onRedeemVoucher(v)
                              : null,
                          child: busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  tierOk
                                      ? 'Redeem (${v.pointsCost} pts)'
                                      : 'Locked · Needs ${v.minTierSlug.toUpperCase()}',
                                ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: BrandColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'My Vouchers (${dashboard.myVouchers.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (dashboard.myVouchers.isEmpty)
                Text(
                  'Redeem your earned points above to collect ride discounts and incentives.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                ...dashboard.myVouchers.map((r) {
                  final isAvail = r.status == 'available';
                  final badgeColor = isAvail
                      ? BrandColors.emerald
                      : (r.status == 'used'
                          ? BrandColors.primary
                          : BrandColors.rose);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Theme.of(context).dividerColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.voucherTitle,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Code: ${r.code}',
                                    style: AppTheme.monoStyle(fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusBadge(label: r.status, color: badgeColor),
                          ],
                        ),
                        if (isAvail) ...[
                          const SizedBox(height: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(38),
                            ),
                            onPressed: () => onUseVoucher(r),
                            child: const Text('Use Now'),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.history_rounded, color: BrandColors.violet),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Points Ledger',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (dashboard.transactions.isEmpty)
                Text(
                  'Complete verified rides to start earning points.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                ...dashboard.transactions.take(15).map((tx) {
                  final isPos = tx.pointsDelta >= 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: MobileLedgerRow(
                      isCredit: isPos,
                      title: tx.description,
                      subtitle: tx.txType.replaceAll('_', ' ').toUpperCase(),
                      timestamp: tx.createdAt.length >= 16
                          ? tx.createdAt.substring(0, 16).replaceFirst('T', ' ')
                          : tx.createdAt,
                      amountText: '${isPos ? '+' : ''}${tx.pointsDelta} pts',
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

/// Monthly Leaderboard with category switcher, historical month selector,
/// Monthly Award Winner spotlights, Top-3 podium, and current user highlight.
class MonthlyLeaderboardView extends StatelessWidget {
  const MonthlyLeaderboardView({
    super.key,
    required this.role,
    required this.selectedCategory,
    required this.onCategoryChanged,
    required this.onMonthChanged,
    this.leaderboard,
    this.monthlyAwards = const [],
    this.currentUserId,
    this.loading = false,
  });

  final String role;
  final String selectedCategory;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<String> onMonthChanged;
  final LeaderboardResponse? leaderboard;
  final List<MonthlyAward> monthlyAwards;
  final String? currentUserId;
  final bool loading;

  List<({String key, String label})> get _categories => role == 'rider'
      ? const [
          (key: 'overall_performance', label: 'Overall Score'),
          (key: 'completed_rides', label: 'Most Rides'),
          (key: 'passenger_satisfaction', label: 'Top Rated'),
          (key: 'most_reliable', label: 'Most Reliable'),
        ]
      : const [
          (key: 'points_earned', label: 'Points Earned'),
          (key: 'completed_rides', label: 'Completed Rides'),
          (key: 'booking_streak', label: 'Booking Streak'),
        ];

  @override
  Widget build(BuildContext context) {
    final entries = leaderboard?.entries ?? const <LeaderboardEntry>[];
    final months = leaderboard?.availableMonths ?? const <String>[];
    final currentMonth = leaderboard?.monthKey ?? '';
    final targetAwardType =
        role == 'rider' ? 'rider_of_the_month' : 'passenger_of_the_month';
    final featuredAwards =
        monthlyAwards.where((a) => a.awardType == targetAwardType).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (featuredAwards.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                colors: [Color(0xFF78350F), Color(0xFFD97706)],
              ),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.white24,
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: Colors.amberAccent,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${role == 'rider' ? 'RIDER' : 'PASSENGER'} OF THE MONTH · ${featuredAwards.first.monthKey}',
                        style: const TextStyle(
                          color: Colors.amberAccent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        featuredAwards.first.fullName,
                        style: AppTheme.displayStyle(
                          fontSize: 16.5,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        featuredAwards.first.summary,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.leaderboard_rounded,
                    color: BrandColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${role == 'rider' ? 'Rider' : 'Passenger'} Monthly Leaderboard',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (months.isNotEmpty)
                    DropdownButton<String>(
                        value: months.contains(currentMonth)
                            ? currentMonth
                            : months.first,
                        underline: const SizedBox.shrink(),
                        isDense: true,
                        items: months
                            .map(
                              (m) => DropdownMenuItem(
                                value: m,
                                child: Text(
                                  m,
                                  style: AppTheme.monoStyle(fontSize: 12),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) onMonthChanged(val);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _categories.map((cat) {
                    final selected = selectedCategory == cat.key;
                    return ChoiceChip(
                      label: Text(cat.label),
                      selected: selected,
                      onSelected: (_) => onCategoryChanged(cat.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                if (loading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'No rankings recorded for this month yet.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  )
                else ...[
                  // Top-3 Podium
                  if (entries.length >= 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (entries.length >= 2)
                            Expanded(
                              child: _PodiumTile(
                                entry: entries[1],
                                medalColor: const Color(0xFF94A3B8),
                                height: 84,
                              ),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _PodiumTile(
                              entry: entries[0],
                              medalColor: const Color(0xFFF59E0B),
                              height: 102,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (entries.length >= 3)
                            Expanded(
                              child: _PodiumTile(
                                entry: entries[2],
                                medalColor: const Color(0xFFCD7F32),
                                height: 74,
                              ),
                            ),
                        ],
                      ),
                    ),
                  // Full Ranking Rows
                  ...entries.map((e) {
                    final isMe = currentUserId != null && e.userId == currentUserId;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: isMe
                            ? BrandColors.primary.withValues(alpha: 0.1)
                            : Colors.transparent,
                        border: Border.all(
                          color: isMe
                              ? BrandColors.primary.withValues(alpha: 0.45)
                              : Theme.of(context).dividerColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '#${e.rank}',
                              style: AppTheme.monoStyle(
                                fontSize: 13,
                                color: e.rank <= 3
                                    ? BrandColors.amber
                                    : Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.color,
                              ),
                            ),
                          ),
                          TierBadgeEmblem(
                            tierSlug: e.tierSlug,
                            role: role,
                            size: 30,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isMe ? '${e.fullName} (You)' : e.fullName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: isMe ? BrandColors.primary : null,
                                  ),
                                ),
                                Text(
                                  '${e.verifiedRides} rides · ★ ${e.rating.toStringAsFixed(2)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Text(
                            e.metricLabel,
                            style: AppTheme.monoStyle(
                              fontSize: 12.5,
                              color: BrandColors.primary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
        ),
      ],
    );
  }
}

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({
    required this.entry,
    required this.medalColor,
    required this.height,
  });

  final LeaderboardEntry entry;
  final Color medalColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            medalColor.withValues(alpha: 0.28),
            medalColor.withValues(alpha: 0.08),
          ],
        ),
        border: Border.all(color: medalColor.withValues(alpha: 0.6)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '#${entry.rank}',
            style: AppTheme.monoStyle(color: medalColor, fontSize: 14),
          ),
          const SizedBox(height: 3),
          Text(
            entry.fullName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            entry.metricLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.monoStyle(fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

Future<void> showTierUpgradeCelebration(
  BuildContext context, {
  required String tierSlug,
  required String tierName,
  required String role,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => ConfettiBurstOverlay(
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ModernLottieBadge(
                assetPath: 'assets/animations/celebration_spark.json',
                size: 56,
              ),
              const SizedBox(height: 6),
              TierBadgeEmblem(tierSlug: tierSlug, role: role, size: 78)
                  .animate()
                  .scale(duration: 420.ms, curve: Curves.elasticOut),
              const SizedBox(height: 14),
              Text(
                'Tier Unlocked!',
                style: AppTheme.displayStyle(fontSize: 20),
              ),
              const SizedBox(height: 6),
              Text(
                'Congratulations! You reached $tierName status!',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Awesome!'),
          ),
        ],
      ),
    ),
  );
}

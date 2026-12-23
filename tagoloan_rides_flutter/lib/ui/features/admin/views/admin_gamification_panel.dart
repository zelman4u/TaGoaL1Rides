import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/gamification_widgets.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../widgets/admin_table_kit.dart';

class AdminGamificationPanel extends StatefulWidget {
  const AdminGamificationPanel({
    super.key,
    required this.api,
    required this.overview,
    required this.onRefresh,
    required this.onSnack,
  });

  final ApiClient api;
  final AdminGamificationOverview? overview;
  final Future<void> Function() onRefresh;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<AdminGamificationPanel> createState() => _AdminGamificationPanelState();
}

class _AdminGamificationPanelState extends State<AdminGamificationPanel> {
  int _subTab = 0; // 0=Analytics, 1=Tiers&Rules, 2=Vouchers&Challenges, 3=Leaderboards&Awards, 4=Accounts&Fraud
  bool _saving = false;

  final _pasPtsCtrl = TextEditingController();
  final _rdrPtsCtrl = TextEditingController();
  final _streakDaysCtrl = TextEditingController();
  final _streakBonusCtrl = TextEditingController();
  final _refBonusCtrl = TextEditingController();
  final _fiveStarCtrl = TextEditingController();
  final _monthlyBonusCtrl = TextEditingController();
  final _wRidesCtrl = TextEditingController();
  final _wRatingCtrl = TextEditingController();
  final _wRelCtrl = TextEditingController();
  final _wSafetyCtrl = TextEditingController();
  final _promoNameCtrl = TextEditingController();
  final _promoMultCtrl = TextEditingController();
  bool _promoActive = false;

  String? _syncedUpdatedAt;

  @override
  void didUpdateWidget(covariant AdminGamificationPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncIfNeeded();
  }

  @override
  void initState() {
    super.initState();
    _syncIfNeeded();
  }

  void _syncIfNeeded() {
    final cfg = widget.overview?.config;
    if (cfg == null) return;
    if (_syncedUpdatedAt == cfg.updatedAt && _pasPtsCtrl.text.isNotEmpty) return;
    _syncedUpdatedAt = cfg.updatedAt;
    _pasPtsCtrl.text = '${cfg.passengerPointsPerRide}';
    _rdrPtsCtrl.text = '${cfg.riderPointsPerRide}';
    _streakDaysCtrl.text = '${cfg.streakTargetDays}';
    _streakBonusCtrl.text = '${cfg.streakBonusPoints}';
    _refBonusCtrl.text = '${cfg.referralBonusPoints}';
    _fiveStarCtrl.text = '${cfg.fiveStarRatingBonus}';
    _monthlyBonusCtrl.text = '${cfg.monthlyAwardBonusPoints}';
    _wRidesCtrl.text = '${cfg.riderScoreWeightRides}';
    _wRatingCtrl.text = '${cfg.riderScoreWeightRating}';
    _wRelCtrl.text = '${cfg.riderScoreWeightReliability}';
    _wSafetyCtrl.text = '${cfg.riderScoreWeightSafety}';
    _promoNameCtrl.text = cfg.promoCampaignName;
    _promoMultCtrl.text = '${cfg.promoCampaignMultiplier}';
    _promoActive = cfg.promoCampaignActive;
  }

  @override
  void dispose() {
    _pasPtsCtrl.dispose();
    _rdrPtsCtrl.dispose();
    _streakDaysCtrl.dispose();
    _streakBonusCtrl.dispose();
    _refBonusCtrl.dispose();
    _fiveStarCtrl.dispose();
    _monthlyBonusCtrl.dispose();
    _wRidesCtrl.dispose();
    _wRatingCtrl.dispose();
    _wRelCtrl.dispose();
    _wSafetyCtrl.dispose();
    _promoNameCtrl.dispose();
    _promoMultCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveConfig() async {
    setState(() => _saving = true);
    try {
      await widget.api.adminUpdateGamificationConfig({
        'passengerPointsPerRide': int.tryParse(_pasPtsCtrl.text) ?? 50,
        'riderPointsPerRide': int.tryParse(_rdrPtsCtrl.text) ?? 40,
        'streakTargetDays': int.tryParse(_streakDaysCtrl.text) ?? 3,
        'streakBonusPoints': int.tryParse(_streakBonusCtrl.text) ?? 75,
        'referralBonusPoints': int.tryParse(_refBonusCtrl.text) ?? 150,
        'fiveStarRatingBonus': int.tryParse(_fiveStarCtrl.text) ?? 20,
        'monthlyAwardBonusPoints': int.tryParse(_monthlyBonusCtrl.text) ?? 500,
        'riderScoreWeightRides': double.tryParse(_wRidesCtrl.text) ?? 2.5,
        'riderScoreWeightRating': double.tryParse(_wRatingCtrl.text) ?? 25.0,
        'riderScoreWeightReliability': double.tryParse(_wRelCtrl.text) ?? 0.8,
        'riderScoreWeightSafety': double.tryParse(_wSafetyCtrl.text) ?? 0.5,
        'promoCampaignName': _promoNameCtrl.text.trim(),
        'promoCampaignMultiplier': double.tryParse(_promoMultCtrl.text) ?? 1.5,
        'promoCampaignActive': _promoActive,
      });
      await widget.onRefresh();
      widget.onSnack('Gamification scoring & campaign rules saved!');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openEditTierDialog(MembershipTier tier) async {
    final ptsCtrl = TextEditingController(text: '${tier.minPoints}');
    final ridesCtrl = TextEditingController(text: '${tier.minRides}');
    final multCtrl = TextEditingController(text: '${tier.pointsMultiplier}');
    await showModernCrudModal<void>(
      context,
      title: 'Edit ${tier.name}',
      subtitle: '${tier.role.toUpperCase()} tier progression thresholds',
      icon: LucideIcons.award,
      accentColor: tierVisualStyle(tier.slug).accent,
      primaryLabel: 'Save Tier',
      primaryIcon: LucideIcons.save,
      maxWidth: 440,
      onPrimary: (_) async {
        try {
          final updated = MembershipTier(
            id: tier.id,
            role: tier.role,
            slug: tier.slug,
            name: tier.name,
            minPoints: int.tryParse(ptsCtrl.text) ?? tier.minPoints,
            minRides: int.tryParse(ridesCtrl.text) ?? tier.minRides,
            minRating: tier.minRating,
            pointsMultiplier:
                double.tryParse(multCtrl.text) ?? tier.pointsMultiplier,
            benefits: tier.benefits,
            badgeColor: tier.badgeColor,
            active: tier.active,
          );
          await widget.api.adminUpdateMembershipTiers([updated]);
          await widget.onRefresh();
          widget.onSnack('${tier.name} rules updated.');
        } catch (e) {
          widget.onSnack(e.toString(), isError: true);
        }
      },
      bodyBuilder: (_, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: ptsCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Min Lifetime Points',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: ridesCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Min Verified Rides',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: multCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Points Multiplier (e.g. 1.25)',
            ),
          ),
        ],
      ),
    );
    ptsCtrl.dispose();
    ridesCtrl.dispose();
    multCtrl.dispose();
  }

  Future<void> _openCreateVoucherDialog() async {
    String role = 'passenger';
    String minTier = 'bronze';
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final costCtrl = TextEditingController(text: '150');
    final discCtrl = TextEditingController(text: '35');
    final stockCtrl = TextEditingController(text: '100');

    await showModernCrudModal<void>(
      context,
      title: 'Create Reward Voucher',
      subtitle: 'Configure redeemable discounts & rider incentives',
      icon: LucideIcons.ticket,
      accentColor: BrandColors.emerald,
      primaryLabel: 'Create Voucher',
      primaryIcon: LucideIcons.plus,
      maxWidth: 500,
      onPrimary: (_) async {
        try {
          await widget.api.adminCreateVoucher({
            'role': role,
            'title': titleCtrl.text.trim(),
            'description': descCtrl.text.trim(),
            'pointsCost': int.tryParse(costCtrl.text) ?? 150,
            'discountPhp': double.tryParse(discCtrl.text) ?? 35,
            'minTierSlug': minTier,
            'stock': int.tryParse(stockCtrl.text) ?? 100,
          });
          await widget.onRefresh();
          widget.onSnack('Voucher created!');
        } catch (e) {
          widget.onSnack(e.toString(), isError: true);
        }
      },
      bodyBuilder: (_, setModal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: role,
            decoration: const InputDecoration(labelText: 'Target Role'),
            items: const [
              DropdownMenuItem(value: 'passenger', child: Text('Passenger')),
              DropdownMenuItem(value: 'rider', child: Text('Motorcycle Rider')),
            ],
            onChanged: (v) {
              if (v != null) setModal(() => role = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'Voucher Title'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: descCtrl,
            decoration: const InputDecoration(labelText: 'Description'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Points Cost'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: discCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Value (₱)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: minTier,
                  decoration: const InputDecoration(labelText: 'Min Tier'),
                  items: const [
                    DropdownMenuItem(value: 'bronze', child: Text('Bronze')),
                    DropdownMenuItem(value: 'silver', child: Text('Silver')),
                    DropdownMenuItem(value: 'gold', child: Text('Gold')),
                    DropdownMenuItem(value: 'platinum', child: Text('Platinum')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModal(() => minTier = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: stockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Stock'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    costCtrl.dispose();
    discCtrl.dispose();
    stockCtrl.dispose();
  }

  Future<void> _openCreateChallengeDialog() async {
    String role = 'passenger';
    String cadence = 'weekly';
    String metric = 'completed_rides';
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '5');
    final bonusCtrl = TextEditingController(text: '120');

    await showModernCrudModal<void>(
      context,
      title: 'Create Gamification Challenge',
      subtitle: 'Launch daily, weekly, or monthly bonus point goals',
      icon: LucideIcons.flag,
      accentColor: BrandColors.violet,
      primaryLabel: 'Create Challenge',
      primaryIcon: LucideIcons.plus,
      maxWidth: 500,
      onPrimary: (_) async {
        try {
          await widget.api.adminCreateChallenge({
            'role': role,
            'cadence': cadence,
            'metric': metric,
            'title': titleCtrl.text.trim(),
            'description': descCtrl.text.trim(),
            'targetCount': int.tryParse(targetCtrl.text) ?? 5,
            'bonusPoints': int.tryParse(bonusCtrl.text) ?? 120,
          });
          await widget.onRefresh();
          widget.onSnack('Challenge created!');
        } catch (e) {
          widget.onSnack(e.toString(), isError: true);
        }
      },
      bodyBuilder: (_, setModal) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: role,
            decoration: const InputDecoration(labelText: 'Target Role'),
            items: const [
              DropdownMenuItem(value: 'passenger', child: Text('Passenger')),
              DropdownMenuItem(value: 'rider', child: Text('Motorcycle Rider')),
            ],
            onChanged: (v) {
              if (v != null) setModal(() => role = v);
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: cadence,
            decoration: const InputDecoration(labelText: 'Cadence'),
            items: const [
              DropdownMenuItem(value: 'daily', child: Text('Daily')),
              DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
              DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
            ],
            onChanged: (v) {
              if (v != null) setModal(() => cadence = v);
            },
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: metric,
            decoration: const InputDecoration(labelText: 'Goal Metric'),
            items: const [
              DropdownMenuItem(
                value: 'completed_rides',
                child: Text('Completed Rides'),
              ),
              DropdownMenuItem(
                value: 'five_star_trips',
                child: Text('5-Star Trips'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setModal(() => metric = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'Challenge Title'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: descCtrl,
            decoration: const InputDecoration(labelText: 'Description'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Target Count'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: bonusCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Bonus Points'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    targetCtrl.dispose();
    bonusCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ov = widget.overview;
    if (ov == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminModuleHeader(
          title: 'Rewards & Gamification Management',
          subtitle:
              'Manage Passenger membership tiers, Rider achievements, vouchers, challenges, monthly awards, and anti-fraud',
          trailing: SegmentedButton<int>(
            segments: [
              const ButtonSegment(value: 0, label: Text('Analytics')),
              const ButtonSegment(value: 1, label: Text('Tiers & Rules')),
              const ButtonSegment(value: 2, label: Text('Vouchers')),
              const ButtonSegment(value: 3, label: Text('Awards')),
              ButtonSegment(
                value: 4,
                label: Text(
                  'Accounts${ov.suspiciousCount > 0 ? ' (${ov.suspiciousCount})' : ''}',
                ),
              ),
            ],
            selected: {_subTab},
            onSelectionChanged: (v) => setState(() => _subTab = v.first),
          ),
        ),
        const SizedBox(height: 16),
        if (_subTab == 0) _buildAnalytics(ov),
        if (_subTab == 1) _buildTiersAndRules(ov),
        if (_subTab == 2) _buildVouchersAndChallenges(ov),
        if (_subTab == 3) _buildLeaderboardsAndAwards(ov),
        if (_subTab == 4) _buildAccountsAndFraud(ov),
      ],
    );
  }

  Widget _buildAnalytics(AdminGamificationOverview ov) {
    final dist = ov.tierDistribution;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSummaryStrip(
          items: [
            (
              label: 'Total Points Issued',
              value: '${ov.totalPointsIssued} pts',
              icon: Icons.stars_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Points Redeemed',
              value: '${ov.totalPointsRedeemed} pts',
              icon: Icons.redeem_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Vouchers Claimed',
              value: '${ov.totalVoucherRedemptions}',
              icon: Icons.confirmation_number_rounded,
              color: BrandColors.amber,
            ),
            (
              label: 'Badges Unlocked',
              value: '${ov.totalAchievementsUnlocked}',
              icon: Icons.workspace_premium_rounded,
              color: BrandColors.violet,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: 'Membership Tier Distribution',
          subtitle: 'Active Passenger (P) and Rider (R) counts across Bronze, Silver, Gold, and Platinum',
          icon: Icons.bar_chart_rounded,
          child: SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) {
                        final idx = v.toInt();
                        if (idx < 0 || idx >= dist.length) return const SizedBox.shrink();
                        final item = dist[idx];
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${item.role == 'rider' ? 'R' : 'P'}-${item.slug.substring(0, 3).toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (int i = 0; i < dist.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: dist[i].memberCount.toDouble(),
                          width: 24,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                          color: tierVisualStyle(dist[i].slug).accent,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: 'Promotional Bonus Points Campaign',
          subtitle: 'Temporarily boost earned points across all verified trips',
          icon: Icons.bolt_rounded,
          trailing: FilledButton.icon(
            onPressed: _saving ? null : _saveConfig,
            icon: const Icon(Icons.save_rounded, size: 17),
            label: const Text('Save Campaign'),
          ),
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _promoActive,
                onChanged: (v) => setState(() => _promoActive = v),
                title: const Text(
                  'Activate Bonus Points Multiplier Campaign',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Applies automatically to all verified completed passenger and rider rides',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _promoNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Campaign Name',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _promoMultCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Multiplier (e.g. 2.0)',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTiersAndRules(AdminGamificationOverview ov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSurfacePanel(
          title: 'Point Earning & Weighted Rider Score Formula',
          subtitle: 'Adjust point rewards and Rider of the Month scoring weights',
          icon: Icons.tune_rounded,
          trailing: FilledButton.icon(
            onPressed: _saving ? null : _saveConfig,
            icon: const Icon(Icons.save_rounded, size: 17),
            label: const Text('Save Scoring Rules'),
          ),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _NumField(ctrl: _pasPtsCtrl, label: 'Passenger Pts / Ride'),
              _NumField(ctrl: _rdrPtsCtrl, label: 'Rider Pts / Ride'),
              _NumField(ctrl: _streakDaysCtrl, label: 'Streak Target Days'),
              _NumField(ctrl: _streakBonusCtrl, label: 'Streak Bonus Pts'),
              _NumField(ctrl: _refBonusCtrl, label: 'Referral Bonus Pts'),
              _NumField(ctrl: _fiveStarCtrl, label: '5-Star Rating Bonus'),
              _NumField(ctrl: _monthlyBonusCtrl, label: 'Monthly Award Bonus'),
              _NumField(ctrl: _wRidesCtrl, label: 'Weight: Verified Rides'),
              _NumField(ctrl: _wRatingCtrl, label: 'Weight: Rating'),
              _NumField(ctrl: _wRelCtrl, label: 'Weight: Reliability %'),
              _NumField(ctrl: _wSafetyCtrl, label: 'Weight: Safety Score'),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Membership & Achievement Tiers',
          subtitle: 'Click any tier row to view all perks and edit point/ride thresholds',
          icon: Icons.workspace_premium_rounded,
          countLabel: '${ov.tiers.length} tiers',
          onRowTap: (idx) {
            if (idx < ov.tiers.length) _openTierModal(ov.tiers[idx]);
          },
          columns: const [
            'Tier Name',
            'Role',
            'Min Points',
            'Min Rides',
            'Multiplier',
            'Key Perks',
            'Action',
          ],
          rows: [
            for (final t in ov.tiers)
              [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TierBadgeEmblem(tierSlug: t.slug, role: t.role, size: 32),
                    const SizedBox(width: 10),
                    Text(
                      t.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                AdminPillBadge(
                  label: t.role,
                  color: t.role == 'rider'
                      ? BrandColors.primary
                      : BrandColors.sky,
                ),
                Text('${t.minPoints} pts', style: AppTheme.monoStyle(fontSize: 12.5)),
                Text('${t.minRides} rides', style: AppTheme.monoStyle(fontSize: 12.5)),
                Text(
                  '${t.pointsMultiplier}x',
                  style: AppTheme.monoStyle(
                    fontSize: 12.5,
                    color: BrandColors.emerald,
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    t.benefits.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _openEditTierDialog(t),
                  child: const Text('Edit'),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildVouchersAndChallenges(AdminGamificationOverview ov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminDataTableCard(
          title: 'Reward Vouchers Catalog',
          subtitle: 'Click any voucher row to inspect details, edit stock/cost, or pause/activate',
          icon: Icons.confirmation_number_rounded,
          countLabel: '${ov.vouchers.length} vouchers',
          onRowTap: (idx) {
            if (idx < ov.vouchers.length) _openVoucherModal(ov.vouchers[idx]);
          },
          toolbar: FilledButton.icon(
            onPressed: _openCreateVoucherDialog,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('New Voucher'),
          ),
          columns: const [
            'Voucher',
            'Role',
            'Points Cost',
            'Value (₱)',
            'Min Tier',
            'Stock',
            'Status',
            'Active',
          ],
          rows: [
            for (final v in ov.vouchers)
              [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        v.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        v.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AdminPillBadge(
                  label: v.role,
                  color: v.role == 'rider'
                      ? BrandColors.primary
                      : BrandColors.sky,
                ),
                Text('${v.pointsCost} pts', style: AppTheme.monoStyle(fontSize: 12.5)),
                Text(
                  '₱${v.discountPhp.toStringAsFixed(0)}',
                  style: AppTheme.monoStyle(
                    fontSize: 12.5,
                    color: BrandColors.emerald,
                  ),
                ),
                AdminPillBadge(
                  label: v.minTierSlug,
                  color: tierVisualStyle(v.minTierSlug).accent,
                ),
                Text('${v.stock}', style: AppTheme.monoStyle(fontSize: 12.5)),
                AdminPillBadge(
                  label: v.active ? 'Active' : 'Paused',
                  color: v.active ? BrandColors.emerald : Colors.grey,
                ),
                Switch(
                  value: v.active,
                  onChanged: (val) async {
                    try {
                      await widget.api.adminUpdateVoucher(v.id, {'active': val});
                      await widget.onRefresh();
                    } catch (e) {
                      widget.onSnack(e.toString(), isError: true);
                    }
                  },
                ),
              ],
          ],
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Daily & Weekly Challenges',
          subtitle: 'Click any challenge row to view full rules or pause/activate',
          icon: Icons.flag_rounded,
          countLabel: '${ov.challenges.length} challenges',
          onRowTap: (idx) {
            if (idx < ov.challenges.length) {
              _openChallengeModal(ov.challenges[idx]);
            }
          },
          toolbar: FilledButton.icon(
            onPressed: _openCreateChallengeDialog,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('New Challenge'),
          ),
          columns: const [
            'Challenge Title',
            'Cadence',
            'Role',
            'Target Goal',
            'Bonus Reward',
            'Status',
            'Active',
          ],
          rows: [
            for (final c in ov.challenges)
              [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        c.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        c.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AdminPillBadge(label: c.cadence, color: BrandColors.violet),
                AdminPillBadge(
                  label: c.role,
                  color: c.role == 'rider'
                      ? BrandColors.primary
                      : BrandColors.sky,
                ),
                Text(
                  '${c.targetCount} ${c.metric.replaceAll('_', ' ')}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                Text(
                  '+${c.bonusPoints} pts',
                  style: AppTheme.monoStyle(
                    fontSize: 12.5,
                    color: BrandColors.emerald,
                  ),
                ),
                AdminPillBadge(
                  label: c.active ? 'Active' : 'Paused',
                  color: c.active ? BrandColors.emerald : Colors.grey,
                ),
                Switch(
                  value: c.active,
                  onChanged: (val) async {
                    try {
                      await widget.api.adminUpdateChallenge(c.id, {'active': val});
                      await widget.onRefresh();
                    } catch (e) {
                      widget.onSnack(e.toString(), isError: true);
                    }
                  },
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildLeaderboardsAndAwards(AdminGamificationOverview ov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSurfacePanel(
          title: 'Monthly Awards Finalization (${ov.monthKey})',
          subtitle:
              'Announces Rider of the Month (weighted score) & Passenger of the Month with automatic notifications and bonus points',
          icon: Icons.emoji_events_rounded,
          trailing: FilledButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    try {
                      final res = await widget.api.adminFinalizeMonthlyAwards(
                        monthKey: ov.monthKey,
                      );
                      await widget.onRefresh();
                      widget.onSnack(
                        res.awards.isEmpty
                            ? 'Awards for ${ov.monthKey} were already finalized.'
                            : 'Finalized ${res.awards.length} award(s) for ${ov.monthKey}!',
                      );
                    } catch (e) {
                      widget.onSnack(e.toString(), isError: true);
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  },
            icon: const Icon(Icons.verified_rounded, size: 17),
            label: const Text('Finalize Month Awards'),
          ),
          child: Text(
            'Cancelled, fraudulent, and disputed trips are automatically excluded before calculating final rankings. Historical month records remain preserved in the Hall of Fame below.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Top Riders Leaderboard (${ov.monthKey})',
          subtitle: 'Click any rider row to view full monthly ranking breakdown',
          icon: Icons.two_wheeler_rounded,
          countLabel: '${ov.topRiders.length} riders',
          onRowTap: (idx) {
            final shown = ov.topRiders.take(10).toList();
            if (idx < shown.length) {
              _openLeaderboardModal(shown[idx], role: 'rider', monthKey: ov.monthKey);
            }
          },
          columns: const [
            'Rank',
            'Rider',
            'Tier',
            'Verified Rides',
            'Rating',
            'Weighted Score',
          ],
          rows: [
            for (final e in ov.topRiders.take(10))
              [
                Text(
                  '#${e.rank}',
                  style: AppTheme.monoStyle(
                    fontSize: 13.5,
                    color: e.rank <= 3 ? BrandColors.amber : null,
                  ),
                ),
                Text(
                  e.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TierBadgeEmblem(tierSlug: e.tierSlug, role: 'rider', size: 26),
                    const SizedBox(width: 8),
                    Text(e.tierSlug.toUpperCase(), style: AppTheme.monoStyle(fontSize: 11.5)),
                  ],
                ),
                Text('${e.verifiedRides}', style: AppTheme.monoStyle(fontSize: 12.5)),
                Text('★ ${e.rating.toStringAsFixed(2)}', style: AppTheme.monoStyle(fontSize: 12.5)),
                Text(
                  e.metricLabel,
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    color: BrandColors.primary,
                  ),
                ),
              ],
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Top Passengers Leaderboard (${ov.monthKey})',
          subtitle: 'Click any passenger row to view full monthly ranking breakdown',
          icon: Icons.person_rounded,
          countLabel: '${ov.topPassengers.length} passengers',
          onRowTap: (idx) {
            final shown = ov.topPassengers.take(10).toList();
            if (idx < shown.length) {
              _openLeaderboardModal(shown[idx], role: 'passenger', monthKey: ov.monthKey);
            }
          },
          columns: const [
            'Rank',
            'Passenger',
            'Membership Tier',
            'Verified Rides',
            'Points Earned',
          ],
          rows: [
            for (final e in ov.topPassengers.take(10))
              [
                Text(
                  '#${e.rank}',
                  style: AppTheme.monoStyle(
                    fontSize: 13.5,
                    color: e.rank <= 3 ? BrandColors.amber : null,
                  ),
                ),
                Text(
                  e.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TierBadgeEmblem(tierSlug: e.tierSlug, role: 'passenger', size: 26),
                    const SizedBox(width: 8),
                    Text(e.tierSlug.toUpperCase(), style: AppTheme.monoStyle(fontSize: 11.5)),
                  ],
                ),
                Text('${e.verifiedRides}', style: AppTheme.monoStyle(fontSize: 12.5)),
                Text(
                  e.metricLabel,
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    color: BrandColors.emerald,
                  ),
                ),
              ],
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Hall of Fame · Historical Monthly Winners',
          subtitle: 'Click any award row to view winner summary and bonus awarded',
          icon: Icons.military_tech_rounded,
          countLabel: '${ov.monthlyAwards.length} awards',
          onRowTap: (idx) {
            if (idx < ov.monthlyAwards.length) {
              _openMonthlyAwardModal(ov.monthlyAwards[idx]);
            }
          },
          emptyTitle: 'No monthly awards finalized yet',
          emptySubtitle: 'Click "Finalize Month Awards" above to publish winners for the current month.',
          columns: const [
            'Month',
            'Award Title',
            'Winner',
            'Performance Summary',
            'Bonus Awarded',
          ],
          rows: [
            for (final a in ov.monthlyAwards)
              [
                Text(a.monthKey, style: AppTheme.monoStyle(fontSize: 12.5)),
                AdminPillBadge(
                  label: a.awardType == 'rider_of_the_month'
                      ? 'Rider of the Month'
                      : 'Passenger of the Month',
                  color: BrandColors.amber,
                  icon: Icons.emoji_events_rounded,
                ),
                Text(
                  a.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    a.summary,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Text(
                  '+${a.bonusPoints} pts',
                  style: AppTheme.monoStyle(
                    fontSize: 12.5,
                    color: BrandColors.emerald,
                  ),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildAccountsAndFraud(AdminGamificationOverview ov) {
    final allAccounts = [...ov.riderAccounts, ...ov.passengerAccounts];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminDataTableCard(
          title: 'Suspicious Reward Activity Queue',
          subtitle: 'Click any flagged row to inspect details and Approve or Revoke points',
          icon: Icons.gpp_maybe_rounded,
          countLabel: '${ov.suspiciousTransactions.length} flagged',
          onRowTap: (idx) {
            if (idx < ov.suspiciousTransactions.length) {
              _openSuspiciousTxModal(ov.suspiciousTransactions[idx]);
            }
          },
          emptyTitle: 'No suspicious reward activity',
          emptySubtitle: 'All completed trips and reward issuances passed anti-fraud checks.',
          columns: const [
            'Timestamp',
            'User ID',
            'Description',
            'Points',
            'Status',
            'Action',
          ],
          rows: [
            for (final tx in ov.suspiciousTransactions)
              [
                Text(
                  formatAdminTimestamp(tx.createdAt),
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
                Text(tx.userId, style: AppTheme.monoStyle(fontSize: 11.5)),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: Text(
                    tx.description,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                Text(
                  '+${tx.pointsDelta} pts',
                  style: AppTheme.monoStyle(fontSize: 12.5, color: BrandColors.rose),
                ),
                AdminPillBadge(
                  label: tx.reviewed ? 'Reviewed' : 'Needs Review',
                  color: tx.reviewed ? BrandColors.emerald : BrandColors.rose,
                ),
                if (tx.reviewed)
                  Text('Done', style: Theme.of(context).textTheme.bodySmall)
                else
                  Wrap(
                    spacing: 6,
                    children: [
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          await widget.api.adminReviewSuspiciousReward(
                            tx.id,
                            action: 'approve',
                          );
                          await widget.onRefresh();
                          widget.onSnack('Transaction approved.');
                        },
                        child: const Text('Approve'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: BrandColors.rose,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          await widget.api.adminReviewSuspiciousReward(
                            tx.id,
                            action: 'revoke',
                          );
                          await widget.onRefresh();
                          widget.onSnack('Suspicious points revoked.');
                        },
                        child: const Text('Revoke'),
                      ),
                    ],
                  ),
              ],
          ],
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Member Reward Balances',
          subtitle: 'Click any member row to inspect full points wallet, tier, and streak info',
          icon: Icons.account_balance_wallet_rounded,
          countLabel: '${allAccounts.length} members',
          onRowTap: (idx) {
            if (idx < allAccounts.length) {
              _openRewardAccountModal(allAccounts[idx]);
            }
          },
          columns: const [
            'Member',
            'Role',
            'Tier',
            'Available Points',
            'Lifetime Points',
            'Streak',
          ],
          rows: [
            for (final a in allAccounts)
              [
                Text(
                  a.fullName ?? a.userId,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                AdminPillBadge(
                  label: a.role,
                  color: a.role == 'rider'
                      ? BrandColors.primary
                      : BrandColors.sky,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TierBadgeEmblem(
                      tierSlug: a.currentTierSlug,
                      role: a.role,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      a.currentTierSlug.toUpperCase(),
                      style: AppTheme.monoStyle(
                        fontSize: 11.5,
                        color: tierVisualStyle(a.currentTierSlug).accent,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${a.availablePoints} pts',
                  style: AppTheme.monoStyle(
                    fontSize: 12.5,
                    color: BrandColors.primary,
                  ),
                ),
                Text(
                  '${a.lifetimePoints} pts',
                  style: AppTheme.monoStyle(fontSize: 12.5),
                ),
                Text('${a.currentStreak}d', style: AppTheme.monoStyle(fontSize: 12.5)),
              ],
          ],
        ),
      ],
    );
  }

  void _openTierModal(MembershipTier t) {
    showAdminRecordModal(
      context,
      title: t.name,
      subtitle: '${t.role.toUpperCase()} Membership Tier · ${t.slug.toUpperCase()}',
      statusBadge: t.slug,
      statusColor: tierVisualStyle(t.slug).accent,
      icon: Icons.workspace_premium_rounded,
      accentColor: tierVisualStyle(t.slug).accent,
      fields: [
        AdminDetailField(label: 'Minimum Points', value: '${t.minPoints} pts', monospace: true),
        AdminDetailField(label: 'Minimum Rides', value: '${t.minRides} rides', monospace: true),
        AdminDetailField(
          label: 'Points Multiplier',
          value: '${t.pointsMultiplier}x',
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(label: 'Target Role', value: t.role.toUpperCase()),
        AdminDetailField(
          label: 'Tier Benefits & Perks',
          value: t.benefits.isEmpty ? 'Standard perks' : t.benefits.join(' • '),
          fullWidth: true,
        ),
      ],
      actions: [
        AdminModalAction(
          label: 'Edit Tier Rules',
          icon: Icons.edit_rounded,
          tone: AdminModalActionTone.primary,
          onPressed: () async {
            await _openEditTierDialog(t);
          },
        ),
      ],
    );
  }

  void _openVoucherModal(RewardVoucher v) {
    showAdminRecordModal(
      context,
      title: v.title,
      subtitle: 'Voucher ${v.id} · ${v.role.toUpperCase()}',
      statusBadge: v.active ? 'Active' : 'Paused',
      statusColor: v.active ? BrandColors.emerald : Colors.grey,
      icon: Icons.confirmation_number_rounded,
      accentColor: BrandColors.primary,
      fields: [
        AdminDetailField(label: 'Points Cost', value: '${v.pointsCost} pts', monospace: true),
        AdminDetailField(
          label: 'Discount Value',
          value: '₱${v.discountPhp.toStringAsFixed(0)}',
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(label: 'Minimum Tier', value: v.minTierSlug.toUpperCase()),
        AdminDetailField(label: 'Remaining Stock', value: '${v.stock}', monospace: true),
        AdminDetailField(label: 'Description', value: v.description, fullWidth: true),
      ],
      actions: [
        AdminModalAction(
          label: v.active ? 'Pause Voucher' : 'Activate Voucher',
          icon: v.active ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
          tone: v.active ? AdminModalActionTone.warning : AdminModalActionTone.success,
          onPressed: () async {
            await widget.api.adminUpdateVoucher(v.id, {'active': !v.active});
            await widget.onRefresh();
            widget.onSnack(
              'Voucher "${v.title}" ${v.active ? 'paused' : 'activated'}.',
            );
          },
        ),
      ],
    );
  }

  void _openChallengeModal(GamificationChallenge c) {
    showAdminRecordModal(
      context,
      title: c.title,
      subtitle: '${c.cadence.toUpperCase()} Challenge · ${c.role.toUpperCase()}',
      statusBadge: c.active ? 'Active' : 'Paused',
      statusColor: c.active ? BrandColors.emerald : Colors.grey,
      icon: Icons.flag_rounded,
      accentColor: BrandColors.violet,
      fields: [
        AdminDetailField(label: 'Cadence', value: c.cadence.toUpperCase()),
        AdminDetailField(label: 'Role', value: c.role.toUpperCase()),
        AdminDetailField(
          label: 'Target Goal',
          value: '${c.targetCount} ${c.metric.replaceAll('_', ' ')}',
        ),
        AdminDetailField(
          label: 'Bonus Reward',
          value: '+${c.bonusPoints} pts',
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(label: 'Description', value: c.description, fullWidth: true),
      ],
      actions: [
        AdminModalAction(
          label: c.active ? 'Pause Challenge' : 'Activate Challenge',
          icon: c.active ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
          tone: c.active ? AdminModalActionTone.warning : AdminModalActionTone.success,
          onPressed: () async {
            await widget.api.adminUpdateChallenge(c.id, {'active': !c.active});
            await widget.onRefresh();
            widget.onSnack(
              'Challenge "${c.title}" ${c.active ? 'paused' : 'activated'}.',
            );
          },
        ),
      ],
    );
  }

  void _openLeaderboardModal(
    LeaderboardEntry e, {
    required String role,
    required String monthKey,
  }) {
    showAdminRecordModal(
      context,
      title: '#${e.rank} · ${e.fullName}',
      subtitle: '${role.toUpperCase()} Leaderboard · $monthKey',
      statusBadge: e.tierSlug,
      statusColor: tierVisualStyle(e.tierSlug).accent,
      icon: Icons.emoji_events_rounded,
      accentColor: BrandColors.amber,
      fields: [
        AdminDetailField(label: 'Rank Position', value: '#${e.rank}', monospace: true),
        AdminDetailField(label: 'User ID', value: e.userId, monospace: true),
        AdminDetailField(label: 'Verified Rides', value: '${e.verifiedRides}', monospace: true),
        AdminDetailField(
          label: 'Rating',
          value: '★ ${e.rating.toStringAsFixed(2)}',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Score / Metric',
          value: e.metricLabel,
          monospace: true,
          valueColor: BrandColors.primary,
          fullWidth: true,
        ),
      ],
    );
  }

  void _openMonthlyAwardModal(MonthlyAward a) {
    showAdminRecordModal(
      context,
      title: a.fullName,
      subtitle:
          '${a.awardType == 'rider_of_the_month' ? 'Rider of the Month' : 'Passenger of the Month'} · ${a.monthKey}',
      statusBadge: a.monthKey,
      statusColor: BrandColors.amber,
      icon: Icons.military_tech_rounded,
      accentColor: BrandColors.amber,
      fields: [
        AdminDetailField(label: 'Month', value: a.monthKey, monospace: true),
        AdminDetailField(
          label: 'Bonus Awarded',
          value: '+${a.bonusPoints} pts',
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(
          label: 'Performance Summary',
          value: a.summary,
          fullWidth: true,
        ),
      ],
    );
  }

  void _openSuspiciousTxModal(RewardTransaction tx) {
    showAdminRecordModal(
      context,
      title: 'Suspicious Reward #${tx.id}',
      subtitle: 'Flagged for Anti-Fraud Verification',
      statusBadge: tx.reviewed ? 'Reviewed' : 'Needs Review',
      statusColor: tx.reviewed ? BrandColors.emerald : BrandColors.rose,
      icon: Icons.gpp_maybe_rounded,
      accentColor: BrandColors.rose,
      fields: [
        AdminDetailField(label: 'User ID', value: tx.userId, monospace: true),
        AdminDetailField(
          label: 'Timestamp',
          value: formatAdminTimestamp(tx.createdAt),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Flagged Points',
          value: '+${tx.pointsDelta} pts',
          monospace: true,
          valueColor: BrandColors.rose,
        ),
        AdminDetailField(label: 'Transaction Type', value: tx.txType.toUpperCase()),
        AdminDetailField(
          label: 'Details',
          value: tx.description,
          fullWidth: true,
        ),
      ],
      actions: [
        if (!tx.reviewed) ...[
          AdminModalAction(
            label: 'Approve Transaction',
            icon: Icons.check_circle_outline_rounded,
            tone: AdminModalActionTone.success,
            onPressed: () async {
              await widget.api.adminReviewSuspiciousReward(
                tx.id,
                action: 'approve',
              );
              await widget.onRefresh();
              widget.onSnack('Transaction approved.');
            },
          ),
          AdminModalAction(
            label: 'Revoke Points',
            icon: Icons.remove_circle_outline_rounded,
            tone: AdminModalActionTone.danger,
            confirmTitle: 'Revoke +${tx.pointsDelta} pts?',
            confirmMessage:
                'This deducts the flagged points from user ${tx.userId} and records the fraud action.',
            onPressed: () async {
              await widget.api.adminReviewSuspiciousReward(
                tx.id,
                action: 'revoke',
              );
              await widget.onRefresh();
              widget.onSnack('Suspicious points revoked.');
            },
          ),
        ],
      ],
    );
  }

  void _openRewardAccountModal(RewardAccount a) {
    showAdminRecordModal(
      context,
      title: a.fullName ?? a.userId,
      subtitle: '${a.role.toUpperCase()} Rewards Wallet · ${a.userId}',
      statusBadge: a.currentTierSlug,
      statusColor: tierVisualStyle(a.currentTierSlug).accent,
      icon: Icons.account_balance_wallet_rounded,
      accentColor: tierVisualStyle(a.currentTierSlug).accent,
      fields: [
        AdminDetailField(
          label: 'Available Points',
          value: '${a.availablePoints} pts',
          monospace: true,
          valueColor: BrandColors.primary,
        ),
        AdminDetailField(
          label: 'Lifetime Points',
          value: '${a.lifetimePoints} pts',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Redeemed Points',
          value: '${a.redeemedPoints} pts',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Current Streak',
          value: '${a.currentStreak} day(s)',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Membership Tier',
          value: a.currentTierSlug.toUpperCase(),
        ),
        AdminDetailField(
          label: 'Referral Code',
          value: a.referralCode,
          monospace: true,
        ),
      ],
    );
  }
}

class _NumField extends StatelessWidget {
  const _NumField({required this.ctrl, required this.label});
  final TextEditingController ctrl;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}

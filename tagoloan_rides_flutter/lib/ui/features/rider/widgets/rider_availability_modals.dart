import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/motion_transitions.dart';

/// Mandatory Pre-Availability Commitment & Rules Modal.
/// Shown EVERY time a rider decides to switch Availability ON so they are
/// clearly reminded before confirming:
///  1. No rejection option once Available (selecting you commits the ride/order).
///  2. Stay ready & responsive with live GPS.
///  3. Automatic 1-minute rest cooldown after serving each customer (early override allowed if rider insists).
Future<bool> showRiderAvailabilityRulesModal(BuildContext context) async {
  bool acknowledged = false;
  final confirmed = await showModernCrudModal<bool>(
    context,
    title: 'Availability Commitment & Rules',
    subtitle: 'Please review and confirm before turning Available',
    icon: LucideIcons.shieldCheck,
    accentColor: BrandColors.emerald,
    primaryLabel: 'Confirm & Go Available',
    primaryIcon: LucideIcons.checkCircle2,
    primaryColor: BrandColors.emerald,
    cancelLabel: 'Stay Offline',
    maxWidth: 480,
    validate: () => acknowledged,
    onPrimary: (_) async => true,
    bodyBuilder: (ctx, setModalState) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final surface = isDark
          ? Colors.white.withValues(alpha: 0.05)
          : const Color(0xFFF8FAFC);

      Widget ruleItem({
        required IconData icon,
        required Color color,
        required String title,
        required String body,
      }) {
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.38,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ruleItem(
            icon: LucideIcons.ban,
            color: BrandColors.rose,
            title: 'No Rejection While Available',
            body:
                'Once you confirm Available, there is NO Decline or Reject option when a passenger or customer selects you. Only turn Available when ready to serve.',
          ),
          ruleItem(
            icon: LucideIcons.timer,
            color: BrandColors.amber,
            title: 'Automatic 1-Minute Post-Service Break',
            body:
                'After completing a ride or delivery, the system automatically gives you a 1-minute cooldown break (Offline). If you insist on going Available earlier, the system will comply.',
          ),
          ruleItem(
            icon: LucideIcons.navigation,
            color: BrandColors.primary,
            title: 'Stay Responsive & Keep GPS Updated',
            body:
                'Keep your current barangay/GPS accurate and communicate respectfully via in-app Messenger.',
          ),
          const SizedBox(height: 4),
          CheckboxListTile(
            value: acknowledged,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: BrandColors.emerald,
            onChanged: (v) => setModalState(() => acknowledged = v == true),
            title: const Text(
              'I understand these Availability Rules (no rejecting customer selections while Available).',
              style: TextStyle(fontSize: 12.2, fontWeight: FontWeight.w700),
            ),
          ),
          if (!acknowledged)
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Text(
                'Tick the confirmation box above to proceed.',
                style: TextStyle(
                  fontSize: 11,
                  color: BrandColors.amber,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      );
    },
  );
  return confirmed == true;
}

/// Shown when a rider tries to turn Available while their automatic 1-minute
/// post-service break is still counting down. If the rider insists, the system complies.
Future<bool> showRiderCooldownOverrideModal(
  BuildContext context, {
  required int remainingSeconds,
}) async {
  final confirmed = await showModernConfirmModal(
    context,
    title: '1-Minute Post-Service Break Active',
    message:
        'You still have ${remainingSeconds}s left on your automatic 1-minute rest break after serving your customer.\n\nIf you insist on turning Available right now, the system will comply immediately (with Availability Rules active).',
    confirmLabel: 'Yes, I Insist · Go Available',
    cancelLabel: 'Continue Break',
    isDanger: false,
    icon: LucideIcons.timerReset,
  );
  return confirmed;
}

/// Animated live 1-minute cooldown banner rendered cleanly inside the Rider Cockpit.
class RiderCooldownBreakBanner extends StatelessWidget {
  const RiderCooldownBreakBanner({
    super.key,
    required this.remainingSeconds,
    required this.busy,
    required this.onInsistGoOnline,
  });

  final int remainingSeconds;
  final bool busy;
  final VoidCallback onInsistGoOnline;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF451A03), Color(0xFF78350F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BrandColors.amber.withValues(alpha: 0.55)),
      ),
      child: Row(
        children: [
          SystematicCooldownRing(
            remainingSeconds: remainingSeconds,
            totalSeconds: 60,
            size: 52,
            accentColor: BrandColors.amber,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '1-Minute Post-Service Break',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Rest safely for ${remainingSeconds}s after serving your customer, or tap below if you insist on going Available now.',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                SystematicPressScale(
                  enabled: !busy,
                  onTap: busy ? null : onInsistGoOnline,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: BrandColors.amber,
                      foregroundColor: Colors.black,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: busy ? null : onInsistGoOnline,
                    icon: const Icon(LucideIcons.zap, size: 14),
                    label: const Text(
                      'Insist · Go Available Now',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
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

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';
import 'modern_ux_kit.dart';

/// Safe Hands-On Practice Mode Sandbox (Section 7):
/// Uses 100% clearly labeled demonstration data — NEVER creates real bookings,
/// NEVER notifies real riders/customers, NEVER charges wallets, and NEVER alters
/// real rider availability.
Future<bool> showOnboardingPracticeMode(
  BuildContext context, {
  required String role, // 'passenger' | 'rider'
}) async {
  final done = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Practice Mode Sandbox',
    barrierColor: Colors.black.withValues(alpha: 0.60),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => _PracticeSandboxDialog(role: role),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
  return done == true;
}

class _PracticeSandboxDialog extends StatefulWidget {
  const _PracticeSandboxDialog({required this.role});

  final String role;

  @override
  State<_PracticeSandboxDialog> createState() => _PracticeSandboxDialogState();
}

class _PracticeSandboxDialogState extends State<_PracticeSandboxDialog> {
  int _step = 0; // 0..4 (5 hands-on steps)

  // Passenger practice state (100% local in-memory demo)
  String _selectedService = 'pabili';
  bool _demoAnonymous = false;
  final _demoTitleCtrl = TextEditingController(
    text: '[DEMO] Pasa-Buy 2x Chickenjoy from Poblacion',
  );
  final _demoPickupCtrl = TextEditingController(
    text: 'Tagoloan Public Market, Brgy. Poblacion',
  );
  final _demoDestCtrl = TextEditingController(
    text: 'Zone 3, Brgy. Baluarte',
  );
  int _chosenDemoRider = 0;
  final _demoChatCtrl = TextEditingController(
    text: 'Hi! Please confirm if Spicy is available.',
  );
  bool _demoChatSent = false;

  // Rider practice state (100% local in-memory demo)
  String _demoRiderBrgy = 'Poblacion';
  final _demoRiderLandmarkCtrl = TextEditingController(
    text: 'Near Tagoloan Municipal Plaza',
  );
  final _demoRiderNoteCtrl = TextEditingController(
    text: 'Available now, 3 mins from Poblacion store!',
  );
  String _demoTxStatus = 'booked';

  @override
  void dispose() {
    _demoTitleCtrl.dispose();
    _demoPickupCtrl.dispose();
    _demoDestCtrl.dispose();
    _demoChatCtrl.dispose();
    _demoRiderLandmarkCtrl.dispose();
    _demoRiderNoteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 380;
    final isRider = widget.role == 'rider';
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    final accent = isRider ? BrandColors.emerald : BrandColors.primary;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 18,
          vertical: compact ? 12 : 20,
        ),
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 540,
                maxHeight: (screen.height * 0.90).clamp(420.0, 740.0),
              ),
              child: ConfettiBurstOverlay(
                autoPlay: _step == 4,
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? BrandColors.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: borderColor),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Mandatory Demo Sandbox Safety Banner
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        color: BrandColors.amber.withValues(alpha: 0.20),
                        child: const Row(
                          children: [
                            Icon(
                              LucideIcons.flaskConical,
                              size: 15,
                              color: BrandColors.amber,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'PRACTICE MODE · DEMO ONLY — Creates ZERO real bookings, notifications, or charges.',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 10, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isRider
                                        ? 'Rider Hands-On Practice (${_step + 1}/5)'
                                        : 'Passenger Hands-On Practice (${_step + 1}/5)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.displayStyle(
                                      fontSize: compact ? 15.5 : 17,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  LinearProgressIndicator(
                                    value: (_step + 1) / 5,
                                    minHeight: 5,
                                    borderRadius: BorderRadius.circular(999),
                                    color: accent,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close Practice Mode',
                              onPressed: () => Navigator.of(context).pop(false),
                              icon: const Icon(LucideIcons.x, size: 18),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: borderColor),
                      // Step Body
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(compact ? 14 : 18),
                          child: isRider
                              ? _buildRiderPracticeStep(isDark)
                              : _buildPassengerPracticeStep(isDark),
                        ),
                      ),
                      // Footer Controls
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? BrandColors.darkElevated
                              : const Color(0xFFF8FAFC),
                          border: Border(top: BorderSide(color: borderColor)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: _step > 0
                                  ? OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                      ),
                                      onPressed: () =>
                                          setState(() => _step -= 1),
                                      child: const Text(
                                        'Back',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  : TextButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(false),
                                      child: const Text(
                                        'Exit',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                ),
                                onPressed: () {
                                  if (_step < 4) {
                                    setState(() => _step += 1);
                                  } else {
                                    Navigator.of(context).pop(true);
                                  }
                                },
                                icon: Icon(
                                  _step == 4
                                      ? LucideIcons.circleCheck
                                      : LucideIcons.arrowRight,
                                  size: 16,
                                ),
                                label: Text(
                                  _step == 4
                                      ? 'Finish Practice'
                                      : 'Continue Practice',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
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
      ),
    );
  }

  Widget _buildPassengerPracticeStep(bool isDark) {
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '1. Select a Sample Service',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tap any supported Tagoloan Rush service to practice creating a request:',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final svc in const [
                  ('pasakay', 'Pasakay (Ride)', LucideIcons.bike),
                  ('pasugo', 'Pasugo (Deliver)', LucideIcons.package),
                  ('pabili', 'Pasa-Buy (Buy)', LucideIcons.shoppingBag),
                  ('pickup', 'Pick-Up (Collect)', LucideIcons.truck),
                ])
                  ChoiceChip(
                    avatar: Icon(svc.$3, size: 15),
                    label: Text(svc.$2),
                    selected: _selectedService == svc.$1,
                    onSelected: (_) =>
                        setState(() => _selectedService = svc.$1),
                  ),
              ],
            ),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '2. Complete Sample Request Form (${_selectedService.toUpperCase()})',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _demoTitleCtrl,
              decoration: const InputDecoration(labelText: 'Sample Title'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _demoPickupCtrl,
              decoration: const InputDecoration(labelText: 'Pickup / Store'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _demoDestCtrl,
              decoration: const InputDecoration(labelText: 'Destination'),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              dense: true,
              value: _demoAnonymous,
              onChanged: (v) => setState(() => _demoAnonymous = v),
              title: const Text('Try Anonymous Posting (Demo)'),
              subtitle: const Text(
                'Hides your identity publicly until you pick a rider.',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
          ],
        );
      case 2:
        const demoRiders = [
          (
            'Demo Rider Juan (Verified)',
            'Brgy. Poblacion · Near Municipal Hall',
            '3 mins away',
          ),
          (
            'Demo Rider Mark (Verified)',
            'Brgy. Santa Cruz · Highway Crossing',
            '7 mins away',
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '3. Review Sample Rider Responses',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 6),
            const Text(
              'Notice that multiple verified riders replied with their barangay — YOU pick who suits your location best!',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < demoRiders.length; i++)
              Card(
                color: _chosenDemoRider == i
                    ? BrandColors.emerald.withValues(alpha: 0.12)
                    : null,
                child: ListTile(
                  leading: Icon(
                    LucideIcons.shieldCheck,
                    color: _chosenDemoRider == i
                        ? BrandColors.emerald
                        : BrandColors.primary,
                  ),
                  title: Text(
                    demoRiders[i].$1,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  subtitle: Text(
                    '${demoRiders[i].$2} · ${demoRiders[i].$3}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: _chosenDemoRider == i
                      ? const Icon(
                          LucideIcons.circleCheck,
                          color: BrandColors.emerald,
                        )
                      : OutlinedButton(
                          onPressed: () =>
                              setState(() => _chosenDemoRider = i),
                          child: const Text('Select'),
                        ),
                ),
              ),
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '4. Practice Private Chat with Selected Rider',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 6),
            Text(
              _demoAnonymous
                  ? 'Because you enabled Anonymous Mode, YOU initiate private chat with your chosen rider first.'
                  : 'Clarify item details or landmark instructions safely inside in-app Messenger.',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _demoChatCtrl,
              decoration: const InputDecoration(
                labelText: 'Sample Message (Demo Only)',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => setState(() => _demoChatSent = true),
              icon: const Icon(LucideIcons.send, size: 15),
              label: const Text('Send Demo Message'),
            ),
            if (_demoChatSent) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: BrandColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Demo Rider replied: "Copy! Spicy Chickenjoy is available here in Poblacion. Ready once you tap BOOKED!"',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white : BrandColors.navy,
                  ),
                ),
              ),
            ],
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BrandColors.emerald.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: BrandColors.emerald),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        LucideIcons.badgeCheck,
                        color: BrandColors.emerald,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'DEMO BOOKED CONFIRMATION',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: BrandColors.emerald,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Request: ${_demoTitleCtrl.text}'),
                  Text(
                    'Chosen Rider: ${_chosenDemoRider == 0 ? 'Demo Rider Juan' : 'Demo Rider Mark'}',
                  ),
                  Text('Route: ${_demoPickupCtrl.text} → ${_demoDestCtrl.text}'),
                  const SizedBox(height: 6),
                  const Text(
                    'Awesome! That is the exact real Tagoloan Rush flow — zero real bookings were created during this practice.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        );
    }
  }

  Widget _buildRiderPracticeStep(bool isDark) {
    switch (_step) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '1. Inspect a Sample Customer Request',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: BrandColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: BrandColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '[DEMO] PASA-BUY · ANONYMOUS CUSTOMER',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: BrandColors.violet,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Buy Paracetamol & Water from Rose Pharmacy Poblacion',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Pickup: Brgy. Poblacion → Drop-off: Brgy. Baluarte\nCustomer Name: Anonymous Customer (hidden until selected)',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '2. Practice Submitting Your Current Location',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 6),
            const Text(
              'Report your current Barangay & Landmark honestly (remember: temporary waiting spots are NOT official terminals).',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _demoRiderBrgy,
              decoration: const InputDecoration(labelText: 'Current Barangay'),
              items: const ['Poblacion', 'Baluarte', 'Santa Cruz', 'Casinglot']
                  .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _demoRiderBrgy = v);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _demoRiderLandmarkCtrl,
              decoration: const InputDecoration(labelText: 'Nearby Landmark'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _demoRiderNoteCtrl,
              decoration: const InputDecoration(labelText: 'Short ETA / Note'),
            ),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '3. Customer Reviews & Selects You!',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: BrandColors.emerald.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: BrandColors.emerald),
              ),
              child: Text(
                'Demo Notification: The Anonymous Customer reviewed your location (Brgy. $_demoRiderBrgy · ${_demoRiderLandmarkCtrl.text}), messaged you privately, and chose YOU for this Pasa-Buy request!',
                style: const TextStyle(fontSize: 12.5, height: 1.4),
              ),
            ),
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '4. Official BOOKED Lock & Details Unlocked',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 8),
            const Text(
              'Once BOOKED is confirmed, the request is locked exclusively to your rider account so no other rider can claim it, and the delivery contact details unlock strictly for you.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
          ],
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '5. Practice Transaction Status Updates',
              style: AppTheme.displayStyle(fontSize: 15.5),
            ),
            const SizedBox(height: 8),
            Text(
              'Current Demo Status: ${_demoTxStatus.toUpperCase()}',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: BrandColors.emerald,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => setState(() => _demoTxStatus = 'in_progress'),
                  child: const Text('Start Transaction'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.emerald,
                  ),
                  onPressed: () => setState(() => _demoTxStatus = 'completed'),
                  child: const Text('Mark Completed'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Practice complete! Your real Rider availability and bookings remain completely untouched.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        );
    }
  }
}

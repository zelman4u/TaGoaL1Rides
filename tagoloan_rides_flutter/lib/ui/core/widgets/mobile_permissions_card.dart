import 'package:flutter/material.dart';

import '../../../data/models/models.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/mobile_device_service.dart';
import '../../../data/services/server_config.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Account Email Verification & Two-Factor Email OTP Security card for Profile tabs.
class AccountEmailSecurityCard extends StatefulWidget {
  const AccountEmailSecurityCard({
    super.key,
    required this.api,
    required this.session,
    required this.onSessionUpdate,
    required this.onSnack,
  });

  final ApiClient api;
  final AuthSession session;
  final ValueChanged<AuthSession> onSessionUpdate;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<AccountEmailSecurityCard> createState() =>
      _AccountEmailSecurityCardState();
}

class _AccountEmailSecurityCardState extends State<AccountEmailSecurityCard> {
  bool _saving = false;

  Future<void> _toggle2fa(bool enabled) async {
    setState(() => _saving = true);
    try {
      final updated = await widget.api.updateSecuritySettings(
        twoFactorEnabled: enabled,
      );
      widget.onSessionUpdate(updated);
      widget.onSnack(
        enabled
            ? 'Email 2FA enabled! Next login will verify via separate Email OTP screen.'
            : 'Email 2FA disabled.',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.session.user;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: BrandColors.emerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.mark_email_read_rounded,
                  color: BrandColors.emerald,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Email & OTP Account Security',
                      style: AppTheme.displayStyle(fontSize: 15),
                    ),
                    Text(
                      user.email,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color:
                      (user.emailVerified
                              ? BrandColors.emerald
                              : BrandColors.amber)
                          .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  user.emailVerified ? 'EMAIL VERIFIED' : 'UNVERIFIED',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: user.emailVerified
                        ? BrandColors.emerald
                        : BrandColors.amber,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Require Email OTP on Every Sign-In (2FA)',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'Opens a separate 6-digit email verification screen after your password passes.',
              style: TextStyle(fontSize: 11),
            ),
            value: user.twoFactorEnabled,
            onChanged: _saving ? null : _toggle2fa,
          ),
        ],
      ),
    );
  }
}

/// Displays the live status of Mobile OS permissions (Notifications, Always-On Location,
/// Gallery/Camera, and Always-On Background Updates) inside Passenger & Rider Profile tabs.
class MobilePermissionsCard extends StatefulWidget {
  const MobilePermissionsCard({
    super.key,
    required this.onSnack,
  });

  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<MobilePermissionsCard> createState() => _MobilePermissionsCardState();
}

class _MobilePermissionsCardState extends State<MobilePermissionsCard> {
  MobilePermissionSnapshot _snapshot = MobilePermissionSnapshot.desktopFallback;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final snap = await MobileDeviceService.instance.checkPermissions();
    if (mounted) setState(() => _snapshot = snap);
  }

  Future<void> _enableAll() async {
    setState(() => _busy = true);
    try {
      final snap = await MobileDeviceService.instance
          .requestAllMobilePermissions();
      if (!mounted) return;
      setState(() => _snapshot = snap);
      widget.onSnack(
        snap.allCoreGranted
            ? 'All mobile permissions & Always-On background updates are active!'
            : 'Permissions updated! For Always-On location or battery settings, tap App Settings.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBackgroundSync(bool enabled) async {
    setState(() => _busy = true);
    try {
      await ServerConfig.saveBackgroundSyncEnabled(enabled);
      if (enabled) {
        await MobileDeviceService.instance.startBackgroundUpdates();
      } else {
        await MobileDeviceService.instance.stopBackgroundUpdates();
      }
      await _refresh();
      widget.onSnack(
        enabled
            ? 'Always-On background updates enabled (active even when closed).'
            : 'Background updates paused.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: BrandColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.phonelink_setup_rounded,
                  color: BrandColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mobile Permissions & Always-On Sync',
                      style: AppTheme.displayStyle(fontSize: 15),
                    ),
                    Text(
                      snap.supported
                          ? 'Notifications, Live Location, Gallery & Background Updates'
                          : 'Mobile OS permissions activate automatically when installed on Android / iOS.',
                      style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _permRow(
            Icons.notifications_active_rounded,
            'Notifications (All-Time Alerts)',
            snap.notifications,
          ),
          _permRow(
            Icons.my_location_rounded,
            'Share Location (Foreground GPS)',
            snap.locationWhenInUse,
          ),
          _permRow(
            Icons.share_location_rounded,
            'Always-On Background Location',
            snap.locationAlways,
          ),
          _permRow(
            Icons.photo_library_rounded,
            'Gallery & Camera Photo Access',
            snap.gallery && snap.camera,
          ),
          _permRow(
            Icons.sync_rounded,
            'Background Updates (Even When Closed)',
            snap.backgroundServiceRunning || snap.backgroundSyncEnabled,
          ),
          if (snap.supported) ...[
            const Divider(height: 18),
            SwitchListTile.adaptive(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Keep receiving updates & sharing GPS when closed',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Runs a low-power foreground sync service & auto-restarts on reboot.',
                style: TextStyle(fontSize: 11),
              ),
              value: snap.backgroundSyncEnabled,
              onChanged: _busy ? null : _toggleBackgroundSync,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _enableAll,
                  icon: _busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_user_rounded, size: 16),
                  label: const Text('Allow All Permissions'),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      MobileDeviceService.instance.openSystemAppSettings(),
                  icon: const Icon(Icons.settings_rounded, size: 16),
                  label: const Text('OS App Settings'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _permRow(IconData icon, String label, bool granted) {
    final color = granted ? BrandColors.emerald : BrandColors.amber;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              granted ? 'ALLOWED' : 'REQUIRED',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// First-run mobile permission prompt dialog so installed Android/iOS users can
/// enable Notifications, Always Location, Gallery/Camera, and Background Sync in one tap.
Future<void> showMobilePermissionsOnboardingDialog(BuildContext context) async {
  if (!MobileDeviceService.instance.isMobileNative) return;
  final alreadyShown = await ServerConfig.loadPermissionPromptShown();
  if (alreadyShown) return;

  final snap = await MobileDeviceService.instance.checkPermissions();
  if (snap.allCoreGranted) {
    await ServerConfig.markPermissionPromptShown();
    await MobileDeviceService.instance.startBackgroundUpdates();
    return;
  }
  if (!context.mounted) return;

  await ServerConfig.markPermissionPromptShown();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.phonelink_ring_rounded, color: BrandColors.primary),
          SizedBox(width: 10),
          Expanded(child: Text('Enable Always-On Mobile Permissions')),
        ],
      ),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'To keep Tagoloan Ride working smoothly even when minimized or closed, please allow:',
              style: TextStyle(fontSize: 13),
            ),
            SizedBox(height: 12),
            Text('• Notifications — Instant ride, Pa-Sugo, and reward alerts'),
            SizedBox(height: 6),
            Text(
              '• Location (Always) — Nearest rider discovery & live GPS sharing',
            ),
            SizedBox(height: 6),
            Text(
              '• Gallery & Camera — Clear profile photos, Valid IDs, and store receipts',
            ),
            SizedBox(height: 6),
            Text(
              '• Background Updates — Continues syncing live alerts even when closed',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Later'),
        ),
        FilledButton.icon(
          onPressed: () async {
            final nav = Navigator.of(ctx);
            await MobileDeviceService.instance.requestAllMobilePermissions();
            nav.pop();
          },
          icon: const Icon(Icons.check_circle_rounded, size: 17),
          label: const Text('Allow All'),
        ),
      ],
    ),
  );
}

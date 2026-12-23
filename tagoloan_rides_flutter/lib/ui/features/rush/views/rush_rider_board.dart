import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/models/rush_models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ui.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../messenger/views/messenger_chat_screen.dart';

/// Rider Tagoloan Rush Community Board:
/// - Separates Fixed Admin-Managed Terminal Assignment from Dynamic Reported Location
/// - Displays Official Verified Rider Logo status
/// - Lets verified riders respond to Open requests with their current Barangay & Landmark (no auto-assign)
/// - Respects Anonymous Customer Privacy until selected by customer
/// - Advances Confirmed (BOOKED) transactions through In Progress -> Completed
class RushRiderBoard extends StatefulWidget {
  const RushRiderBoard({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    required this.isLockedPendingApproval,
    required this.onSnack,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final bool isLockedPendingApproval;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<RushRiderBoard> createState() => _RushRiderBoardState();
}

class _RushRiderBoardState extends State<RushRiderBoard> {
  bool _loading = true;
  bool _busy = false;
  RushDirectoryResponse? _directory;
  List<RushServiceRequest> _requests = const [];
  String _filter = 'open'; // open | responded | booked | history
  String _reportedBarangay = 'Poblacion';
  String _reportedLandmark = 'Near Municipal Hall';
  String _locationUpdatedAt = '';
  StreamSubscription<WsEvent>? _wsSub;

  @override
  void initState() {
    super.initState();
    _refresh();
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type.startsWith('rush:') || ev.type == 'config:updated') {
        _refresh(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.getRushDirectory(),
        widget.api.getRiderRushRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _directory = results[0] as RushDirectoryResponse;
        _requests = results[1] as List<RushServiceRequest>;
      });
    } catch (_) {
      // Quietly handle offline/test states
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<String> get _barangayNames {
    final list = _directory?.barangays.map((b) => b.name).toList() ?? const [];
    if (list.isNotEmpty) return list;
    return const [
      'Baluarte',
      'Casinglot',
      'Gracia',
      'Mohon',
      'Natumolan',
      'Poblacion',
      'Rosario',
      'Santa Ana',
      'Santa Cruz',
      'Sugbongcogon',
    ];
  }

  Future<void> _openUpdateLocationModal() async {
    String selectedBrgy = _barangayNames.contains(_reportedBarangay)
        ? _reportedBarangay
        : _barangayNames.first;
    final landmarkCtrl = TextEditingController(text: _reportedLandmark);
    await showModernCrudModal<void>(
      context,
      title: 'Update Current Rider Location',
      subtitle:
          'Public customer responses show your Barangay & Landmark (not raw GPS)',
      icon: LucideIcons.mapPin,
      accentColor: BrandColors.primary,
      primaryLabel: 'Publish Location',
      primaryIcon: LucideIcons.check,
      maxWidth: 460,
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: selectedBrgy,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Current Barangay',
              prefixIcon: Icon(LucideIcons.map, size: 18),
            ),
            items: _barangayNames
                .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                .toList(),
            onChanged: (v) {
              if (v != null) setModalState(() => selectedBrgy = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: landmarkCtrl,
            decoration: const InputDecoration(
              labelText: 'Recognizable Landmark / Street',
              hintText: 'e.g. Beside Public Market Gate, Highway Crossing',
              prefixIcon: Icon(LucideIcons.navigation, size: 18),
            ),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          final res = await widget.api.reportRiderLocation(
            reportedBarangay: selectedBrgy,
            reportedLandmark: landmarkCtrl.text.trim(),
            locationSource: 'manual',
          );
          if (mounted) {
            setState(() {
              _reportedBarangay = selectedBrgy;
              _reportedLandmark = landmarkCtrl.text.trim();
              _locationUpdatedAt = res['updatedAt']?.toString() ?? '';
            });
          }
          widget.onSnack(
            'Current location updated to Brgy. $selectedBrgy (${landmarkCtrl.text.trim()}).',
          );
        } catch (e) {
          widget.onSnack(e.toString(), isError: true);
        }
      },
    );
    landmarkCtrl.dispose();
  }

  Future<void> _openRespondModal(RushServiceRequest req) async {
    if (widget.isLockedPendingApproval) {
      widget.onSnack(
        'Complete Rider Verification in Profile before responding to Tagoloan Rush requests.',
        isError: true,
      );
      return;
    }
    String brgy = _barangayNames.contains(_reportedBarangay)
        ? _reportedBarangay
        : _barangayNames.first;
    final landmarkCtrl = TextEditingController(text: _reportedLandmark);
    final etaCtrl = TextEditingController(text: '5 mins away');
    final msgCtrl = TextEditingController(
      text: 'Available now and ready to assist!',
    );

    await showModernCrudModal<void>(
      context,
      title: 'Respond with Current Location',
      subtitle: '${RushServiceRequest.serviceLabel(req.serviceType)} · ${req.title}',
      icon: LucideIcons.send,
      accentColor: BrandColors.emerald,
      primaryLabel: 'Post Rider Response',
      primaryIcon: LucideIcons.send,
      primaryColor: BrandColors.emerald,
      maxWidth: 480,
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: brgy,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Your Current Barangay'),
            items: _barangayNames
                .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                .toList(),
            onChanged: (v) {
              if (v != null) setModalState(() => brgy = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: landmarkCtrl,
            decoration: const InputDecoration(
              labelText: 'Nearby Landmark / Area',
              prefixIcon: Icon(LucideIcons.mapPin, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: etaCtrl,
            decoration: const InputDecoration(
              labelText: 'Estimated Arrival (Optional)',
              hintText: 'e.g. 5 mins away',
              prefixIcon: Icon(LucideIcons.clock, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: msgCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Short Note to Customer',
            ),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await widget.api.respondToRushRequest(
            req.id,
            reportedBarangay: brgy,
            reportedLandmark: landmarkCtrl.text.trim(),
            etaNote: etaCtrl.text.trim(),
            message: msgCtrl.text.trim(),
          );
          if (mounted) {
            setState(() {
              _reportedBarangay = brgy;
              _reportedLandmark = landmarkCtrl.text.trim();
            });
          }
          await _refresh(silent: true);
          widget.onSnack(
            'Response posted! The customer can now review your location and choose you.',
          );
        } catch (e) {
          widget.onSnack(e.toString(), isError: true);
        }
      },
    );

    landmarkCtrl.dispose();
    etaCtrl.dispose();
    msgCtrl.dispose();
  }

  Future<void> _openChat(RushServiceRequest req, RushRiderResponse myResp) async {
    setState(() => _busy = true);
    try {
      final conv = await widget.api.openRushResponseChat(req.id, myResp.id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MessengerChatScreen(
            api: widget.api,
            wsEvents: widget.wsEvents,
            session: widget.session,
            conversation: conv,
          ),
        ),
      );
      await _refresh(silent: true);
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advanceStatus(RushServiceRequest req, String nextStatus) async {
    setState(() => _busy = true);
    try {
      await widget.api.updateRushRequestStatus(req.id, status: nextStatus);
      await _refresh(silent: true);
      widget.onSnack('Status updated to ${nextStatus.replaceAll('_', ' ').toUpperCase()}.');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myId = widget.session.user.id;
    final filtered = _requests.where((r) {
      final iResponded = r.responses.any((resp) => resp.riderId == myId);
      if (_filter == 'open') return r.status == 'open';
      if (_filter == 'responded') return r.status == 'open' && iResponded;
      if (_filter == 'booked') {
        return r.selectedRiderId == myId &&
            (r.status == 'booked' || r.status == 'in_progress');
      }
      return r.selectedRiderId == myId &&
          (r.status == 'completed' || r.status == 'cancelled');
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Rider Location & Official Status Card (separates Fixed Terminal vs Dynamic Location)
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    widget.isLockedPendingApproval
                        ? LucideIcons.shieldAlert
                        : LucideIcons.shieldCheck,
                    size: 18,
                    color: widget.isLockedPendingApproval
                        ? BrandColors.amber
                        : BrandColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isLockedPendingApproval
                          ? 'Verification Required Before Responding'
                          : 'Verified Tagoloan Rush Rider',
                      style: AppTheme.displayStyle(fontSize: 14.5),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh Requests',
                    onPressed: _loading ? null : _refresh,
                    icon: const Icon(LucideIcons.refreshCw, size: 17),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Current Reported Location: Brgy. $_reportedBarangay · $_reportedLandmark'
                '${_locationUpdatedAt.isNotEmpty ? ' (Updated)' : ''}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _openUpdateLocationModal,
                    icon: const Icon(LucideIcons.mapPin, size: 15),
                    label: const Text(
                      'Update Current Barangay / Landmark',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final tab in const [
              ('open', 'Open Requests'),
              ('responded', 'My Responses'),
              ('booked', 'Confirmed (BOOKED)'),
              ('history', 'Completed / Cancelled'),
            ])
              ChoiceChip(
                label: Text(tab.$2),
                selected: _filter == tab.$1,
                onSelected: (_) => setState(() => _filter = tab.$1),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          GlassCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(
                  LucideIcons.clipboardList,
                  size: 34,
                  color: BrandColors.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  'No requests in this view',
                  style: AppTheme.displayStyle(fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text(
                  'When Tagoloan customers post Pasakay, Pasugo, Pasa-Buy, or Pick-Up requests, they appear here in real time.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          )
        else
          for (final req in filtered) ...[
            _buildRiderRequestCard(req, myId),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildRiderRequestCard(RushServiceRequest req, String myId) {
    final myResp = req.responses.where((r) => r.riderId == myId).firstOrNull;
    final isSelectedMe = req.selectedRiderId == myId;

    return GlassCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusBadge(label: req.status),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: BrandColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  RushServiceRequest.serviceLabel(req.serviceType),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: BrandColors.primary,
                  ),
                ),
              ),
              if (req.isAnonymous)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: BrandColors.violet.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'ANONYMOUS CUSTOMER',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.violet,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(req.title, style: AppTheme.displayStyle(fontSize: 15.5)),
          const SizedBox(height: 4),
          Text(req.description, style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 8),
          Text(
            'Customer: ${req.customerDisplayName}'
            '${req.customerPhone.isNotEmpty ? ' · ${req.customerPhone}' : ''}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Pickup (${req.pickupBarangay}): ${req.pickupLocation}\n'
            'Drop-off (${req.destinationBarangay}): ${req.destinationLocation}',
            style: const TextStyle(fontSize: 12, height: 1.35),
          ),
          if (req.bookedCommentText != null && req.bookedCommentText!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              req.bookedCommentText!,
              style: const TextStyle(
                color: BrandColors.emerald,
                fontWeight: FontWeight.w900,
                fontSize: 12.5,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (req.status == 'open')
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.emerald,
                  ),
                  onPressed: _busy ? null : () => _openRespondModal(req),
                  icon: const Icon(LucideIcons.mapPin, size: 15),
                  label: Text(
                    myResp == null
                        ? 'Respond with Location'
                        : 'Update My Response',
                  ),
                ),
              if (myResp != null &&
                  (!req.isAnonymous || myResp.conversationId != null || isSelectedMe))
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _openChat(req, myResp),
                  icon: const Icon(LucideIcons.messageCircle, size: 15),
                  label: const Text('Private Chat'),
                ),
              if (isSelectedMe && req.status == 'booked')
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _advanceStatus(req, 'in_progress'),
                  icon: const Icon(LucideIcons.play, size: 15),
                  label: const Text('Start Transaction'),
                ),
              if (isSelectedMe &&
                  (req.status == 'booked' || req.status == 'in_progress'))
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.emerald,
                  ),
                  onPressed: _busy
                      ? null
                      : () => _advanceStatus(req, 'completed'),
                  icon: const Icon(LucideIcons.circleCheck, size: 15),
                  label: const Text('Mark Completed'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

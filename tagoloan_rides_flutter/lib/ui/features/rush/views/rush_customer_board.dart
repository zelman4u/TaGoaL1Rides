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

/// Primary Tagoloan Rush Customer-Choice Service Request Board:
/// CREATE REQUEST (Pasakay / Pasugo / Pabili / Pick-Up · Public or Anonymous)
/// -> RECEIVE MULTIPLE VERIFIED RIDER RESPONSES WITH LOCATIONS
/// -> REVIEW PROFILES & CHAT PRIVATELY
/// -> CHOOSE RIDER & CONFIRM ATOMIC "BOOKED" STATUS.
class RushCustomerBoard extends StatefulWidget {
  const RushCustomerBoard({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    required this.onSnack,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<RushCustomerBoard> createState() => _RushCustomerBoardState();
}

class _RushCustomerBoardState extends State<RushCustomerBoard> {
  bool _loading = true;
  bool _busy = false;
  RushDirectoryResponse? _directory;
  List<RushServiceRequest> _requests = const [];
  String _filter = 'all'; // all | open | booked | completed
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
        widget.api.getMyRushRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _directory = results[0] as RushDirectoryResponse;
        _requests = results[1] as List<RushServiceRequest>;
      });
    } catch (_) {
      // Quietly handle transient network errors in offline/test environments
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

  FarePolicyRecord? _policyFor(String serviceType) {
    final list = _directory?.farePolicies ?? const <FarePolicyRecord>[];
    for (final p in list) {
      if (p.serviceType == serviceType) return p;
    }
    return null;
  }

  Future<void> _openCreateRequestModal() async {
    String serviceType = 'pasugo';
    String pickupBrgy = 'Poblacion';
    String destBrgy = 'Baluarte';
    String contactPref = 'in_app_chat';
    bool isAnonymous = false;

    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final pickupCtrl = TextEditingController();
    final destCtrl = TextEditingController();
    final storeCtrl = TextEditingController();
    final itemsCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: 'As soon as possible');
    final notesCtrl = TextEditingController();

    await showModernCrudModal<void>(
      context,
      title: 'Post Tagoloan Rush Request',
      subtitle: 'Multiple verified riders will reply with their locations so you can choose',
      icon: LucideIcons.send,
      accentColor: BrandColors.primary,
      primaryLabel: 'Publish Request',
      primaryIcon: LucideIcons.send,
      maxWidth: 560,
      validate: () {
        if (titleCtrl.text.trim().isEmpty || descCtrl.text.trim().isEmpty) {
          widget.onSnack('Enter a request title and description.', isError: true);
          return false;
        }
        if (pickupCtrl.text.trim().isEmpty || destCtrl.text.trim().isEmpty) {
          widget.onSnack(
            'Enter both pickup/store location and destination/delivery location.',
            isError: true,
          );
          return false;
        }
        return true;
      },
      bodyBuilder: (ctx, setModalState) {
        final pol = _policyFor(serviceType);
        final needsStore = serviceType == 'pabili' || serviceType == 'pasugo';
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Service type selector
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in const [
                  ('pasakay', 'Pasakay', LucideIcons.bike),
                  ('pasugo', 'Pasugo', LucideIcons.package),
                  ('pabili', 'Pasa-Buy', LucideIcons.shoppingBag),
                  ('pickup', 'Pick-Up', LucideIcons.truck),
                ])
                  ChoiceChip(
                    avatar: Icon(entry.$3, size: 15),
                    label: Text(entry.$2),
                    selected: serviceType == entry.$1,
                    onSelected: (_) =>
                        setModalState(() => serviceType = entry.$1),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // Transparent Policy-Gated Pricing Notice (never fabricates official fares)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (pol?.isConfirmed == true
                        ? BrandColors.emerald
                        : BrandColors.amber)
                    .withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (pol?.isConfirmed == true
                          ? BrandColors.emerald
                          : BrandColors.amber)
                      .withValues(alpha: 0.30),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    pol?.isConfirmed == true
                        ? LucideIcons.badgeCheck
                        : LucideIcons.info,
                    size: 16,
                    color: pol?.isConfirmed == true
                        ? BrandColors.emerald
                        : BrandColors.amber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      pol?.isConfirmed == true
                          ? 'Official ${pol!.label}: Base ₱${pol.baseFee!.toStringAsFixed(2)}'
                              '${pol.perKmRate != null ? ' + ₱${pol.perKmRate!.toStringAsFixed(2)}/km' : ''}'
                          : 'Fare Policy Pending Admin Confirmation — confirm rate directly with your chosen rider in private chat.',
                      style: const TextStyle(fontSize: 11.5, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Request Title *',
                hintText: 'e.g. Pasa-Buy Jollibee Poblacion to Baluarte',
                prefixIcon: Icon(LucideIcons.fileText, size: 18),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Request Description *',
                hintText: 'Describe what you need clearly for nearby riders',
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (_, c) {
                final pickupDrop = DropdownButtonFormField<String>(
                  initialValue: _barangayNames.contains(pickupBrgy)
                      ? pickupBrgy
                      : _barangayNames.first,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Pickup Barangay',
                  ),
                  items: _barangayNames
                      .map(
                        (b) => DropdownMenuItem(
                          value: b,
                          child: Text(b, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => pickupBrgy = v);
                  },
                );
                final destDrop = DropdownButtonFormField<String>(
                  initialValue: _barangayNames.contains(destBrgy)
                      ? destBrgy
                      : _barangayNames.first,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Drop-off Barangay',
                  ),
                  items: _barangayNames
                      .map(
                        (b) => DropdownMenuItem(
                          value: b,
                          child: Text(b, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => destBrgy = v);
                  },
                );
                if (c.maxWidth >= 340) {
                  return Row(
                    children: [
                      Expanded(child: pickupDrop),
                      const SizedBox(width: 10),
                      Expanded(child: destDrop),
                    ],
                  );
                }
                return Column(
                  children: [pickupDrop, const SizedBox(height: 10), destDrop],
                );
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pickupCtrl,
              decoration: InputDecoration(
                labelText: needsStore
                    ? 'Pickup / Store Location *'
                    : 'Pickup Landmark / Address *',
                hintText: 'e.g. Tagoloan Public Market, Gate 2',
                prefixIcon: const Icon(LucideIcons.mapPin, size: 18),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: destCtrl,
              decoration: const InputDecoration(
                labelText: 'Destination / Delivery Address *',
                hintText: 'e.g. Zone 3 Baluarte near Basketball Court',
                prefixIcon: Icon(LucideIcons.navigation, size: 18),
              ),
            ),
            if (needsStore) ...[
              const SizedBox(height: 10),
              TextField(
                controller: storeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Store / Establishment (Optional)',
                  hintText: 'e.g. Rose Pharmacy, Jollibee, Public Market',
                  prefixIcon: Icon(LucideIcons.store, size: 18),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: itemsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Item / Purchase Instructions (Optional)',
                  hintText: 'List quantities, brands, or budget cap',
                ),
              ),
            ],
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (_, c) {
                final timeField = TextField(
                  controller: timeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Preferred Time',
                    prefixIcon: Icon(LucideIcons.clock, size: 17),
                  ),
                );
                final contactDrop = DropdownButtonFormField<String>(
                  initialValue: contactPref,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Contact Preference',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'in_app_chat',
                      child: Text(
                        'Private In-App Chat',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(value: 'phone', child: Text('Phone')),
                    DropdownMenuItem(
                      value: 'both',
                      child: Text('Chat & Phone'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => contactPref = v);
                  },
                );
                if (c.maxWidth >= 360) {
                  return Row(
                    children: [
                      Expanded(child: timeField),
                      const SizedBox(width: 10),
                      Expanded(child: contactDrop),
                    ],
                  );
                }
                return Column(
                  children: [
                    timeField,
                    const SizedBox(height: 10),
                    contactDrop,
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Additional Notes (Optional)',
              ),
            ),
            const SizedBox(height: 10),
            // Anonymous Booking Privacy Toggle (Phase 3.4)
            Container(
              decoration: BoxDecoration(
                color: BrandColors.violet.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: BrandColors.violet.withValues(alpha: 0.24),
                ),
              ),
              child: SwitchListTile(
                dense: true,
                value: isAnonymous,
                onChanged: (v) => setModalState(() => isAnonymous = v),
                title: const Text(
                  'Post Anonymously',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
                subtitle: const Text(
                  'Hides your name & phone publicly. Only the rider you choose receives your details after you message or confirm BOOKED.',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ),
          ],
        );
      },
      onPrimary: (_) async {
        try {
          await widget.api.createRushRequest({
            'serviceType': serviceType,
            'title': titleCtrl.text.trim(),
            'description': descCtrl.text.trim(),
            'pickupBarangay': pickupBrgy,
            'pickupLocation': pickupCtrl.text.trim(),
            'destinationBarangay': destBrgy,
            'destinationLocation': destCtrl.text.trim(),
            if (storeCtrl.text.trim().isNotEmpty)
              'storeName': storeCtrl.text.trim(),
            if (itemsCtrl.text.trim().isNotEmpty)
              'itemInstructions': itemsCtrl.text.trim(),
            'preferredTime': timeCtrl.text.trim(),
            'contactPreference': contactPref,
            if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
            'isAnonymous': isAnonymous,
          });
          await _refresh(silent: true);
          widget.onSnack(
            isAnonymous
                ? 'Anonymous request posted! Wait for verified riders to reply with their locations.'
                : 'Request posted! Verified riders will reply with their current locations.',
          );
        } catch (e) {
          widget.onSnack(e.toString(), isError: true);
        }
      },
    );

    titleCtrl.dispose();
    descCtrl.dispose();
    pickupCtrl.dispose();
    destCtrl.dispose();
    storeCtrl.dispose();
    itemsCtrl.dispose();
    timeCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _openChatWithRider(
    RushServiceRequest req,
    RushRiderResponse resp,
  ) async {
    setState(() => _busy = true);
    try {
      final conv = await widget.api.openRushResponseChat(req.id, resp.id);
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

  Future<void> _confirmChosenRider(
    RushServiceRequest req,
    RushRiderResponse resp,
  ) async {
    final ok = await showModernConfirmModal(
      context,
      title: 'Confirm ${resp.riderName} (BOOKED)?',
      message:
          'Selecting ${resp.riderName} (${resp.reportedBarangay}) will lock this request as BOOKED, notify your chosen rider, and prevent other riders from claiming it.',
      confirmLabel: 'Confirm BOOKED',
      icon: LucideIcons.badgeCheck,
      isDanger: false,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.confirmRushRider(req.id, resp.id);
      await _refresh(silent: true);
      widget.onSnack(
        'BOOKED! ${resp.riderName} is now confirmed for "${req.title}".',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRequest(RushServiceRequest req) async {
    final reasonCtrl = TextEditingController(text: 'No longer needed');
    final ok = await showModernCrudModal<bool>(
      context,
      title: 'Cancel Service Request?',
      subtitle: req.title,
      icon: LucideIcons.circleX,
      accentColor: BrandColors.rose,
      primaryLabel: 'Cancel Request',
      primaryColor: BrandColors.rose,
      primaryIcon: LucideIcons.circleX,
      primaryResult: true,
      maxWidth: 440,
      bodyBuilder: (_, _) => TextField(
        controller: reasonCtrl,
        decoration: const InputDecoration(labelText: 'Cancellation Reason'),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.updateRushRequestStatus(
        req.id,
        status: 'cancelled',
        note: reason,
      );
      await _refresh(silent: true);
      widget.onSnack('Request cancelled.');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pinned = (_directory?.announcements ?? const [])
        .where((a) => a.active)
        .take(2)
        .toList();
    final filtered = _requests.where((r) {
      if (_filter == 'open') return r.status == 'open';
      if (_filter == 'booked') {
        return r.status == 'booked' || r.status == 'in_progress';
      }
      if (_filter == 'completed') {
        return r.status == 'completed' || r.status == 'cancelled';
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero CTA Card: Simple 1-tap Tagoloan Rush Community Booking Flow
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F2942), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'TAGOLOAN RUSH · CUSTOMER CHOICE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Refresh Requests',
                    onPressed: _loading ? null : _refresh,
                    icon: const Icon(
                      LucideIcons.refreshCw,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Post Request → Compare Rider Locations → Choose & Confirm BOOKED',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Supports Pasakay, Pasugo, Pasa-Buy & Pick-Up with optional Anonymous posting. Verified riders reply with their current barangay so you pick who suits you best.',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  height: 1.38,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0F2942),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                onPressed: _busy ? null : _openCreateRequestModal,
                icon: const Icon(LucideIcons.plus, size: 17),
                label: const Text(
                  'Create Service Request',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),

        if (pinned.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final ann in pinned)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: BrandColors.sky.withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: BrandColors.sky.withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.megaphone,
                      size: 16,
                      color: BrandColors.sky,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ann.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ann.body,
                            style: const TextStyle(fontSize: 11.5, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],

        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final tab in const [
              ('all', 'All Posts'),
              ('open', 'Open'),
              ('booked', 'BOOKED / Active'),
              ('completed', 'History'),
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
                  LucideIcons.inbox,
                  size: 36,
                  color: BrandColors.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  'No service requests yet',
                  style: AppTheme.displayStyle(fontSize: 15.5),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tap "Create Service Request" above to post a Pasakay, Pasugo, Pasa-Buy, or Pick-Up request and receive responses from verified Tagoloan Rush riders.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5),
                ),
              ],
            ),
          )
        else
          for (final req in filtered) ...[
            _buildRequestCard(req, isDark),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildRequestCard(RushServiceRequest req, bool isDark) {
    final isBooked = req.status == 'booked' || req.status == 'in_progress';
    final statusColor = req.status == 'booked' || req.status == 'in_progress'
        ? BrandColors.emerald
        : (req.status == 'open'
              ? BrandColors.primary
              : (req.status == 'completed'
                    ? BrandColors.sky
                    : BrandColors.rose));

    return GlassCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  req.status == 'booked'
                      ? 'BOOKED'
                      : req.status.replaceAll('_', ' ').toUpperCase(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: statusColor,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: BrandColors.primary.withValues(alpha: 0.10),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: BrandColors.violet.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.eyeOff,
                        size: 11,
                        color: BrandColors.violet,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'ANONYMOUS',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: BrandColors.violet,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(req.title, style: AppTheme.displayStyle(fontSize: 16)),
          const SizedBox(height: 4),
          Text(req.description, style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(LucideIcons.mapPin, size: 14, color: BrandColors.emerald),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Pickup (${req.pickupBarangay}): ${req.pickupLocation}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(LucideIcons.navigation, size: 14, color: BrandColors.rose),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Drop-off (${req.destinationBarangay}): ${req.destinationLocation}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            req.agreedPricingSnapshot.isConfirmed
                ? 'Confirmed Rate: Base ₱${req.agreedPricingSnapshot.baseFee!.toStringAsFixed(2)}'
                : 'Fare: Pending Admin Confirmation (Agreed with chosen rider)',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: req.agreedPricingSnapshot.isConfirmed
                  ? BrandColors.emerald
                  : BrandColors.amber,
            ),
          ),

          // Prominent Community-Style BOOKED Banner
          if (req.bookedCommentText != null &&
              req.bookedCommentText!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: BrandColors.emerald.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: BrandColors.emerald.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.badgeCheck,
                    size: 18,
                    color: BrandColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      req.bookedCommentText!,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                        color: BrandColors.emerald,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          Text(
            'Responding Verified Riders (${req.responses.length})',
            style: AppTheme.displayStyle(fontSize: 13.5),
          ),
          const SizedBox(height: 6),
          if (req.responses.isEmpty)
            const Text(
              'Waiting for available verified riders to reply with their current barangay & landmark...',
              style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
            )
          else
            for (final resp in req.responses) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: resp.status == 'selected'
                      ? BrandColors.emerald.withValues(alpha: 0.10)
                      : (isDark
                            ? BrandColors.darkElevated
                            : const Color(0xFFF8FAFC)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: resp.status == 'selected'
                        ? BrandColors.emerald
                        : (isDark
                              ? BrandColors.darkBorder
                              : const Color(0xFFE2E8F0)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          resp.officialLogoVerified
                              ? LucideIcons.shieldCheck
                              : LucideIcons.userCheck,
                          size: 16,
                          color: resp.officialLogoVerified
                              ? BrandColors.emerald
                              : BrandColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            resp.riderName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        if (resp.officialLogoVerified) ...[
                          const SizedBox(width: 6),
                          const StatusBadge(label: 'official_rider'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Location: Brgy. ${resp.reportedBarangay} · ${resp.reportedLandmark}'
                      '${resp.locationStale ? ' (Stale)' : ' (${resp.locationSource.toUpperCase()})'}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (resp.etaNote != null && resp.etaNote!.isNotEmpty)
                      Text(
                        'ETA: ${resp.etaNote}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    if (resp.message != null && resp.message!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '"${resp.message}"',
                          style: const TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _openChatWithRider(req, resp),
                          icon: const Icon(LucideIcons.messageCircle, size: 14),
                          label: const Text('Private Chat'),
                        ),
                        if (req.status == 'open')
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: BrandColors.emerald,
                            ),
                            onPressed: _busy
                                ? null
                                : () => _confirmChosenRider(req, resp),
                            icon: const Icon(LucideIcons.badgeCheck, size: 14),
                            label: const Text('Choose & BOOKED'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

          if (req.status == 'open' || isBooked) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _cancelRequest(req),
                icon: const Icon(
                  LucideIcons.circleX,
                  size: 15,
                  color: BrandColors.rose,
                ),
                label: const Text(
                  'Cancel Request',
                  style: TextStyle(color: BrandColors.rose),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

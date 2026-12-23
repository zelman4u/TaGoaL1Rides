import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../../domain/use_cases/pricing_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/interactive_tagoloan_map.dart';
import '../../../core/widgets/modern_ui.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/motion_transitions.dart';
import '../../../core/widgets/photo_upload_helper.dart';
import '../../messenger/views/messenger_inbox_screen.dart';

/// Complete Rider Pa-Sugo Errands cockpit with race-safe Accept lock,
/// interactive shopping checklist, substitution proposals, receipt photo upload,
/// and customer chat.
class PasugoRiderPanel extends StatefulWidget {
  const PasugoRiderPanel({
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
  State<PasugoRiderPanel> createState() => _PasugoRiderPanelState();
}

class _PasugoRiderPanelState extends State<PasugoRiderPanel> {
  bool _loading = false;
  bool _verificationBlocked = false;
  String? _claimingId; // Atomic local UI race lock
  final Map<String, String> _claimedByRider = {}; // requestId -> winner name

  List<PasugoRequest> _available = const [];
  List<PasugoRequest> _myRequests = const [];

  final _actualAmountCtrl = TextEditingController();
  final _chatCtrl = TextEditingController();
  String? _uploadedReceiptUrl;
  bool _uploadingReceipt = false;
  bool _sendingChat = false;

  StreamSubscription<WsEvent>? _wsSub;

  PasugoRequest? get _activeErrand =>
      _myRequests.where((r) => r.isActive).firstOrNull;

  @override
  void initState() {
    super.initState();
    _refresh();
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type == 'pasugo:claimed' && ev.payload is Map<String, dynamic>) {
        final p = ev.payload as Map<String, dynamic>;
        final rid = p['requestId']?.toString() ?? '';
        final winnerId = p['riderId']?.toString() ?? '';
        final winnerName = p['riderName']?.toString() ?? 'another rider';
        if (rid.isNotEmpty && winnerId != widget.session.user.id && mounted) {
          setState(() => _claimedByRider[rid] = winnerName);
        }
        _refresh();
      } else if (ev.type.startsWith('pasugo:')) {
        if (ev.type == 'pasugo:created' && !widget.isLockedPendingApproval) {
          widget.onSnack('New Pa-Sugo Buy & Deliver errand available!');
        }
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _actualAmountCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final res = await widget.api.getRiderPasugoRequests();
      if (!mounted) return;
      setState(() {
        _verificationBlocked = res.verificationBlocked;
        _available = res.availableRequests;
        _myRequests = res.myRequests;
        final active = _activeErrand;
        if (active != null && _actualAmountCtrl.text.isEmpty) {
          _actualAmountCtrl.text = active.estimatedItemsCost.toStringAsFixed(0);
        }
      });
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    }
  }

  Future<void> _accept(String reqId) async {
    if (_claimingId != null || _claimedByRider.containsKey(reqId)) return;
    setState(() {
      _loading = true;
      _claimingId = reqId;
    });
    try {
      await widget.api.acceptPasugoRequest(reqId);
      await _refresh();
      widget.onSnack('Pa-Sugo accepted! Proceed to the store to start shopping.');
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        final winner = e.data['claimedByRiderName']?.toString() ?? 'another rider';
        if (mounted) {
          setState(() => _claimedByRider[reqId] = winner);
        }
        widget.onSnack(
          'Already accepted by $winner. Looking for other Pa-Sugo orders...',
          isError: true,
        );
        await _refresh();
      } else {
        widget.onSnack(e.message, isError: true);
      }
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _claimingId = null;
        });
      }
    }
  }

  Future<void> _advanceStatus(
    String reqId,
    String nextStatus, {
    String? note,
  }) async {
    setState(() => _loading = true);
    try {
      await widget.api.updatePasugoStatus(
        reqId,
        status: nextStatus,
        note: note,
      );
      await _refresh();
      widget.onSnack('Status updated to ${PasugoRequest.statusLabel(nextStatus)}.');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reportUnavailableDialog(
    PasugoRequest req,
    PasugoItem item,
  ) async {
    final altNameCtrl = TextEditingController();
    final altPriceCtrl = TextEditingController(
      text: item.estimatedPrice.toStringAsFixed(0),
    );
    final noteCtrl = TextEditingController(
      text: 'Original variant is out of stock at store.',
    );
    final confirmed = await showModernCrudModal<bool>(
      context,
      title: 'Item Unavailable',
      subtitle: item.name,
      icon: LucideIcons.triangleAlert,
      accentColor: BrandColors.amber,
      primaryLabel: 'Notify Customer',
      primaryIcon: LucideIcons.send,
      primaryResult: true,
      bodyBuilder: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Propose an alternative item for customer approval (leave blank if no alternative exists).',
            style: TextStyle(fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: altNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Suggested Alternative Item',
              hintText: 'e.g. Original Flavor Chickenjoy',
              prefixIcon: Icon(LucideIcons.package, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: altPriceCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Alternative Unit Price (₱)',
              prefixIcon: Icon(LucideIcons.philippinePeso, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Note to Customer',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );

    final altName = altNameCtrl.text.trim();
    final altPrice = double.tryParse(altPriceCtrl.text.trim());
    final note = noteCtrl.text.trim();
    altNameCtrl.dispose();
    altPriceCtrl.dispose();
    noteCtrl.dispose();

    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await widget.api.reportPasugoUnavailable(
        req.id,
        item.id,
        proposedName: altName.isNotEmpty ? altName : null,
        proposedPrice: altName.isNotEmpty ? (altPrice ?? item.estimatedPrice) : null,
        notes: note,
      );
      await _refresh();
      widget.onSnack('Customer notified about unavailable item.');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickReceiptPhoto() async {
    setState(() => _uploadingReceipt = true);
    try {
      final url = await pickAndUploadClearPhoto(
        api: widget.api,
        purpose: 'pasugo_receipt',
      );
      if (url != null && url.isNotEmpty && mounted) {
        setState(() => _uploadedReceiptUrl = url);
        widget.onSnack('Clear store receipt photo uploaded! Enter actual total and submit.');
      }
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _uploadingReceipt = false);
    }
  }

  Future<void> _submitReceipt(PasugoRequest req) async {
    final amount = double.tryParse(_actualAmountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      widget.onSnack('Enter a valid actual receipt purchase amount.', isError: true);
      return;
    }
    final imageUrl = _uploadedReceiptUrl ?? req.receipt?.receiptImageUrl ?? '';
    if (imageUrl.isEmpty) {
      widget.onSnack(
        'Please upload a clear photo of the official store receipt first.',
        isError: true,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await widget.api.submitPasugoReceipt(
        req.id,
        receiptImageUrl: imageUrl,
        actualPurchaseAmount: amount,
        storeName: req.storeName,
      );
      _uploadedReceiptUrl = null;
      await _refresh();
      widget.onSnack(
        'Receipt verified & submitted! Final total computed and shared with customer.',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendChat(String reqId) async {
    final text = _chatCtrl.text.trim();
    if (text.isEmpty || _sendingChat) return;
    setState(() => _sendingChat = true);
    try {
      await widget.api.sendPasugoMessage(reqId, text);
      _chatCtrl.clear();
      await _refresh();
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = widget.isLockedPendingApproval || _verificationBlocked;
    final active = _activeErrand;

    if (locked) {
      return GlassCard(
        child: Row(
          children: [
            const Icon(Icons.lock_rounded, color: BrandColors.amber),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Pa-Sugo Buy & Deliver errands are locked until your Rider verification & compliance documents are approved by Admin.',
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active != null) ...[
          _buildActiveErrandCockpit(active),
          const SizedBox(height: 16),
        ],

        ModernSectionHeader(
          title: 'Available Pa-Sugo Errands',
          subtitle: '${_available.length} buy & deliver requests waiting',
          trailing: IconButton(
            tooltip: 'Refresh Pa-Sugo Queue',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        const SizedBox(height: 10),

        if (_available.isEmpty)
          const GlassCard(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'No open Pa-Sugo errands right now. Stay ONLINE to receive real-time buy-and-deliver requests.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (final req in _available) _buildAvailableCard(req),
      ],
    );
  }

  Widget _buildAvailableCard(PasugoRequest req) {
    final claimedBy = _claimedByRider[req.id];
    final isClaimingThis = _claimingId == req.id;
    final anyClaimInFlight = _claimingId != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: const EdgeInsets.all(15),
        borderColor: claimedBy != null
            ? BrandColors.rose.withValues(alpha: 0.45)
            : BrandColors.emerald.withValues(alpha: 0.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: BrandColors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'PA-SUGO · ${req.serviceMode.toUpperCase()}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    req.category,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                  ),
                ),
                Text(
                  '+${formatPhp(req.riderNetEarnings)} net',
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    color: BrandColors.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              req.storeName,
              style: AppTheme.displayStyle(fontSize: 16),
            ),
            Text(
              'Buy at ${req.storeLocation.name} → Deliver to ${req.deliveryLocation.name} (${req.distanceKm.toStringAsFixed(1)} km)',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Items (${req.items.length}) · Est. Store Spend ${formatPhp(req.estimatedItemsCost)} · Max Budget ${formatPhp(req.maxBudget)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final it in req.items.take(4))
                    Text(
                      '• ${it.quantity}x ${it.name}${it.variantSize.isNotEmpty ? ' (${it.variantSize})' : ''}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  if (req.items.length > 4)
                    Text(
                      '+ ${req.items.length - 4} more items',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                ],
              ),
            ),
            if (claimedBy != null) ...[
              const SizedBox(height: 8),
              Text(
                'Already claimed by $claimedBy',
                style: const TextStyle(
                  color: BrandColors.rose,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(
                  LucideIcons.shieldCheck,
                  size: 14,
                  color: BrandColors.emerald,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Available Mode · Committed customer errand (no rejection)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: BrandColors.emerald,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SystematicPressScale(
              enabled: !(_loading || anyClaimInFlight || claimedBy != null),
              onTap: (_loading || anyClaimInFlight || claimedBy != null)
                  ? null
                  : () => _accept(req.id),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: (_loading || anyClaimInFlight || claimedBy != null)
                      ? null
                      : () => _accept(req.id),
                  icon: isClaimingThis
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_rounded, size: 17),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      claimedBy != null
                          ? 'Already Taken'
                          : (isClaimingThis
                                ? 'Claiming...'
                                : 'Accept & Serve Pa-Sugo'),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveErrandCockpit(PasugoRequest req) {
    final pendingSubs = req.substitutions
        .where((s) => s.status == 'pending')
        .toList();
    final canUploadReceipt =
        req.status == 'purchasing_items' || req.status == 'arrived_at_store';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InteractiveTagoloanMap(
          pickup: req.storeLocation,
          destination: req.deliveryLocation,
          routeDistanceKm: req.distanceKm,
          trackingStatus: req.status,
          height: AppResponsive.adaptiveMapHeight(context, minHeight: 190),
          title: 'Active Errand · ${req.storeName}',
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(15),
          borderColor: BrandColors.primary.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active Pa-Sugo · ${req.storeName}',
                          style: AppTheme.displayStyle(fontSize: 16),
                        ),
                        Text(
                          'Customer: ${req.customerName ?? 'Passenger'} · ${req.customerContact}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge(
                    label: PasugoRequest.statusLabel(req.status),
                    color: BrandColors.primary,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Deliver to: ${req.deliveryLocation.name} (${req.deliveryLocation.district})',
                style: const TextStyle(fontSize: 12.5),
              ),
              if (req.deliveryInstructions.isNotEmpty)
                Text(
                  'Instructions: ${req.deliveryInstructions}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: BrandColors.amber,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              const SizedBox(height: 12),

              // Primary Stage Action Buttons
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => openContextMessenger(
                      context,
                      api: widget.api,
                      wsEvents: widget.wsEvents,
                      session: widget.session,
                      contextType: 'pasugo',
                      contextId: req.id,
                      onSnack: widget.onSnack,
                    ),
                    icon: const Icon(Icons.chat_rounded, size: 17),
                    label: const Text('Message Customer (Photos)'),
                  ),
                  if (req.status == 'rider_assigned')
                    FilledButton.icon(
                      onPressed: _loading
                          ? null
                          : () => _advanceStatus(
                              req.id,
                              'rider_heading_to_store',
                            ),
                      icon: const Icon(Icons.navigation_rounded, size: 17),
                      label: const Text('Heading to Store'),
                    ),
                  if (req.status == 'rider_assigned' ||
                      req.status == 'rider_heading_to_store')
                    FilledButton.icon(
                      onPressed: _loading
                          ? null
                          : () => _advanceStatus(req.id, 'arrived_at_store'),
                      icon: const Icon(Icons.storefront_rounded, size: 17),
                      label: const Text('Arrived at Store'),
                    ),
                  if (req.status == 'arrived_at_store')
                    FilledButton.icon(
                      onPressed: _loading
                          ? null
                          : () => _advanceStatus(req.id, 'purchasing_items'),
                      icon: const Icon(Icons.shopping_cart_rounded, size: 17),
                      label: const Text('Start Purchasing'),
                    ),
                  if (req.status == 'purchase_completed')
                    FilledButton.icon(
                      onPressed: _loading
                          ? null
                          : () =>
                                _advanceStatus(req.id, 'heading_to_delivery'),
                      icon: const Icon(Icons.two_wheeler_rounded, size: 17),
                      label: const Text('Heading to Delivery'),
                    ),
                  if (req.status == 'heading_to_delivery' ||
                      req.status == 'purchase_completed')
                    FilledButton.icon(
                      onPressed: _loading
                          ? null
                          : () =>
                                _advanceStatus(req.id, 'arrived_at_customer'),
                      icon: const Icon(Icons.location_on_rounded, size: 17),
                      label: const Text('Arrived at Customer'),
                    ),
                  if (req.status == 'arrived_at_customer')
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: BrandColors.emerald,
                      ),
                      onPressed: _loading
                          ? null
                          : () => _advanceStatus(req.id, 'delivered'),
                      icon: const Icon(Icons.check_circle_rounded, size: 17),
                      label: const Text('Mark Delivered'),
                    ),
                  if (req.status != 'delivered' &&
                      req.status != 'completed' &&
                      req.status != 'purchase_completed')
                    OutlinedButton.icon(
                      onPressed: _loading
                          ? null
                          : () => _advanceStatus(
                              req.id,
                              'unable_to_complete',
                              note: 'Rider reported unable to complete errand.',
                            ),
                      icon: const Icon(
                        Icons.report_problem_outlined,
                        size: 16,
                        color: BrandColors.rose,
                      ),
                      label: const Text('Unable to Complete'),
                    ),
                ],
              ),

              if (pendingSubs.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: BrandColors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Waiting for customer approval on ${pendingSubs.length} item substitution(s) before submitting final receipt.',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],

              const Divider(height: 20),
              Text(
                'Shopping Checklist (${req.items.length} items)',
                style: AppTheme.displayStyle(fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              for (final item in req.items)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.grey.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.quantity}x ${item.name}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      if (item.variantSize.isNotEmpty ||
                          item.instructions.isNotEmpty)
                        Text(
                          [
                            if (item.variantSize.isNotEmpty) item.variantSize,
                            if (item.instructions.isNotEmpty) item.instructions,
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Colors.grey,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Est. ${formatPhp(item.quantity * item.estimatedPrice)} · ${item.status.toUpperCase()}',
                              style: AppTheme.monoStyle(fontSize: 11),
                            ),
                          ),
                          if (req.status == 'purchasing_items' ||
                              req.status == 'arrived_at_store')
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                              ),
                              onPressed: _loading
                                  ? null
                                  : () => _reportUnavailableDialog(req, item),
                              child: const Text('Out of Stock'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

              // Receipt Upload & Actual Purchase Submission
              if (canUploadReceipt) ...[
                const Divider(height: 20),
                Text(
                  'Upload Official Store Receipt & Confirm Purchase',
                  style: AppTheme.displayStyle(fontSize: 14.5),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _actualAmountCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Actual Receipt Total (₱)',
                          helperText: 'Max Budget ${formatPhp(req.maxBudget)}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _uploadingReceipt ? null : _pickReceiptPhoto,
                      icon: _uploadingReceipt
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.camera_alt_rounded, size: 17),
                      label: Text(
                        _uploadedReceiptUrl != null
                            ? 'Receipt Ready'
                            : 'Receipt Photo',
                      ),
                    ),
                  ],
                ),
                if (_uploadedReceiptUrl != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: BrandImage(
                          url: _uploadedReceiptUrl!,
                          width: 44,
                          height: 44,
                          fit: BoxFit.cover,
                          fallbackIcon: Icons.receipt_long_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Receipt photo uploaded and ready to attach.',
                          style: TextStyle(
                            fontSize: 12,
                            color: BrandColors.emerald,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: (_loading || pendingSubs.isNotEmpty)
                        ? null
                        : () => _submitReceipt(req),
                    icon: const Icon(Icons.receipt_long_rounded, size: 18),
                    label: const Text('Submit Receipt & Mark Purchase Completed'),
                  ),
                ),
              ],

              // Customer Chat
              const Divider(height: 22),
              Text(
                'Chat with Customer (${req.messages.length})',
                style: AppTheme.displayStyle(fontSize: 14),
              ),
              const SizedBox(height: 6),
              if (req.messages.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 150),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: req.messages.length,
                    itemBuilder: (_, i) {
                      final m = req.messages[i];
                      final isMe = m.senderId == widget.session.user.id;
                      return Align(
                        alignment: isMe
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? BrandColors.primary.withValues(alpha: 0.14)
                                : Colors.grey.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${m.senderName}: ${m.message}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chatCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Update customer on store queue or items...',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendChat(req.id),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sendingChat ? null : () => _sendChat(req.id),
                    icon: const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

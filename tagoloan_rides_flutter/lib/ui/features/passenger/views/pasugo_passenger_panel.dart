import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/models/pasugo_recommendations_model.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../../domain/use_cases/pricing_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/cartoon_fleet_stage.dart';
import '../../../core/widgets/interactive_tagoloan_map.dart';
import '../../../core/widgets/modern_ui.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/motion_transitions.dart';
import '../../../core/widgets/photo_upload_helper.dart';
import '../../messenger/views/messenger_inbox_screen.dart';

class _DraftPasugoItem {
  _DraftPasugoItem({
    required this.name,
    this.quantity = 1,
    this.variantSize = '',
    this.estimatedPrice = 0,
    this.instructions = '',
  });

  String name;
  int quantity;
  String variantSize;
  double estimatedPrice;
  String instructions;

  Map<String, dynamic> toJson() => {
    'name': name,
    'quantity': quantity,
    'variantSize': variantSize,
    'estimatedPrice': estimatedPrice,
    'instructions': instructions,
  };
}

/// Complete Passenger Pa-Sugo (Buy & Deliver) experience integrated inside Passenger Portal.
class PasugoPassengerPanel extends StatefulWidget {
  const PasugoPassengerPanel({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    required this.locations,
    required this.onSnack,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final List<GeoPoint> locations;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<PasugoPassengerPanel> createState() => _PasugoPassengerPanelState();
}

class _PasugoPassengerPanelState extends State<PasugoPassengerPanel> {
  String _viewMode = 'compose'; // 'buy_again' | 'compose' | 'active' | 'history'
  bool _loading = false;
  bool _submitting = false;
  PasugoRecommendationsResponse? _recommendations;
  String _buyAgainSearch = '';

  List<PasugoStore> _stores = const [];
  PasugoConfig _config = const PasugoConfig(
    serviceFee: 35,
    baseDeliveryFee: 25,
    perKmDeliveryRate: 10,
    groupHandlingFee: 20,
    maxPurchaseLimit: 3000,
    riderCommissionPct: 15,
    permittedCategories: [
      'Food & Drinks',
      'Groceries',
      'Pharmacy & Medicine',
      'Bakery & Snacks',
      'Convenience Store',
      'Documents & Essentials',
    ],
    updatedAt: '',
  );
  List<PasugoRequest> _myRequests = const [];

  // Request Composer State
  String _serviceMode = 'standard'; // 'standard' | 'group'
  String _category = 'Food & Drinks';
  String? _selectedStoreId;
  String _storeSearch = '';
  final _storeNameCtrl = TextEditingController();
  late GeoPoint _storeLocation;
  late GeoPoint _deliveryLocation;
  final _contactCtrl = TextEditingController();
  final _deliveryInstructionsCtrl = TextEditingController();
  final _deliveryNotesCtrl = TextEditingController();
  final _maxBudgetCtrl = TextEditingController(text: '1000');
  DateTime? _scheduledFor;
  bool _allowRiderContact = true;
  bool _allowSubstitutions = true;
  bool _requireApprovalForSubs = true;
  String _paymentMethod = 'cash';

  final List<_DraftPasugoItem> _draftItems = [
    _DraftPasugoItem(
      name: '2pc Chickenjoy Value Meal',
      quantity: 1,
      variantSize: 'Spicy · Large Fries',
      estimatedPrice: 195,
      instructions: 'Extra gravy please',
    ),
  ];

  // Chat composer
  final _chatCtrl = TextEditingController();
  bool _sendingChat = false;

  StreamSubscription<WsEvent>? _wsSub;

  PasugoRequest? get _activeOrder =>
      _myRequests.where((r) => r.isActive).firstOrNull;

  @override
  void initState() {
    super.initState();
    final locs = widget.locations;
    _storeLocation = locs.isNotEmpty
        ? locs.first
        : const GeoPoint(
            name: 'Tagoloan Municipal Hall',
            district: 'Poblacion, Tagoloan',
            address: 'National Highway, Brgy. Poblacion',
            lat: 8.5394,
            lng: 124.7538,
            mapX: 24.69,
            mapY: 43.93,
          );
    _deliveryLocation = locs.length > 1 ? locs[1] : _storeLocation;
    _storeNameCtrl.text = 'Jollibee Tagoloan';
    _contactCtrl.text = widget.session.user.phone;

    _loadAll();
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type.startsWith('pasugo:')) {
        _loadRequestsOnly();
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _storeNameCtrl.dispose();
    _contactCtrl.dispose();
    _deliveryInstructionsCtrl.dispose();
    _deliveryNotesCtrl.dispose();
    _maxBudgetCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.getPasugoDirectory(),
        widget.api.getMyPasugoRequests(),
        widget.api
            .getPasugoRecommendations(
              lat: _deliveryLocation.lat,
              lng: _deliveryLocation.lng,
            )
            .catchError(
              (_) => const PasugoRecommendationsResponse(
                hasPreviousOrders: false,
                totalSavedOrders: 0,
                totalSavedItems: 0,
                buyAgainOrders: [],
                sameItemAlternativeStores: [],
                recentDeliveryLocations: [],
              ),
            ),
      ]);
      if (!mounted) return;
      final dir = results[0] as ({List<PasugoStore> stores, PasugoConfig config});
      final reqs = results[1] as List<PasugoRequest>;
      final recs = results[2] as PasugoRecommendationsResponse;
      setState(() {
        _stores = dir.stores;
        _config = dir.config;
        _myRequests = reqs;
        _recommendations = recs;
        if (_stores.isNotEmpty && _selectedStoreId == null) {
          final first = _stores.first;
          _selectedStoreId = first.id;
          _storeNameCtrl.text = first.name;
          _storeLocation = first.toGeoPoint();
          _category = first.category;
        }
        if (reqs.any((r) => r.isActive)) {
          _viewMode = 'active';
        } else if (recs.hasPreviousOrders && _viewMode == 'compose') {
          _viewMode = 'buy_again';
        }
      });
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadRequestsOnly() async {
    try {
      final reqs = await widget.api.getMyPasugoRequests();
      PasugoRecommendationsResponse? recs;
      try {
        recs = await widget.api.getPasugoRecommendations(
          lat: _deliveryLocation.lat,
          lng: _deliveryLocation.lng,
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _myRequests = reqs;
        if (recs != null) _recommendations = recs;
      });
    } catch (_) {}
  }

  void _applyBuyAgainOrder(BuyAgainOrderModel order) {
    setState(() {
      _selectedStoreId = order.storeId;
      _storeNameCtrl.text = order.storeName;
      _storeLocation = order.storeLocation;
      _deliveryLocation = order.deliveryLocation;
      _category = order.category;
      _deliveryInstructionsCtrl.text = order.deliveryInstructions;
      _paymentMethod = order.paymentMethod;
      if (order.maxBudget != null && order.maxBudget! > 0) {
        _maxBudgetCtrl.text = order.maxBudget!.toStringAsFixed(0);
      }
      _draftItems
        ..clear()
        ..addAll(
          order.items.map(
            (i) => _DraftPasugoItem(
              name: i.name,
              quantity: i.quantity,
              variantSize: i.sizeOrVariant,
              estimatedPrice: i.estimatedPrice,
              instructions: i.instructions,
            ),
          ),
        );
      _viewMode = 'compose';
    });
    widget.onSnack(
      'Loaded "${order.storeName}" (${order.items.length} item${order.items.length == 1 ? '' : 's'}) — review & submit!',
    );
  }

  void _applySameItemAlternativeStore(SameItemStoreRecommendation rec) {
    setState(() {
      _selectedStoreId = rec.recommendedStoreId;
      _storeNameCtrl.text = rec.recommendedStoreName;
      _storeLocation = rec.recommendedLocation;
      _category = rec.recommendedCategory;
      _draftItems
        ..clear()
        ..add(
          _DraftPasugoItem(
            name: rec.itemName,
            quantity: 1,
            variantSize: rec.sizeOrVariant,
            estimatedPrice: rec.estimatedPrice > 0 ? rec.estimatedPrice : 150,
            instructions: 'Same item ordered previously from ${rec.previousStoreName}',
          ),
        );
      _viewMode = 'compose';
    });
    widget.onSnack(
      'Matched "${rec.itemName}" at ${rec.recommendedStoreName} (${rec.distanceKm.toStringAsFixed(1)} km away)!',
    );
  }

  void _startFreshNewOrder() {
    setState(() {
      _draftItems
        ..clear()
        ..add(_DraftPasugoItem(name: '', quantity: 1, estimatedPrice: 0));
      _deliveryInstructionsCtrl.clear();
      _deliveryNotesCtrl.clear();
      _viewMode = 'compose';
    });
  }

  double get _estimatedItemsSubtotal => _draftItems.fold(
    0.0,
    (sum, it) => sum + (it.quantity * it.estimatedPrice),
  );

  double get _estimatedDistanceKm => haversineDistanceKm(
    lat1: _storeLocation.lat,
    lng1: _storeLocation.lng,
    lat2: _deliveryLocation.lat,
    lng2: _deliveryLocation.lng,
  );

  double get _estimatedDeliveryFee => roundCurrency(
    _config.baseDeliveryFee +
        (_estimatedDistanceKm < 0.5 ? 0.5 : _estimatedDistanceKm) *
            _config.perKmDeliveryRate,
  );

  double get _estimatedAdditionalFee =>
      _serviceMode == 'group' ? _config.groupHandlingFee : 0.0;

  double get _estimatedTotal => roundCurrency(
    _estimatedItemsSubtotal +
        _config.serviceFee +
        _estimatedDeliveryFee +
        _estimatedAdditionalFee,
  );

  Future<void> _pickScheduleTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledFor ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 7)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _scheduledFor ?? now.add(const Duration(minutes: 30)),
      ),
    );
    if (time == null || !mounted) return;
    setState(() {
      _scheduledFor = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _openItemEditor({_DraftPasugoItem? existing, int? index}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final qtyCtrl = TextEditingController(
      text: (existing?.quantity ?? 1).toString(),
    );
    final variantCtrl = TextEditingController(
      text: existing?.variantSize ?? '',
    );
    final priceCtrl = TextEditingController(
      text: existing != null && existing.estimatedPrice > 0
          ? existing.estimatedPrice.toStringAsFixed(0)
          : '',
    );
    final noteCtrl = TextEditingController(text: existing?.instructions ?? '');

    final saved = await showModernCrudModal<bool>(
      context,
      title: existing == null ? 'Add Pa-Sugo Item' : 'Edit Pa-Sugo Item',
      subtitle: 'Specify item details, quantity, and preferred brand or flavor',
      icon: existing == null ? LucideIcons.shoppingBag : LucideIcons.pencil,
      accentColor: BrandColors.amber,
      primaryLabel: 'Save Item',
      primaryIcon: LucideIcons.check,
      primaryResult: true,
      validate: () {
        if (nameCtrl.text.trim().isEmpty) {
          widget.onSnack('Please enter an item or food name.', isError: true);
          return false;
        }
        return true;
      },
      bodyBuilder: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Item / Food Name *',
              hintText: 'e.g. Jollibee Chickenjoy, Paracetamol 500mg',
              prefixIcon: Icon(LucideIcons.package, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Qty'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Est. Unit Price (₱)',
                    hintText: 'e.g. 150',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: variantCtrl,
            decoration: const InputDecoration(
              labelText: 'Brand / Size / Flavor',
              hintText: 'e.g. Large, Spicy, Sugar-free',
              prefixIcon: Icon(LucideIcons.tag, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Special Instructions / Substitutions',
              hintText: 'e.g. If spicy is out, original is okay',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      final item = _DraftPasugoItem(
        name: nameCtrl.text.trim(),
        quantity: (int.tryParse(qtyCtrl.text.trim()) ?? 1).clamp(1, 50),
        variantSize: variantCtrl.text.trim(),
        estimatedPrice: (double.tryParse(priceCtrl.text.trim()) ?? 0).clamp(
          0,
          50000,
        ),
        instructions: noteCtrl.text.trim(),
      );
      setState(() {
        if (index != null) {
          _draftItems[index] = item;
        } else {
          _draftItems.add(item);
        }
      });
    }

    nameCtrl.dispose();
    qtyCtrl.dispose();
    variantCtrl.dispose();
    priceCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _submitRequest() async {
    final storeName = _storeNameCtrl.text.trim();
    if (storeName.isEmpty) {
      widget.onSnack('Please select or enter a Store / Restaurant name.', isError: true);
      return;
    }
    if (_draftItems.isEmpty) {
      widget.onSnack('Add at least one item to your shopping list.', isError: true);
      return;
    }
    final parsedBudget =
        double.tryParse(_maxBudgetCtrl.text.trim()) ?? _config.maxPurchaseLimit;
    if (parsedBudget > _config.maxPurchaseLimit) {
      widget.onSnack(
        'Max budget exceeds platform limit of ${formatPhp(_config.maxPurchaseLimit)}.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await widget.api.createPasugoRequest({
        'serviceMode': _serviceMode,
        'category': _category,
        if (_selectedStoreId != null) 'storeId': _selectedStoreId,
        'storeName': storeName,
        'storeLocation': _storeLocation.toJson(),
        'deliveryLocation': _deliveryLocation.toJson(),
        'customerContact': _contactCtrl.text.trim(),
        'deliveryInstructions': _deliveryInstructionsCtrl.text.trim(),
        'preferredDeliveryNotes': _deliveryNotesCtrl.text.trim(),
        if (_scheduledFor != null)
          'scheduledFor': _scheduledFor!.toIso8601String(),
        'maxBudget': parsedBudget,
        'allowRiderContact': _allowRiderContact,
        'allowSubstitutions': _allowSubstitutions,
        'requireApprovalForSubs': _requireApprovalForSubs,
        'paymentMethod': _paymentMethod,
        'items': _draftItems.map((e) => e.toJson()).toList(),
      });
      if (!mounted) return;
      await _loadRequestsOnly();
      setState(() => _viewMode = 'active');
      widget.onSnack(
        'Pa-Sugo order ${created.id} posted! Nearby Tagoloan riders have been notified.',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _respondSubstitution(
    String reqId,
    String subId,
    bool approved,
  ) async {
    setState(() => _loading = true);
    try {
      await widget.api.respondPasugoSubstitution(
        reqId,
        subId,
        approved: approved,
      );
      await _loadRequestsOnly();
      widget.onSnack(
        approved
            ? 'Substitution approved! Rider can now complete the purchase.'
            : 'Substitution rejected. Rider has been notified.',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmDelivery(PasugoRequest req) async {
    setState(() => _loading = true);
    try {
      await widget.api.confirmPasugoDelivery(req.id);
      await _loadRequestsOnly();
      widget.onSnack(
        'Delivery confirmed & payment completed! Thank you for using Pa-Sugo.',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancelOrder(PasugoRequest req) async {
    final reasonCtrl = TextEditingController(text: 'Changed my mind');
    final confirmed = await showModernCrudModal<bool>(
      context,
      title: 'Cancel Pa-Sugo Request?',
      subtitle: 'Order #${req.id} • ${req.storeName}',
      icon: LucideIcons.circleX,
      accentColor: BrandColors.rose,
      primaryLabel: 'Cancel Request',
      primaryIcon: LucideIcons.circleX,
      primaryColor: BrandColors.rose,
      cancelLabel: 'Keep Order',
      primaryResult: true,
      maxWidth: 440,
      bodyBuilder: (ctx, _) => TextField(
        controller: reasonCtrl,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Cancellation Reason',
          prefixIcon: Icon(LucideIcons.messageSquare, size: 18),
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await widget.api.cancelPasugoRequest(
        req.id,
        reason.isEmpty ? 'Cancelled by customer' : reason,
      );
      await _loadRequestsOnly();
      setState(() => _viewMode = 'compose');
      widget.onSnack('Pa-Sugo request cancelled.');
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
      await _loadRequestsOnly();
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Color _statusColor(String status) {
    if (status == 'completed' || status == 'delivered') {
      return BrandColors.emerald;
    }
    if (status == 'waiting_for_customer_approval' ||
        status == 'searching_for_rider') {
      return BrandColors.amber;
    }
    if (status == 'cancelled' ||
        status == 'failed_purchase' ||
        status == 'unable_to_complete' ||
        status == 'refunded') {
      return BrandColors.rose;
    }
    return BrandColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeOrder;
    final compact = AppResponsive.isCompactPhone(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Pa-Sugo Hero Banner
        Container(
          padding: EdgeInsets.all(compact ? 14 : 18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF0369A1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.shopping_bag_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Pa-Sugo · Buy & Deliver',
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.displayStyle(
                                  fontSize: compact ? 16 : 18,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'NEW',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Ask verified Tagoloan riders to buy food, groceries, or medicine and deliver to your door.',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_recommendations?.hasPreviousOrders == true)
                    ChoiceChip(
                      avatar: const Icon(LucideIcons.sparkles, size: 14),
                      label: Text(
                        'Buy Again (${_recommendations!.totalSavedOrders})',
                      ),
                      selected: _viewMode == 'buy_again',
                      onSelected: (_) => setState(() => _viewMode = 'buy_again'),
                    ),
                  ChoiceChip(
                    label: const Text('Make New Order'),
                    selected: _viewMode == 'compose',
                    onSelected: (_) => setState(() => _viewMode = 'compose'),
                  ),
                  ChoiceChip(
                    label: Text(
                      active != null ? 'Active Order (1)' : 'Active Order',
                    ),
                    selected: _viewMode == 'active',
                    onSelected: (_) => setState(() => _viewMode = 'active'),
                  ),
                  ChoiceChip(
                    label: Text('History (${_myRequests.length})'),
                    selected: _viewMode == 'history',
                    onSelected: (_) => setState(() => _viewMode = 'history'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        RunningMotorsParadeStrip(
          label: active != null && active.status == 'searching_for_rider'
              ? 'FINDING NEARBY PA-SUGO RIDERS · WAVE RSX · XRM 125...'
              : 'TAGOLOAN PA-SUGO FLEET · WAVE RSX · XRM · BAO-BAO',
          height: compact ? 58 : 66,
        ),
        const SizedBox(height: 14),

        SystematicFadeSlideSwitcher(
          child: KeyedSubtree(
            key: ValueKey('pasugo_mode_${_loading && _stores.isEmpty ? 'load' : _viewMode}'),
            child: (_loading && _stores.isEmpty)
                ? const ModernDashboardSkeleton(cardCount: 3)
                : (_viewMode == 'buy_again'
                      ? _buildBuyAgainView(compact)
                      : (_viewMode == 'active'
                            ? _buildActiveOrderView(active)
                            : (_viewMode == 'history'
                                  ? _buildHistoryView()
                                  : _buildComposerView(compact)))),
          ),
        ),
      ],
    );
  }

  Widget _buildBuyAgainView(bool compact) {
    final recs = _recommendations;
    if (recs == null || !recs.hasPreviousOrders) {
      return _buildComposerView(compact);
    }

    final query = _buyAgainSearch.trim().toLowerCase();
    final filteredOrders = recs.buyAgainOrders.where((o) {
      if (query.isEmpty) return true;
      return o.storeName.toLowerCase().contains(query) ||
          o.itemsSummary.toLowerCase().contains(query) ||
          o.deliveryLocation.name.toLowerCase().contains(query);
    }).toList();

    final filteredAltStores = recs.sameItemAlternativeStores.where((s) {
      if (query.isEmpty) return true;
      return s.itemName.toLowerCase().contains(query) ||
          s.recommendedStoreName.toLowerCase().contains(query) ||
          s.previousStoreName.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Smart Action Header: Buy Again vs. Make New Order
        SystematicStaggerCard(
          index: 0,
          child: GlassCard(
            padding: EdgeInsets.all(compact ? 14 : 16),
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
                        LucideIcons.repeat2,
                        color: BrandColors.primary,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order Again or Make a New Order',
                            style: AppTheme.displayStyle(
                              fontSize: compact ? 15 : 16.5,
                            ),
                          ),
                          Text(
                            '${recs.totalSavedOrders} saved orders · ${recs.totalSavedItems} items remembered (no saving limit)',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SystematicPressScale(
                      onTap: _startFreshNewOrder,
                      child: FilledButton.icon(
                        onPressed: _startFreshNewOrder,
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('Make New Order'),
                      ),
                    ),
                    if (recs.buyAgainOrders.isNotEmpty)
                      SystematicPressScale(
                        onTap: () => _applyBuyAgainOrder(recs.buyAgainOrders.first),
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _applyBuyAgainOrder(recs.buyAgainOrders.first),
                          icon: const Icon(LucideIcons.zap, size: 15),
                          label: const Text('Quick Reorder Latest'),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (v) => setState(() => _buyAgainSearch = v),
                  decoration: const InputDecoration(
                    labelText: 'Search all saved orders, items, or stores...',
                    prefixIcon: Icon(LucideIcons.search, size: 17),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Recent Delivery Locations (updates nearest-store matching)
        if (recs.recentDeliveryLocations.isNotEmpty) ...[
          SystematicStaggerCard(
            index: 1,
            child: GlassCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(LucideIcons.mapPin, size: 16, color: BrandColors.emerald),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Recent Delivery Locations (Tap to Match Nearest Stores)',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final loc in recs.recentDeliveryLocations)
                        ChoiceChip(
                          label: Text(
                            '${loc.location.name} (${loc.useCount}×)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: _deliveryLocation.name == loc.location.name,
                          onSelected: (_) async {
                            setState(() => _deliveryLocation = loc.location);
                            await _loadRequestsOnly();
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Section 1: Same Item -> Preferred or Nearest Alternative Store
        if (filteredAltStores.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.store,
                  size: 16,
                  color: BrandColors.amber,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Same Item · Nearest or Preferred Store (${filteredAltStores.length})',
                    style: AppTheme.displayStyle(fontSize: 14.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (int i = 0; i < filteredAltStores.length; i++)
            SystematicStaggerCard(
              index: i + 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              filteredAltStores[i].itemName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          StatusBadge(
                            label: filteredAltStores[i].isNearestStore
                                ? 'NEAREST · ${filteredAltStores[i].distanceKm.toStringAsFixed(1)} km'
                                : 'ALT · ${filteredAltStores[i].distanceKm.toStringAsFixed(1)} km',
                            color: filteredAltStores[i].isNearestStore
                                ? BrandColors.emerald
                                : BrandColors.amber,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        filteredAltStores[i].recommendedStoreName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                          color: BrandColors.primary,
                        ),
                      ),
                      Text(
                        filteredAltStores[i].reason,
                        style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                      ),
                      const SizedBox(height: 10),
                      SystematicPressScale(
                        onTap: () =>
                            _applySameItemAlternativeStore(filteredAltStores[i]),
                        child: FilledButton.tonalIcon(
                          onPressed: () =>
                              _applySameItemAlternativeStore(filteredAltStores[i]),
                          icon: const Icon(LucideIcons.shoppingBag, size: 15),
                          label: Text(
                            'Order at ${filteredAltStores[i].recommendedStoreName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 6),
        ],

        // Section 2: Unlimited Saved Orders (Buy Again in 1 Tap)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Row(
            children: [
              const Icon(
                LucideIcons.history,
                size: 16,
                color: BrandColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Recent & Saved Orders · Buy Again (${filteredOrders.length})',
                  style: AppTheme.displayStyle(fontSize: 14.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        for (int i = 0; i < filteredOrders.length; i++)
          SystematicStaggerCard(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            filteredOrders[i].storeName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: filteredOrders[i].orderCount > 1
                              ? 'ORDERED ${filteredOrders[i].orderCount}×'
                              : '${filteredOrders[i].distanceFromRefKm.toStringAsFixed(1)} km',
                          color: BrandColors.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      filteredOrders[i].itemsSummary,
                      style: const TextStyle(fontSize: 12.5, height: 1.35),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Deliver to: ${filteredOrders[i].deliveryLocation.name} · ${filteredOrders[i].paymentMethod.toUpperCase()}',
                      style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SystematicPressScale(
                          onTap: () => _applyBuyAgainOrder(filteredOrders[i]),
                          child: FilledButton.icon(
                            onPressed: () =>
                                _applyBuyAgainOrder(filteredOrders[i]),
                            icon: const Icon(LucideIcons.repeat, size: 15),
                            label: const Text('Buy Again'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveOrderView(PasugoRequest? order) {
    if (order == null) {
      return GlassCard(
        child: Column(
          children: [
            const Icon(
              Icons.shopping_basket_outlined,
              size: 42,
              color: BrandColors.primary,
            ),
            const SizedBox(height: 10),
            Text(
              'No Active Pa-Sugo Errand',
              style: AppTheme.displayStyle(fontSize: 16),
            ),
            const SizedBox(height: 4),
            const Text(
              'Create a new buy-and-deliver request and a nearby verified rider will shop for you.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => setState(() => _viewMode = 'compose'),
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
              label: const Text('Create Pa-Sugo Request'),
            ),
          ],
        ),
      );
    }

    final pendingSubs = order.substitutions
        .where((s) => s.status == 'pending')
        .toList();
    final canCancel = const [
      'pending_request',
      'searching_for_rider',
      'rider_assigned',
      'rider_heading_to_store',
      'arrived_at_store',
    ].contains(order.status);
    final canConfirmDelivery =
        order.status == 'delivered' || order.status == 'arrived_at_customer';

    const stages = [
      'searching_for_rider',
      'rider_assigned',
      'rider_heading_to_store',
      'arrived_at_store',
      'purchasing_items',
      'purchase_completed',
      'heading_to_delivery',
      'arrived_at_customer',
      'delivered',
      'completed',
    ];
    final currentStageIdx = stages.indexOf(
      order.status == 'waiting_for_customer_approval'
          ? 'purchasing_items'
          : order.status,
    );
    final progress = currentStageIdx < 0
        ? 0.1
        : ((currentStageIdx + 1) / stages.length).clamp(0.1, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live Map tracking store -> delivery
        InteractiveTagoloanMap(
          pickup: order.storeLocation,
          destination: order.deliveryLocation,
          routeDistanceKm: order.distanceKm,
          trackingStatus: order.status,
          assignedRiderLabel: order.riderName,
          riders: [
            if (order.riderLocation != null && order.riderId != null)
              MapMarkerRider(
                id: order.riderId!,
                label: order.riderName ?? 'Assigned Rider',
                mapX: order.riderLocation!.mapX,
                mapY: order.riderLocation!.mapY,
                lat: order.riderLocation!.lat,
                lng: order.riderLocation!.lng,
                isOnline: true,
                isAssigned: true,
                vehicleSlug: 'motorcycle',
              ),
          ],
          height: AppResponsive.adaptiveMapHeight(context, minHeight: 195),
          title: 'Pa-Sugo Live Map · ${order.storeName}',
        ),
        const SizedBox(height: 12),

        // Status & Progress Card
        GlassCard(
          padding: const EdgeInsets.all(16),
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
                          order.storeName,
                          style: AppTheme.displayStyle(fontSize: 16.5),
                        ),
                        Text(
                          '${order.id} · ${order.category} · ${order.serviceMode.toUpperCase()}',
                          style: AppTheme.monoStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _statusColor(order.status).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      PasugoRequest.statusLabel(order.status),
                      style: TextStyle(
                        color: _statusColor(order.status),
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: _statusColor(order.status),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.storefront_rounded,
                    size: 16,
                    color: BrandColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Buy at: ${order.storeLocation.name} (${order.storeLocation.district})',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: BrandColors.emerald,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Deliver to: ${order.deliveryLocation.name} · ${order.distanceKm.toStringAsFixed(1)} km',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
              if (order.riderName != null) ...[
                const Divider(height: 18),
                Row(
                  children: [
                    BrandImage(
                      url: order.riderAvatarUrl ?? '',
                      width: 40,
                      height: 40,
                      borderRadius: BorderRadius.circular(12),
                      fallbackIcon: Icons.two_wheeler_rounded,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.riderName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            order.riderPhone ?? 'Verified Tagoloan Rider',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh Order',
                      visualDensity: VisualDensity.compact,
                      onPressed: _loadRequestsOnly,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                    ),
                    onPressed: () => openContextMessenger(
                      context,
                      api: widget.api,
                      wsEvents: widget.wsEvents,
                      session: widget.session,
                      contextType: 'pasugo',
                      contextId: order.id,
                      onSnack: widget.onSnack,
                    ),
                    icon: const Icon(Icons.chat_rounded, size: 16),
                    label: const Text('Message Rider in Messenger'),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Pending Substitution Approval Banner
        if (pendingSubs.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BrandColors.amber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: BrandColors.amber.withValues(alpha: 0.55),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: BrandColors.amber,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Action Required: Item Substitution Approval',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final sub in pendingSubs)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unavailable: ${sub.originalItemName}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: BrandColors.rose,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Rider Suggests: ${sub.proposedName} (${formatPhp(sub.proposedPrice)})',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        if (sub.notes.isNotEmpty)
                          Text(
                            sub.notes,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: _loading
                                  ? null
                                  : () => _respondSubstitution(
                                      order.id,
                                      sub.id,
                                      true,
                                    ),
                              icon: const Icon(Icons.check_rounded, size: 16),
                              label: const Text('Approve'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _loading
                                  ? null
                                  : () => _respondSubstitution(
                                      order.id,
                                      sub.id,
                                      false,
                                    ),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: BrandColors.rose,
                              ),
                              label: const Text('Reject'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],

        // Shopping List & Receipt Transparency Card
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Shopping List (${order.items.length} items)',
                style: AppTheme.displayStyle(fontSize: 15),
              ),
              const SizedBox(height: 8),
              for (final item in order.items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.quantity}x',
                        style: AppTheme.monoStyle(
                          fontSize: 12.5,
                          color: BrandColors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.variantSize.isNotEmpty
                                  ? '${item.name} (${item.variantSize})'
                                  : item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (item.instructions.isNotEmpty)
                              Text(
                                item.instructions,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatPhp(item.quantity * item.estimatedPrice),
                            style: AppTheme.monoStyle(fontSize: 12),
                          ),
                          Text(
                            item.status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: item.status == 'unavailable'
                                  ? BrandColors.rose
                                  : BrandColors.emerald,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              const Divider(height: 18),
              _feeLine(
                order.actualItemsCost != null
                    ? 'Actual Store Receipt Items'
                    : 'Estimated Items Cost',
                formatPhp(order.actualItemsCost ?? order.estimatedItemsCost),
                highlight: order.actualItemsCost != null,
              ),
              _feeLine('Pa-Sugo Service Fee (Locked)', formatPhp(order.serviceFee)),
              _feeLine('Delivery Fee (Locked)', formatPhp(order.deliveryFee)),
              if (order.additionalFee > 0)
                _feeLine(
                  'Group Errand Handling Fee',
                  formatPhp(order.additionalFee),
                ),
              const Divider(height: 14),
              _feeLine(
                order.finalTotal != null ? 'FINAL TOTAL DUE' : 'ESTIMATED TOTAL',
                formatPhp(order.finalTotal ?? order.estimatedTotal),
                bold: true,
              ),

              // Store Receipt Photo Viewer
              if (order.receipt != null) ...[
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => showImageInspectionDialog(
                    context,
                    title: 'Official Store Receipt',
                    subtitle:
                        '${order.receipt!.storeName} · Actual: ${formatPhp(order.receipt!.actualPurchaseAmount)}',
                    imageUrl: order.receipt!.receiptImageUrl,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: BrandColors.emerald.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: BrandColors.emerald.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: BrandImage(
                            url: order.receipt!.receiptImageUrl,
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                            fallbackIcon: Icons.receipt_long_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Store Receipt Uploaded',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                'Actual Purchase: ${formatPhp(order.receipt!.actualPurchaseAmount)} · Tap to inspect',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.zoom_in_rounded,
                          color: BrandColors.emerald,
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canConfirmDelivery)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: BrandColors.emerald,
                      ),
                      onPressed: _loading
                          ? null
                          : () => _confirmDelivery(order),
                      icon: const Icon(Icons.verified_rounded, size: 18),
                      label: const Text('Confirm Delivery & Complete Payment'),
                    ),
                  if (canCancel)
                    OutlinedButton.icon(
                      onPressed: _loading ? null : () => _cancelOrder(order),
                      icon: const Icon(
                        Icons.cancel_outlined,
                        size: 18,
                        color: BrandColors.rose,
                      ),
                      label: const Text('Cancel Request'),
                    ),
                ],
              ),
            ],
          ),
        ),

        // In-App Customer <-> Rider Chat
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 18,
                    color: BrandColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Order Chat (${order.messages.length})',
                    style: AppTheme.displayStyle(fontSize: 14.5),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (order.messages.isEmpty)
                const Text(
                  'Send store directions, brand clarifications, or delivery notes to your rider.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: order.messages.length,
                    itemBuilder: (_, i) {
                      final m = order.messages[i];
                      final isMe = m.senderId == widget.session.user.id;
                      return Align(
                        alignment: isMe
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? BrandColors.primary.withValues(alpha: 0.14)
                                : Colors.grey.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.senderName} (${m.senderRole})',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.grey,
                                ),
                              ),
                              Text(m.message, style: const TextStyle(fontSize: 12.5)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chatCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Message your Pa-Sugo rider...',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendChat(order.id),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sendingChat ? null : () => _sendChat(order.id),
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

  Widget _buildComposerView(bool compact) {
    final filteredStores = _stores.where((s) {
      if (_storeSearch.trim().isEmpty) return true;
      final q = _storeSearch.trim().toLowerCase();
      return s.name.toLowerCase().contains(q) ||
          s.category.toLowerCase().contains(q) ||
          s.barangay.toLowerCase().contains(q);
    }).toList();

    final categories = _config.permittedCategories.isNotEmpty
        ? _config.permittedCategories
        : const [
            'Food & Drinks',
            'Groceries',
            'Pharmacy & Medicine',
            'Bakery & Snacks',
            'Convenience Store',
            'Documents & Essentials',
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Mode, Category & Schedule
        GlassCard(
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. Errand Type & Store Directory',
                style: AppTheme.displayStyle(fontSize: 15.5),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Standard Pa-Sugo'),
                    selected: _serviceMode == 'standard',
                    onSelected: (_) =>
                        setState(() => _serviceMode = 'standard'),
                  ),
                  ChoiceChip(
                    label: Text(
                      'Group Pa-Sugo (+${formatPhp(_config.groupHandlingFee)})',
                    ),
                    selected: _serviceMode == 'group',
                    onSelected: (_) => setState(() => _serviceMode = 'group'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: categories.contains(_category)
                    ? _category
                    : categories.first,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Item Category (Permitted Goods Only)',
                  prefixIcon: Icon(Icons.category_rounded),
                ),
                items: categories
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Search Tagoloan Stores & Restaurants',
                  hintText: 'Jollibee, 7-Eleven, Mercury Drug, Market...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (v) => setState(() => _storeSearch = v),
              ),
              if (filteredStores.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: filteredStores.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final store = filteredStores[i];
                      final selected = _selectedStoreId == store.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() {
                            _selectedStoreId = store.id;
                            _storeNameCtrl.text = store.name;
                            _storeLocation = store.toGeoPoint();
                            if (categories.contains(store.category)) {
                              _category = store.category;
                            }
                          });
                        },
                        child: Container(
                          width: 190,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: selected
                                ? BrandColors.primary.withValues(alpha: 0.14)
                                : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected
                                  ? BrandColors.primary
                                  : Colors.grey.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                store.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${store.category} · ${store.barangay}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                store.openHours,
                                style: AppTheme.monoStyle(
                                  fontSize: 10,
                                  color: BrandColors.emerald,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _storeNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Store / Restaurant Name (or manual entry)',
                  prefixIcon: Icon(Icons.storefront_rounded),
                ),
                onChanged: (_) => _selectedStoreId = null,
              ),
              if (widget.locations.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: widget.locations.any(
                    (l) => l.name == _storeLocation.name,
                  )
                      ? _storeLocation.name
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Store Area / Landmark Pin',
                    prefixIcon: Icon(Icons.pin_drop_rounded),
                  ),
                  hint: Text(
                    _storeLocation.name,
                    overflow: TextOverflow.ellipsis,
                  ),
                  items: widget.locations
                      .map(
                        (l) => DropdownMenuItem(
                          value: l.name,
                          child: Text(
                            '${l.name} (${l.district})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (name) {
                    final found = widget.locations
                        .where((l) => l.name == name)
                        .firstOrNull;
                    if (found != null) {
                      setState(() => _storeLocation = found);
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Multi-Item Shopping List
        GlassCard(
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '2. Items to Purchase (${_draftItems.length})',
                      style: AppTheme.displayStyle(fontSize: 15.5),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _openItemEditor(),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Add Item'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_draftItems.isEmpty)
                const Text(
                  'No items yet. Tap "Add Item" to build your shopping list.',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey),
                )
              else
                for (int i = 0; i < _draftItems.length; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.grey.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: BrandColors.primary.withValues(
                            alpha: 0.14,
                          ),
                          child: Text(
                            '${_draftItems[i].quantity}x',
                            style: AppTheme.monoStyle(
                              fontSize: 11,
                              color: BrandColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _draftItems[i].name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (_draftItems[i].variantSize.isNotEmpty)
                                Text(
                                  _draftItems[i].variantSize,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: BrandColors.primary,
                                  ),
                                ),
                              if (_draftItems[i].instructions.isNotEmpty)
                                Text(
                                  _draftItems[i].instructions,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              Text(
                                'Est. ${formatPhp(_draftItems[i].quantity * _draftItems[i].estimatedPrice)}',
                                style: AppTheme.monoStyle(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _openItemEditor(
                            existing: _draftItems[i],
                            index: i,
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              setState(() => _draftItems.removeAt(i)),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: BrandColors.rose,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Delivery Address, Schedule & Purchase Preferences
        GlassCard(
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '3. Delivery & Purchase Preferences',
                style: AppTheme.displayStyle(fontSize: 15.5),
              ),
              const SizedBox(height: 10),
              if (widget.locations.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: widget.locations.any(
                    (l) => l.name == _deliveryLocation.name,
                  )
                      ? _deliveryLocation.name
                      : widget.locations.first.name,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Delivery Address / Tagoloan Barangay',
                    prefixIcon: Icon(
                      Icons.home_rounded,
                      color: BrandColors.emerald,
                    ),
                  ),
                  items: widget.locations
                      .map(
                        (l) => DropdownMenuItem(
                          value: l.name,
                          child: Text(
                            '${l.name} (${l.district})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (name) {
                    final found = widget.locations
                        .where((l) => l.name == name)
                        .firstOrNull;
                    if (found != null) {
                      setState(() => _deliveryLocation = found);
                    }
                  },
                ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, c) {
                  final phoneField = TextField(
                    controller: _contactCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Contact Phone',
                      prefixIcon: Icon(Icons.phone_rounded),
                    ),
                  );
                  final budgetField = TextField(
                    controller: _maxBudgetCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Max Budget (₱)',
                      helperText: 'Limit ${formatPhp(_config.maxPurchaseLimit)}',
                    ),
                  );
                  if (c.maxWidth >= 360) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: phoneField),
                        const SizedBox(width: 10),
                        Expanded(child: budgetField),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      phoneField,
                      const SizedBox(height: 10),
                      budgetField,
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _deliveryInstructionsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Delivery Instructions / Gate / Landmark',
                  hintText: 'e.g. Call at blue gate near chapel',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Deliver Now'),
                    selected: _scheduledFor == null,
                    onSelected: (_) => setState(() => _scheduledFor = null),
                  ),
                  ChoiceChip(
                    label: const Text('In 30 min'),
                    selected: false,
                    onSelected: (_) => setState(
                      () => _scheduledFor = DateTime.now().add(
                        const Duration(minutes: 30),
                      ),
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.schedule_rounded, size: 16),
                    label: Text(
                      _scheduledFor == null
                          ? 'Schedule Time'
                          : 'Scheduled: ${_scheduledFor!.month}/${_scheduledFor!.day} ${_scheduledFor!.hour.toString().padLeft(2, '0')}:${_scheduledFor!.minute.toString().padLeft(2, '0')}',
                    ),
                    onPressed: _pickScheduleTime,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow rider to contact me for clarifications'),
                value: _allowRiderContact,
                onChanged: (v) => setState(() => _allowRiderContact = v),
              ),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow item substitutions if out of stock'),
                value: _allowSubstitutions,
                onChanged: (v) => setState(() => _allowSubstitutions = v),
              ),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Require my approval before buying alternatives',
                ),
                value: _requireApprovalForSubs,
                onChanged: (v) => setState(() => _requireApprovalForSubs = v),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final pm in const [
                    ('cash', 'Cash on Delivery'),
                    ('ewallet', 'E-Wallet'),
                    ('online', 'Online Pay'),
                  ])
                    ChoiceChip(
                      label: Text(pm.$2),
                      selected: _paymentMethod == pm.$1,
                      onSelected: (_) => setState(() => _paymentMethod = pm.$1),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 4. Transparent Cost Breakdown + Submit CTA
        GlassCard(
          padding: EdgeInsets.all(compact ? 14 : 16),
          borderColor: BrandColors.primary.withValues(alpha: 0.35),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '4. Estimated Cost Breakdown',
                style: AppTheme.displayStyle(fontSize: 15.5),
              ),
              const SizedBox(height: 4),
              const Text(
                'Final item total is based on the official store receipt uploaded by your rider. Service & delivery fees stay locked.',
                style: TextStyle(fontSize: 11.5, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              _feeLine(
                'Estimated Items Cost (${_draftItems.length} items)',
                formatPhp(_estimatedItemsSubtotal),
              ),
              _feeLine('Pa-Sugo Service Fee', formatPhp(_config.serviceFee)),
              _feeLine(
                'Delivery Fee (${_estimatedDistanceKm.toStringAsFixed(1)} km)',
                formatPhp(_estimatedDeliveryFee),
              ),
              if (_estimatedAdditionalFee > 0)
                _feeLine(
                  'Group Errand Handling Fee',
                  formatPhp(_estimatedAdditionalFee),
                ),
              const Divider(height: 16),
              _feeLine(
                'Estimated Total',
                formatPhp(_estimatedTotal),
                bold: true,
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _submitRequest,
                  icon: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.shopping_bag_rounded, size: 18),
                  label: Text(
                    _submitting
                        ? 'Submitting Pa-Sugo Request...'
                        : 'Submit Pa-Sugo Request (${formatPhp(_estimatedTotal)})',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryView() {
    if (_myRequests.isEmpty) {
      return const GlassCard(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'No Pa-Sugo orders yet. Your completed and active errands will appear here.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return Column(
      children: _myRequests.map((req) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: MobileTransactionCard(
            icon: LucideIcons.shoppingBag,
            accent: BrandColors.emerald,
            title: req.storeName,
            statusLabel: PasugoRequest.statusLabel(req.status),
            statusColor: _statusColor(req.status),
            routeOrDetail:
                '${req.items.length} item${req.items.length == 1 ? '' : 's'} → ${req.deliveryLocation.name}',
            metaLine:
                '${req.id} · ${req.riderName != null ? 'Rider: ${req.riderName}' : 'Unassigned'}',
            amountLabel: formatPhp(req.finalTotal ?? req.estimatedTotal),
            amountSublabel: req.finalTotal != null ? 'Final Total' : 'Est. Total',
            actions: [
              if (req.isActive)
                FilledButton.tonalIcon(
                  onPressed: () => setState(() => _viewMode = 'active'),
                  icon: const Icon(LucideIcons.navigation, size: 15),
                  label: const Text('Track Live'),
                ),
              if (req.receipt != null)
                OutlinedButton.icon(
                  onPressed: () => showImageInspectionDialog(
                    context,
                    title: 'Store Receipt (${req.id})',
                    subtitle:
                        'Actual Purchase: ${formatPhp(req.receipt!.actualPurchaseAmount)}',
                    imageUrl: req.receipt!.receiptImageUrl,
                  ),
                  icon: const Icon(Icons.receipt_long_rounded, size: 15),
                  label: const Text('View Receipt'),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _feeLine(
    String label,
    String value, {
    bool bold = false,
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: bold ? 13.5 : 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                color: highlight ? BrandColors.emerald : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: AppTheme.monoStyle(
              fontSize: bold ? 15 : 12.5,
              color: bold
                  ? BrandColors.primary
                  : (highlight ? BrandColors.emerald : null),
            ),
          ),
        ],
      ),
    );
  }
}

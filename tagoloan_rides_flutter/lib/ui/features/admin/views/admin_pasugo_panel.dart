import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../domain/use_cases/pricing_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/photo_upload_helper.dart';
import '../widgets/admin_table_kit.dart';

/// Dedicated Admin Pa-Sugo (Buy & Deliver) Operations, Receipt Audit & Policy panel.
/// Built exclusively with `admin_table_kit.dart` for clean, full-width, clickable tables.
class AdminPasugoPanel extends StatefulWidget {
  const AdminPasugoPanel({
    super.key,
    required this.api,
    required this.overview,
    required this.onRefresh,
    required this.onSnack,
  });

  final ApiClient api;
  final AdminPasugoOverview? overview;
  final Future<void> Function() onRefresh;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<AdminPasugoPanel> createState() => _AdminPasugoPanelState();
}

class _AdminPasugoPanelState extends State<AdminPasugoPanel> {
  int _subTab = 0; // 0 = Orders & Receipts, 1 = Pricing & Policy Config
  String _statusFilter = 'all';
  String _searchQuery = '';
  bool _savingConfig = false;

  final _serviceFeeCtrl = TextEditingController();
  final _baseDeliveryCtrl = TextEditingController();
  final _perKmCtrl = TextEditingController();
  final _groupFeeCtrl = TextEditingController();
  final _maxLimitCtrl = TextEditingController();
  final _commissionCtrl = TextEditingController();
  final _categoriesCtrl = TextEditingController();
  bool _syncedConfig = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncConfigFields();
  }

  @override
  void didUpdateWidget(covariant AdminPasugoPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.overview?.config.updatedAt !=
        widget.overview?.config.updatedAt) {
      _syncedConfig = false;
      _syncConfigFields();
    }
  }

  void _syncConfigFields() {
    final cfg = widget.overview?.config;
    if (cfg == null || _syncedConfig) return;
    _serviceFeeCtrl.text = cfg.serviceFee.toString();
    _baseDeliveryCtrl.text = cfg.baseDeliveryFee.toString();
    _perKmCtrl.text = cfg.perKmDeliveryRate.toString();
    _groupFeeCtrl.text = cfg.groupHandlingFee.toString();
    _maxLimitCtrl.text = cfg.maxPurchaseLimit.toString();
    _commissionCtrl.text = cfg.riderCommissionPct.toString();
    _categoriesCtrl.text = cfg.permittedCategories.join(', ');
    _syncedConfig = true;
  }

  @override
  void dispose() {
    _serviceFeeCtrl.dispose();
    _baseDeliveryCtrl.dispose();
    _perKmCtrl.dispose();
    _groupFeeCtrl.dispose();
    _maxLimitCtrl.dispose();
    _commissionCtrl.dispose();
    _categoriesCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportPasugoCsv() async {
    try {
      final csv = await widget.api.adminExportPasugoCsv();
      if (!mounted) return;
      await showModernCrudModal<void>(
        context,
        title: 'Pa-Sugo Transaction Report (CSV)',
        subtitle: 'Complete buy-and-deliver ledger ready to export',
        icon: LucideIcons.fileSpreadsheet,
        accentColor: BrandColors.emerald,
        primaryLabel: 'Copy CSV',
        primaryIcon: LucideIcons.copy,
        cancelLabel: 'Close',
        maxWidth: 660,
        onPrimary: (_) async {
          await Clipboard.setData(ClipboardData(text: csv));
          widget.onSnack('Pa-Sugo CSV report copied to clipboard!');
        },
        bodyBuilder: (_, _) => SelectableText(
          csv,
          style: AppTheme.monoStyle(fontSize: 11.5),
        ),
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    }
  }

  Future<void> _verifyReceipt(
    PasugoRequest req, {
    required bool verified,
    required bool discrepancyFlagged,
  }) async {
    try {
      await widget.api.adminVerifyPasugoReceipt(
        req.id,
        verified: verified,
        discrepancyFlagged: discrepancyFlagged,
        adminNotes: discrepancyFlagged
            ? 'Flagged by Admin for receipt discrepancy review.'
            : 'Receipt verified against store purchase amount.',
      );
      await widget.onRefresh();
      widget.onSnack(
        discrepancyFlagged
            ? 'Receipt for ${req.id} flagged for discrepancy review.'
            : 'Receipt for ${req.id} verified!',
      );
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    }
  }

  Future<void> _refundOrder(PasugoRequest req) async {
    final notesCtrl = TextEditingController(
      text: 'Approved Admin refund for Pa-Sugo order.',
    );
    final confirmed = await showModernCrudModal<bool>(
      context,
      title: 'Refund Pa-Sugo ${req.id}?',
      subtitle: '${req.storeName} · ${formatPhp(req.finalTotal ?? req.estimatedTotal)}',
      icon: LucideIcons.rotateCcw,
      accentColor: BrandColors.rose,
      primaryLabel: 'Process Refund',
      primaryIcon: LucideIcons.check,
      primaryColor: BrandColors.rose,
      primaryResult: true,
      maxWidth: 460,
      bodyBuilder: (_, _) => TextField(
        controller: notesCtrl,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Refund Resolution Notes',
          prefixIcon: Icon(LucideIcons.fileText, size: 18),
        ),
      ),
    );
    final notes = notesCtrl.text.trim();
    notesCtrl.dispose();
    if (confirmed != true || !mounted) return;
    try {
      await widget.api.adminRefundPasugoRequest(req.id, notes: notes);
      await widget.onRefresh();
      widget.onSnack('Refund processed for ${req.id}.');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    }
  }

  Future<void> _saveConfig() async {
    setState(() => _savingConfig = true);
    try {
      await widget.api.adminUpdatePasugoConfig({
        'serviceFee': double.tryParse(_serviceFeeCtrl.text.trim()) ?? 35,
        'baseDeliveryFee': double.tryParse(_baseDeliveryCtrl.text.trim()) ?? 25,
        'perKmDeliveryRate': double.tryParse(_perKmCtrl.text.trim()) ?? 10,
        'groupHandlingFee': double.tryParse(_groupFeeCtrl.text.trim()) ?? 20,
        'maxPurchaseLimit': double.tryParse(_maxLimitCtrl.text.trim()) ?? 3000,
        'riderCommissionPct':
            double.tryParse(_commissionCtrl.text.trim()) ?? 15,
        'permittedCategories': _categoriesCtrl.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(),
      });
      await widget.onRefresh();
      widget.onSnack('Pa-Sugo pricing & policy configuration saved!');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingConfig = false);
    }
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
          title: 'Pa-Sugo Buy & Deliver Operations',
          subtitle:
              'Monitor errand orders, inspect uploaded store receipts, resolve disputes, and manage service fees & spending limits.',
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.shopping_bag_rounded, size: 16),
                    label: Text('Orders & Receipts'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.tune_rounded, size: 16),
                    label: Text('Fees & Policy'),
                  ),
                ],
                selected: {_subTab},
                onSelectionChanged: (s) => setState(() => _subTab = s.first),
              ),
              FilledButton.tonalIcon(
                onPressed: _exportPasugoCsv,
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Pa-Sugo CSV'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        AdminSummaryStrip(
          items: [
            (
              label: 'Total Pa-Sugo Orders',
              value: '${ov.totalRequests}',
              icon: Icons.shopping_bag_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Active Errands',
              value: '${ov.activeRequests}',
              icon: Icons.two_wheeler_rounded,
              color: BrandColors.amber,
            ),
            (
              label: 'Completed Volume',
              value: formatPhp(ov.totalVolume),
              icon: Icons.payments_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Receipt Discrepancies',
              value: '${ov.discrepancies}',
              icon: Icons.flag_rounded,
              color: ov.discrepancies > 0 ? BrandColors.rose : BrandColors.violet,
            ),
          ],
        ),
        const SizedBox(height: 18),

        if (_subTab == 0) _buildOrdersTable(ov) else _buildConfigPanel(ov),
      ],
    );
  }

  Widget _buildOrdersTable(AdminPasugoOverview ov) {
    final filtered = ov.requests.where((r) {
      if (_statusFilter != 'all' && r.status != _statusFilter) return false;
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final hay =
            '${r.id} ${r.storeName} ${r.customerName ?? ''} ${r.riderName ?? ''} ${r.deliveryLocation.name} ${r.deliveryLocation.district}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return AdminDataTableCard(
      title: 'Pa-Sugo Errand Monitoring & Receipt Audit',
      subtitle:
          'Click any order row to inspect requested items, zoom receipts, verify/flag discrepancies, or issue refunds.',
      icon: Icons.receipt_long_rounded,
      countLabel: '${filtered.length} orders',
      minTableWidth: 1120,
      onRowTap: (idx) {
        if (idx < filtered.length) _openPasugoOrderModal(filtered[idx]);
      },
      toolbar: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 220,
            child: TextField(
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search store, rider, barangay...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          DropdownButton<String>(
            value: _statusFilter,
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All Statuses')),
              DropdownMenuItem(
                value: 'searching_for_rider',
                child: Text('Searching'),
              ),
              DropdownMenuItem(
                value: 'purchasing_items',
                child: Text('Purchasing'),
              ),
              DropdownMenuItem(
                value: 'waiting_for_customer_approval',
                child: Text('Awaiting Approval'),
              ),
              DropdownMenuItem(
                value: 'heading_to_delivery',
                child: Text('Delivering'),
              ),
              DropdownMenuItem(value: 'delivered', child: Text('Delivered')),
              DropdownMenuItem(value: 'completed', child: Text('Completed')),
              DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
              DropdownMenuItem(value: 'refunded', child: Text('Refunded')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _statusFilter = v);
            },
          ),
        ],
      ),
      columns: const [
        'Order ID',
        'Store & Items',
        'Customer & Barangay',
        'Assigned Rider',
        'Est. vs Actual',
        'Receipt Audit',
        'Status',
        'Actions',
      ],
      rows: filtered.map((req) {
        final rec = req.receipt;
        return [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(req.id, style: AppTheme.monoStyle(fontSize: 12)),
              Text(
                formatAdminTimestamp(req.createdAt),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                req.storeName,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              Text(
                '${req.items.length} items · ${req.category}',
                style: const TextStyle(fontSize: 11.5, color: Colors.grey),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                req.customerName ?? req.customerId,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              Text(
                req.deliveryLocation.district,
                style: const TextStyle(fontSize: 11.5, color: Colors.grey),
              ),
            ],
          ),
          Text(
            req.riderName ?? 'Unassigned',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Est: ${formatPhp(req.estimatedTotal)}',
                style: AppTheme.monoStyle(fontSize: 11.5),
              ),
              Text(
                req.finalTotal != null
                    ? 'Final: ${formatPhp(req.finalTotal!)}'
                    : 'Fees: ${formatPhp(req.serviceFee + req.deliveryFee + req.additionalFee)}',
                style: AppTheme.monoStyle(
                  fontSize: 11.5,
                  color: req.finalTotal != null
                      ? BrandColors.emerald
                      : Colors.grey,
                ),
              ),
            ],
          ),
          if (rec == null)
            const Text(
              'No receipt yet',
              style: TextStyle(fontSize: 11.5, color: Colors.grey),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => showImageInspectionDialog(
                    context,
                    title: 'Receipt · ${req.id}',
                    subtitle:
                        '${rec.storeName} · Actual: ${formatPhp(rec.actualPurchaseAmount)}',
                    imageUrl: rec.receiptImageUrl,
                    actionButton: FilledButton(
                      onPressed: () async {
                        final nav = Navigator.of(context);
                        await _verifyReceipt(
                          req,
                          verified: true,
                          discrepancyFlagged: false,
                        );
                        if (mounted) nav.pop();
                      },
                      child: const Text('Verify Receipt'),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: BrandImage(
                      url: rec.receiptImageUrl,
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                      fallbackIcon: Icons.receipt_long_rounded,
                    ),
                  ),
                ),
                AdminPillBadge(
                  label: rec.discrepancyFlagged
                      ? 'FLAGGED'
                      : (rec.verifiedByAdmin ? 'VERIFIED' : 'PENDING'),
                  color: rec.discrepancyFlagged
                      ? BrandColors.rose
                      : (rec.verifiedByAdmin
                            ? BrandColors.emerald
                            : BrandColors.amber),
                ),
              ],
            ),
          AdminPillBadge(label: PasugoRequest.statusLabel(req.status)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (rec != null && !rec.verifiedByAdmin)
                FilledButton(
                  onPressed: () => _verifyReceipt(
                    req,
                    verified: true,
                    discrepancyFlagged: false,
                  ),
                  child: const Text('Verify'),
                ),
              if (rec != null && !rec.discrepancyFlagged)
                OutlinedButton(
                  onPressed: () => _verifyReceipt(
                    req,
                    verified: false,
                    discrepancyFlagged: true,
                  ),
                  child: const Text('Flag'),
                ),
              if (req.status != 'refunded' && req.status != 'cancelled')
                OutlinedButton(
                  onPressed: () => _refundOrder(req),
                  child: const Text('Refund'),
                ),
            ],
          ),
        ];
      }).toList(),
      emptyTitle: 'No Pa-Sugo orders matching filter',
      emptySubtitle:
          'When passengers submit Buy & Deliver errands, they will stream here live.',
    );
  }

  Widget _buildConfigPanel(AdminPasugoOverview ov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSurfacePanel(
          title: 'Pa-Sugo Pricing, Spending Cap & Permitted Goods Policy',
          subtitle:
              'Changes immediately govern new Pa-Sugo requests across Passenger and Rider portals.',
          icon: Icons.tune_rounded,
          trailing: FilledButton.icon(
            onPressed: _savingConfig ? null : _saveConfig,
            icon: _savingConfig
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_rounded, size: 16),
            label: const Text('Save Policy'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _field('Service Fee (₱)', _serviceFeeCtrl),
                  _field('Base Delivery Fee (₱)', _baseDeliveryCtrl),
                  _field('Per-Km Delivery Rate (₱)', _perKmCtrl),
                  _field('Group Handling Fee (₱)', _groupFeeCtrl),
                  _field('Max Purchase Limit (₱)', _maxLimitCtrl),
                  _field('Platform Commission (%)', _commissionCtrl),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _categoriesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Permitted Item Categories (comma-separated)',
                  helperText:
                      'Illegal/dangerous items remain automatically blocked by keyword safety guardrails.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Tagoloan Partner & Directory Stores',
          subtitle: 'Click any store row to view full location, hours, and coordinates.',
          icon: Icons.storefront_rounded,
          countLabel: '${ov.stores.length} stores',
          onRowTap: (idx) {
            if (idx < ov.stores.length) _openPasugoStoreModal(ov.stores[idx]);
          },
          columns: const [
            'Store Name',
            'Category',
            'Barangay',
            'Address',
            'Hours',
            'Status',
          ],
          rows: ov.stores
              .map(
                (s) => [
                  Text(
                    s.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(s.category),
                  Text(s.barangay),
                  Text(s.address, style: const TextStyle(fontSize: 12)),
                  Text(s.openHours, style: AppTheme.monoStyle(fontSize: 11.5)),
                  AdminPillBadge(label: s.active ? 'ACTIVE' : 'INACTIVE'),
                ],
              )
              .toList(),
        ),
      ],
    );
  }

  void _openPasugoOrderModal(PasugoRequest req) {
    final rec = req.receipt;
    showAdminRecordModal(
      context,
      title: '${req.storeName} · ${req.id}',
      subtitle:
          '${req.category} · ${req.items.length} item(s) · ${formatAdminTimestamp(req.createdAt)}',
      statusBadge: PasugoRequest.statusLabel(req.status),
      icon: Icons.shopping_bag_rounded,
      accentColor: BrandColors.emerald,
      fields: [
        AdminDetailField(
          label: 'Customer',
          value: req.customerName ?? req.customerId,
        ),
        AdminDetailField(
          label: 'Assigned Rider',
          value: req.riderName ?? 'Unassigned',
        ),
        AdminDetailField(
          label: 'Delivery Location',
          value:
              '${req.deliveryLocation.name} · ${req.deliveryLocation.district}',
          fullWidth: true,
        ),
        AdminDetailField(
          label: 'Estimated Total',
          value: formatPhp(req.estimatedTotal),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Final / Actual Total',
          value: req.finalTotal != null
              ? formatPhp(req.finalTotal!)
              : 'Pending purchase',
          monospace: true,
          valueColor: req.finalTotal != null ? BrandColors.emerald : null,
        ),
        AdminDetailField(
          label: 'Service + Delivery Fees',
          value: formatPhp(req.serviceFee + req.deliveryFee + req.additionalFee),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Payment Method',
          value: req.paymentMethod.toUpperCase(),
        ),
      ],
      customBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'REQUESTED ITEMS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          for (final it in req.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${it.quantity}× ${it.name}${it.variantSize.isNotEmpty ? ' (${it.variantSize})' : ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    formatPhp(it.estimatedPrice * it.quantity),
                    style: AppTheme.monoStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          if (rec != null) ...[
            const SizedBox(height: 12),
            const Text(
              'UPLOADED STORE RECEIPT (CLICK TO ZOOM)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => showImageInspectionDialog(
                context,
                title: 'Receipt · ${req.id}',
                subtitle:
                    '${rec.storeName} · Actual: ${formatPhp(rec.actualPurchaseAmount)}',
                imageUrl: rec.receiptImageUrl,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: BrandImage(
                  url: rec.receiptImageUrl,
                  width: double.infinity,
                  height: 180,
                  borderRadius: BorderRadius.circular(14),
                  fallbackIcon: Icons.receipt_long_rounded,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (rec != null && !rec.verifiedByAdmin)
          AdminModalAction(
            label: 'Verify Receipt',
            icon: Icons.verified_rounded,
            tone: AdminModalActionTone.success,
            onPressed: () => _verifyReceipt(
              req,
              verified: true,
              discrepancyFlagged: false,
            ),
          ),
        if (rec != null && !rec.discrepancyFlagged)
          AdminModalAction(
            label: 'Flag Discrepancy',
            icon: Icons.flag_rounded,
            tone: AdminModalActionTone.warning,
            onPressed: () => _verifyReceipt(
              req,
              verified: false,
              discrepancyFlagged: true,
            ),
          ),
        if (req.status != 'refunded' && req.status != 'cancelled')
          AdminModalAction(
            label: 'Refund Order',
            icon: Icons.currency_exchange_rounded,
            tone: AdminModalActionTone.danger,
            onPressed: () => _refundOrder(req),
          ),
      ],
    );
  }

  void _openPasugoStoreModal(PasugoStore s) {
    showAdminRecordModal(
      context,
      title: s.name,
      subtitle: '${s.category} · Brgy. ${s.barangay}',
      statusBadge: s.active ? 'ACTIVE' : 'INACTIVE',
      icon: Icons.storefront_rounded,
      accentColor: BrandColors.primary,
      fields: [
        AdminDetailField(label: 'Store ID', value: s.id, monospace: true),
        AdminDetailField(label: 'Category', value: s.category),
        AdminDetailField(label: 'Barangay', value: s.barangay),
        AdminDetailField(label: 'Operating Hours', value: s.openHours, monospace: true),
        AdminDetailField(label: 'Full Address', value: s.address, fullWidth: true),
        AdminDetailField(
          label: 'GPS Coordinates',
          value: '${s.lat.toStringAsFixed(5)}, ${s.lng.toStringAsFixed(5)}',
          monospace: true,
          fullWidth: true,
        ),
      ],
    );
  }

  Widget _field(String label, TextEditingController ctrl) {
    return SizedBox(
      width: 210,
      child: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}

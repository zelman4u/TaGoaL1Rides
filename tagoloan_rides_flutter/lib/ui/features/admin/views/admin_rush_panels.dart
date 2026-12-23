import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/rush_models.dart';
import '../../../../data/services/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../widgets/admin_table_kit.dart';

/// Complete Tagoloan Rush Admin Command Center Modules:
/// - Service Requests (Community Board & BOOKED Audit)
/// - Habal-habal Terminals Directory (Verified / Unverified / Coordinate-Validated CRUD)
/// - Barangays & Service Coverage (10 Tagoloan Barangays, Independent Per-Service Toggles)
/// - Pricing & Policies (Pending Configuration vs Confirmed + Change History)
/// - Announcements (All / Customers / Riders)
/// - Research & Verification Records (VERIFIED / PARTIALLY VERIFIED / UNVERIFIED / FOR ADMIN CONFIRMATION)
class AdminRushModulesPanel extends StatelessWidget {
  const AdminRushModulesPanel({
    super.key,
    required this.section,
    required this.api,
    required this.overview,
    required this.onRefresh,
    required this.onSnack,
  });

  /// 'requests' | 'terminals' | 'barangays' | 'coverage' | 'policies' | 'announcements' | 'research'
  final String section;
  final ApiClient api;
  final RushAdminOverview? overview;
  final Future<void> Function() onRefresh;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  Widget build(BuildContext context) {
    final data = overview;
    if (data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    switch (section) {
      case 'requests':
        return _buildServiceRequests(context, data);
      case 'terminals':
        return _buildTerminals(context, data);
      case 'barangays':
        return _buildBarangays(context, data);
      case 'coverage':
        return _buildServiceCoverage(context, data);
      case 'policies':
        return _buildFarePolicies(context, data);
      case 'announcements':
        return _buildAnnouncements(context, data);
      case 'research':
        return _buildResearchRecords(context, data);
      default:
        return _buildServiceRequests(context, data);
    }
  }

  Widget _buildServiceRequests(BuildContext context, RushAdminOverview data) {
    return AdminDataTableCard(
      title: 'Community Service Requests (Customer-Choice Board)',
      subtitle:
          'Monitor open Pasakay, Pasugo, Pasa-Buy & Pick-Up requests, rider responses, anonymous audit records, and BOOKED confirmations',
      countLabel: '${data.serviceRequests.length} requests',
      columns: const [
        'Request & Service',
        'Customer (Audit)',
        'Route',
        'Responses',
        'Status',
      ],
      onRowTap: (idx) {
        final req = data.serviceRequests[idx];
        showAdminRecordModal(
          context,
          title: req.title,
          subtitle:
              '${RushServiceRequest.serviceLabel(req.serviceType)} · ${req.id}',
          statusBadge: req.status,
          fields: [
            AdminDetailField(
              label: 'Customer (Admin Audit)',
              value:
                  '${req.customerDisplayName}${req.isAnonymous ? ' (Posted Anonymously)' : ''}',
            ),
            AdminDetailField(
              label: 'Pickup',
              value: '${req.pickupBarangay} — ${req.pickupLocation}',
            ),
            AdminDetailField(
              label: 'Destination',
              value: '${req.destinationBarangay} — ${req.destinationLocation}',
            ),
            AdminDetailField(
              label: 'Selected Rider',
              value: req.selectedRiderName ?? 'Not yet selected by customer',
            ),
            AdminDetailField(
              label: 'BOOKED Confirmation',
              value: req.bookedCommentText ?? 'Open for verified rider replies',
            ),
            AdminDetailField(
              label: 'Pricing Snapshot',
              value: req.agreedPricingSnapshot.isConfirmed
                  ? 'Confirmed Base ₱${req.agreedPricingSnapshot.baseFee!.toStringAsFixed(2)}'
                  : 'Pending Admin Configuration',
            ),
          ],
          actions: [
            if (req.status == 'open' || req.status == 'booked')
              AdminModalAction(
                label: 'Cancel Request',
                icon: LucideIcons.circleX,
                tone: AdminModalActionTone.danger,
                confirmTitle: 'Cancel "${req.title}"?',
                confirmMessage:
                    'This marks the service request as cancelled and logs the administrative action.',
                onPressed: () async {
                  await api.updateRushRequestStatus(
                    req.id,
                    status: 'cancelled',
                    note: 'Cancelled by Admin',
                  );
                  await onRefresh();
                  onSnack('Service request cancelled.');
                },
              ),
          ],
        );
      },
      rows: data.serviceRequests
          .map(
            (r) => [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    r.title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    RushServiceRequest.serviceLabel(r.serviceType),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ],
              ),
              Text(
                '${r.customerDisplayName}${r.isAnonymous ? ' (Anon)' : ''}',
              ),
              Text('${r.pickupBarangay} → ${r.destinationBarangay}'),
              Text('${r.responses.length} rider(s)'),
              AdminPillBadge(label: r.status),
            ],
          )
          .toList(),
      emptySubtitle: 'No Tagoloan Rush community requests posted yet.',
    );
  }

  Widget _buildTerminals(BuildContext context, RushAdminOverview data) {
    return AdminDataTableCard(
      title: 'Habal-habal & Transport Terminals Directory',
      subtitle:
          'Manage verified Tagoloan Rush waiting areas vs unverified leads. Unverified coordinates remain empty until verified.',
      countLabel: '${data.terminals.length} records',
      minTableWidth: 1180,
      toolbar: FilledButton.icon(
        onPressed: () => _openTerminalEditor(context, data),
        icon: const Icon(LucideIcons.plus, size: 15),
        label: const Text('Add Terminal'),
      ),
      columns: const [
        'Terminal Name',
        'Barangay',
        'Coordinates',
        'Affiliation',
        'Verification',
        'Status',
      ],
      onRowTap: (idx) {
        final t = data.terminals[idx];
        showAdminRecordModal(
          context,
          title: t.name,
          subtitle: '${t.barangayName} · ${t.transportType}',
          statusBadge: t.verificationStatus,
          fields: [
            AdminDetailField(label: 'Address', value: t.address),
            AdminDetailField(label: 'Landmark', value: t.landmark),
            AdminDetailField(
              label: 'Verified GPS Coordinates',
              value: t.hasVerifiedCoordinates
                  ? '${t.lat!.toStringAsFixed(6)}, ${t.lng!.toStringAsFixed(6)}'
                  : 'Empty (Unverified — not plotted on map)',
              monospace: true,
            ),
            AdminDetailField(
              label: 'Tagoloan Rush Affiliation',
              value: t.rushAffiliation.replaceAll('_', ' ').toUpperCase(),
            ),
            AdminDetailField(
              label: 'Operating Hours',
              value: t.operatingHours,
            ),
            AdminDetailField(
              label: 'Source & Last Verified',
              value: '${t.source} (${t.lastVerifiedDate})',
            ),
          ],
          actions: [
            AdminModalAction(
              label: 'Edit / Verify',
              icon: LucideIcons.pencil,
              tone: AdminModalActionTone.primary,
              closeOnComplete: true,
              onPressed: () async {
                await _openTerminalEditor(context, data, existing: t);
              },
            ),
            AdminModalAction(
              label: t.status == 'active' ? 'Deactivate' : 'Activate',
              icon: t.status == 'active'
                  ? LucideIcons.pauseCircle
                  : LucideIcons.playCircle,
              tone: AdminModalActionTone.warning,
              onPressed: () async {
                await api.adminUpdateTerminal(t.id, {
                  'status': t.status == 'active' ? 'inactive' : 'active',
                });
                await onRefresh();
                onSnack('Terminal status updated.');
              },
            ),
            AdminModalAction(
              label: 'Delete',
              icon: LucideIcons.trash2,
              tone: AdminModalActionTone.danger,
              confirmTitle: 'Delete ${t.name}?',
              confirmMessage: 'Permanently remove this terminal record.',
              onPressed: () async {
                await api.adminDeleteTerminal(t.id);
                await onRefresh();
                onSnack('Terminal deleted.');
              },
            ),
          ],
        );
      },
      rows: data.terminals
          .map(
            (t) => [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(t.transportType, style: const TextStyle(fontSize: 11)),
                ],
              ),
              Text(t.barangayName),
              Text(
                t.hasVerifiedCoordinates
                    ? '${t.lat!.toStringAsFixed(4)}, ${t.lng!.toStringAsFixed(4)}'
                    : 'Not verified',
                style: AppTheme.monoStyle(fontSize: 11.5),
              ),
              AdminPillBadge(label: t.rushAffiliation),
              AdminPillBadge(label: t.verificationStatus),
              AdminPillBadge(label: t.status),
            ],
          )
          .toList(),
    );
  }

  Future<void> _openTerminalEditor(
    BuildContext context,
    RushAdminOverview data, {
    TerminalRecord? existing,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');
    final landmarkCtrl = TextEditingController(text: existing?.landmark ?? '');
    final latCtrl = TextEditingController(
      text: existing?.lat != null ? existing!.lat.toString() : '',
    );
    final lngCtrl = TextEditingController(
      text: existing?.lng != null ? existing!.lng.toString() : '',
    );
    final hoursCtrl = TextEditingController(
      text: existing?.operatingHours ?? 'Pending confirmation',
    );
    final sourceCtrl = TextEditingController(
      text: existing?.source ?? 'Tagoloan Rush Admin Confirmation',
    );
    String brgyId = existing?.barangayId ??
        (data.barangays.isNotEmpty ? data.barangays.first.id : 'brgy_poblacion');
    String verStatus = existing?.verificationStatus ?? 'FOR ADMIN CONFIRMATION';
    String affiliation = existing?.rushAffiliation ?? 'unconfirmed';
    String status = existing?.status ?? 'inactive';

    await showModernCrudModal<void>(
      context,
      title: existing == null ? 'Add Habal-habal Terminal' : 'Edit Terminal',
      subtitle: 'Leave Latitude/Longitude empty if exact coordinates are unverified',
      icon: LucideIcons.mapPin,
      accentColor: BrandColors.primary,
      primaryLabel: 'Save Terminal',
      maxWidth: 560,
      validate: () {
        if (nameCtrl.text.trim().length < 2) {
          onSnack('Terminal name is required.', isError: true);
          return false;
        }
        return true;
      },
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(labelText: 'Terminal Name *'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: data.barangays.any((b) => b.id == brgyId)
                ? brgyId
                : data.barangays.first.id,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Assigned Barangay'),
            items: data.barangays
                .map(
                  (b) => DropdownMenuItem(value: b.id, child: Text(b.name)),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) setModalState(() => brgyId = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: addressCtrl,
            decoration: const InputDecoration(labelText: 'Physical Address'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: landmarkCtrl,
            decoration: const InputDecoration(labelText: 'Nearby Landmark'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: latCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Latitude (Optional)',
                    hintText: 'e.g. 8.5392',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: lngCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Longitude (Optional)',
                    hintText: 'e.g. 124.7541',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: verStatus,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Verification Status',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'VERIFIED', child: Text('VERIFIED')),
                    DropdownMenuItem(
                      value: 'PARTIALLY VERIFIED',
                      child: Text('PARTIALLY VERIFIED'),
                    ),
                    DropdownMenuItem(
                      value: 'UNVERIFIED',
                      child: Text('UNVERIFIED'),
                    ),
                    DropdownMenuItem(
                      value: 'FOR ADMIN CONFIRMATION',
                      child: Text('FOR ADMIN CONFIRMATION'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => verStatus = v);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: affiliation,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Rush Affiliation',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'confirmed',
                      child: Text('Confirmed Rush'),
                    ),
                    DropdownMenuItem(
                      value: 'unconfirmed',
                      child: Text('Unconfirmed'),
                    ),
                    DropdownMenuItem(
                      value: 'not_affiliated',
                      child: Text('Not Affiliated'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => affiliation = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: hoursCtrl,
                  decoration: const InputDecoration(labelText: 'Operating Hours'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(
                      value: 'inactive',
                      child: Text('Inactive'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setModalState(() => status = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: sourceCtrl,
            decoration: const InputDecoration(
              labelText: 'Verification Source',
            ),
          ),
        ],
      ),
      onPrimary: (_) async {
        final payload = <String, dynamic>{
          'name': nameCtrl.text.trim(),
          'barangayId': brgyId,
          'address': addressCtrl.text.trim(),
          'landmark': landmarkCtrl.text.trim(),
          'lat': latCtrl.text.trim().isEmpty ? null : double.tryParse(latCtrl.text.trim()),
          'lng': lngCtrl.text.trim().isEmpty ? null : double.tryParse(lngCtrl.text.trim()),
          'verificationStatus': verStatus,
          'rushAffiliation': affiliation,
          'operatingHours': hoursCtrl.text.trim(),
          'status': status,
          'source': sourceCtrl.text.trim(),
        };
        try {
          if (existing == null) {
            await api.adminCreateTerminal(payload);
            onSnack('Terminal added to directory.');
          } else {
            await api.adminUpdateTerminal(existing.id, payload);
            onSnack('Terminal updated.');
          }
          await onRefresh();
        } catch (e) {
          onSnack(e.toString(), isError: true);
        }
      },
    );

    nameCtrl.dispose();
    addressCtrl.dispose();
    landmarkCtrl.dispose();
    latCtrl.dispose();
    lngCtrl.dispose();
    hoursCtrl.dispose();
    sourceCtrl.dispose();
  }

  Widget _buildBarangays(BuildContext context, RushAdminOverview data) {
    return AdminDataTableCard(
      title: 'Tagoloan Official Barangays Directory (10 Barangays)',
      subtitle: 'Verified PhilAtlas 2020 Census & geographic center coordinates',
      countLabel: '${data.barangays.length} barangays',
      columns: const [
        'Barangay',
        'Coordinates',
        '2020 Population',
        'Source',
        'Verified',
      ],
      rows: data.barangays
          .map(
            (b) => [
              Text(b.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                '${b.lat.toStringAsFixed(4)}, ${b.lng.toStringAsFixed(4)}',
                style: AppTheme.monoStyle(fontSize: 12),
              ),
              Text(b.population2020.toString()),
              Text(b.source, maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(b.verifiedDate),
            ],
          )
          .toList(),
    );
  }

  Widget _buildServiceCoverage(BuildContext context, RushAdminOverview data) {
    return AdminDataTableCard(
      title: 'Per-Barangay Service Coverage Configuration',
      subtitle:
          'Independently activate or pause Pasakay, Pasugo, Pasa-Buy & Pick-Up per barangay (click any row to configure)',
      countLabel: '${data.serviceAreas.length} areas',
      minTableWidth: 1180,
      columns: const [
        'Barangay',
        'Overall',
        'Pasakay',
        'Pasugo',
        'Pasa-Buy',
        'Pick-Up',
      ],
      onRowTap: (idx) {
        final area = data.serviceAreas[idx];
        _openCoverageEditor(context, area);
      },
      rows: data.serviceAreas
          .map(
            (s) => [
              Text(
                s.barangayName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              AdminPillBadge(label: s.overallStatus),
              AdminPillBadge(label: s.services['pasakay'] ?? 'pending'),
              AdminPillBadge(label: s.services['pasugo'] ?? 'pending'),
              AdminPillBadge(label: s.services['pabili'] ?? 'pending'),
              AdminPillBadge(label: s.services['pickup'] ?? 'pending'),
            ],
          )
          .toList(),
    );
  }

  Future<void> _openCoverageEditor(
    BuildContext context,
    ServiceAreaRecord area,
  ) async {
    String overall = area.overallStatus;
    final services = Map<String, String>.from(area.services);
    final notesCtrl = TextEditingController(text: area.notes);

    const statusOptions = [
      DropdownMenuItem(value: 'active', child: Text('Active')),
      DropdownMenuItem(
        value: 'pending_confirmation',
        child: Text('Pending Confirmation'),
      ),
      DropdownMenuItem(
        value: 'temporarily_unavailable',
        child: Text('Temporarily Unavailable'),
      ),
    ];

    await showModernCrudModal<void>(
      context,
      title: 'Service Coverage · Brgy. ${area.barangayName}',
      subtitle: 'Configure each service independently for this barangay',
      icon: LucideIcons.map,
      accentColor: BrandColors.primary,
      primaryLabel: 'Save Coverage',
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: overall,
            decoration: const InputDecoration(labelText: 'Overall Area Status'),
            items: statusOptions,
            onChanged: (v) {
              if (v != null) setModalState(() => overall = v);
            },
          ),
          const SizedBox(height: 10),
          for (final svc in const [
            ('pasakay', 'Pasakay (Passenger Ride)'),
            ('pasugo', 'Pasugo (Send / Deliver)'),
            ('pabili', 'Pasa-Buy (Buy on Behalf)'),
            ('pickup', 'Pick-Up (Collect & Transport)'),
          ]) ...[
            DropdownButtonFormField<String>(
              initialValue: services[svc.$1] ?? 'pending_confirmation',
              decoration: InputDecoration(labelText: svc.$2),
              items: statusOptions,
              onChanged: (v) {
                if (v != null) setModalState(() => services[svc.$1] = v);
              },
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Coverage Notes'),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await api.adminUpdateServiceArea(area.barangayId, {
            'overallStatus': overall,
            'services': services,
            'notes': notesCtrl.text.trim(),
          });
          await onRefresh();
          onSnack('Updated Brgy. ${area.barangayName} service coverage.');
        } catch (e) {
          onSnack(e.toString(), isError: true);
        }
      },
    );
    notesCtrl.dispose();
  }

  Widget _buildFarePolicies(BuildContext context, RushAdminOverview data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminDataTableCard(
          title: 'Service Fare & Fee Policies (Policy-Gated)',
          subtitle:
              'Unconfirmed policies stay Pending Configuration and are never shown as official fares. Click a service to configure.',
          countLabel: '${data.farePolicies.length} services',
          minTableWidth: 1180,
          columns: const [
            'Service',
            'Policy Status',
            'Base Fee',
            'Per Km',
            'Cancellation',
            'Updated By',
          ],
          onRowTap: (idx) =>
              _openPolicyEditor(context, data.farePolicies[idx]),
          rows: data.farePolicies
              .map(
                (p) => [
                  Text(
                    p.label,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  AdminPillBadge(label: p.status),
                  Text(
                    p.baseFee != null
                        ? '₱${p.baseFee!.toStringAsFixed(2)}'
                        : 'Pending',
                    style: AppTheme.monoStyle(fontSize: 12),
                  ),
                  Text(
                    p.perKmRate != null
                        ? '₱${p.perKmRate!.toStringAsFixed(2)}'
                        : 'Pending',
                    style: AppTheme.monoStyle(fontSize: 12),
                  ),
                  Text(
                    p.cancellationFee != null
                        ? '₱${p.cancellationFee!.toStringAsFixed(2)}'
                        : 'Pending',
                    style: AppTheme.monoStyle(fontSize: 12),
                  ),
                  Text(p.updatedBy ?? 'Unconfigured'),
                ],
              )
              .toList(),
        ),
        const SizedBox(height: 14),
        AdminDataTableCard(
          title: 'Fare Policy Change Audit History',
          subtitle: 'Existing bookings retain their original agreed pricing snapshot',
          countLabel: '${data.farePolicyHistory.length} changes',
          columns: const ['Service', 'Transition', 'Actor', 'Timestamp'],
          rows: data.farePolicyHistory
              .map(
                (h) => [
                  Text(h.serviceType.toUpperCase()),
                  Text('${h.previousSummary} → ${h.nextSummary}'),
                  Text(h.actorName),
                  Text(h.timestamp.substring(0, 16).replaceFirst('T', ' ')),
                ],
              )
              .toList(),
          emptySubtitle: 'No fare policy changes recorded yet.',
        ),
      ],
    );
  }

  Future<void> _openPolicyEditor(
    BuildContext context,
    FarePolicyRecord policy,
  ) async {
    String status = policy.status;
    final baseCtrl = TextEditingController(
      text: policy.baseFee != null ? policy.baseFee!.toStringAsFixed(2) : '',
    );
    final kmCtrl = TextEditingController(
      text:
          policy.perKmRate != null ? policy.perKmRate!.toStringAsFixed(2) : '',
    );
    final waitCtrl = TextEditingController(
      text: policy.waitingChargePerMin != null
          ? policy.waitingChargePerMin!.toStringAsFixed(2)
          : '',
    );
    final cancelCtrl = TextEditingController(
      text: policy.cancellationFee != null
          ? policy.cancellationFee!.toStringAsFixed(2)
          : '',
    );
    final notesCtrl = TextEditingController(text: policy.notes);

    await showModernCrudModal<void>(
      context,
      title: 'Configure ${policy.label}',
      subtitle: 'Only mark Confirmed after Tagoloan Rush approves these rates',
      icon: LucideIcons.slidersHorizontal,
      accentColor: BrandColors.emerald,
      primaryLabel: 'Save Policy',
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: status,
            decoration: const InputDecoration(labelText: 'Policy Status'),
            items: const [
              DropdownMenuItem(
                value: 'pending_configuration',
                child: Text('Pending Configuration (Unconfirmed)'),
              ),
              DropdownMenuItem(
                value: 'confirmed',
                child: Text('Confirmed Official Rate'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setModalState(() => status = v);
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: baseCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Base Fee (₱)'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: kmCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Per Km (₱)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: waitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Waiting / Min (₱)',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: cancelCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Cancellation (₱)',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Policy Notes'),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await api.adminUpdateFarePolicy(policy.serviceType, {
            'status': status,
            'baseFee': baseCtrl.text.trim().isEmpty
                ? null
                : double.tryParse(baseCtrl.text.trim()),
            'perKmRate': kmCtrl.text.trim().isEmpty
                ? null
                : double.tryParse(kmCtrl.text.trim()),
            'waitingChargePerMin': waitCtrl.text.trim().isEmpty
                ? null
                : double.tryParse(waitCtrl.text.trim()),
            'cancellationFee': cancelCtrl.text.trim().isEmpty
                ? null
                : double.tryParse(cancelCtrl.text.trim()),
            'notes': notesCtrl.text.trim(),
          });
          await onRefresh();
          onSnack('Saved ${policy.label} policy.');
        } catch (e) {
          onSnack(e.toString(), isError: true);
        }
      },
    );

    baseCtrl.dispose();
    kmCtrl.dispose();
    waitCtrl.dispose();
    cancelCtrl.dispose();
    notesCtrl.dispose();
  }

  Widget _buildAnnouncements(BuildContext context, RushAdminOverview data) {
    return AdminDataTableCard(
      title: 'Official Tagoloan Rush Announcements',
      subtitle: 'Broadcast operational updates, safety notices, and service alerts',
      countLabel: '${data.announcements.length} posts',
      toolbar: FilledButton.icon(
        onPressed: () => _openAnnouncementEditor(context),
        icon: const Icon(LucideIcons.plus, size: 15),
        label: const Text('New Announcement'),
      ),
      columns: const ['Title', 'Audience', 'Pinned', 'Status', 'Author'],
      onRowTap: (idx) {
        final a = data.announcements[idx];
        showAdminRecordModal(
          context,
          title: a.title,
          subtitle: 'Audience: ${a.audience.toUpperCase()}',
          statusBadge: a.active ? 'active' : 'inactive',
          fields: [
            AdminDetailField(label: 'Message', value: a.body),
            AdminDetailField(label: 'Published By', value: a.createdByName),
          ],
          actions: [
            AdminModalAction(
              label: a.active ? 'Hide' : 'Publish',
              icon: LucideIcons.eye,
              tone: AdminModalActionTone.primary,
              onPressed: () async {
                await api.adminUpdateAnnouncement(a.id, {'active': !a.active});
                await onRefresh();
                onSnack('Announcement visibility updated.');
              },
            ),
            AdminModalAction(
              label: 'Delete',
              icon: LucideIcons.trash2,
              tone: AdminModalActionTone.danger,
              confirmTitle: 'Delete Announcement?',
              confirmMessage: 'Remove "${a.title}" permanently.',
              onPressed: () async {
                await api.adminDeleteAnnouncement(a.id);
                await onRefresh();
                onSnack('Announcement deleted.');
              },
            ),
          ],
        );
      },
      rows: data.announcements
          .map(
            (a) => [
              Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800)),
              AdminPillBadge(label: a.audience),
              Text(a.pinned ? 'Pinned' : 'Standard'),
              AdminPillBadge(label: a.active ? 'active' : 'inactive'),
              Text(a.createdByName),
            ],
          )
          .toList(),
    );
  }

  Future<void> _openAnnouncementEditor(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String audience = 'all';
    bool pinned = true;

    await showModernCrudModal<void>(
      context,
      title: 'Publish Announcement',
      subtitle: 'Delivered to selected Tagoloan Rush portals immediately',
      icon: LucideIcons.megaphone,
      accentColor: BrandColors.sky,
      primaryLabel: 'Publish Now',
      validate: () {
        if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) {
          onSnack('Title and message are required.', isError: true);
          return false;
        }
        return true;
      },
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: titleCtrl,
            decoration: const InputDecoration(labelText: 'Title *'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: bodyCtrl,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Announcement Body *'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: audience,
            decoration: const InputDecoration(labelText: 'Audience'),
            items: const [
              DropdownMenuItem(value: 'all', child: Text('All Users')),
              DropdownMenuItem(value: 'customers', child: Text('Customers Only')),
              DropdownMenuItem(value: 'riders', child: Text('Riders Only')),
            ],
            onChanged: (v) {
              if (v != null) setModalState(() => audience = v);
            },
          ),
          SwitchListTile(
            value: pinned,
            onChanged: (v) => setModalState(() => pinned = v),
            title: const Text('Pin to top of board'),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await api.adminCreateAnnouncement({
            'title': titleCtrl.text.trim(),
            'body': bodyCtrl.text.trim(),
            'audience': audience,
            'pinned': pinned,
            'active': true,
          });
          await onRefresh();
          onSnack('Announcement published.');
        } catch (e) {
          onSnack(e.toString(), isError: true);
        }
      },
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Widget _buildResearchRecords(BuildContext context, RushAdminOverview data) {
    return AdminDataTableCard(
      title: 'Research & Verification Records',
      subtitle:
          'Audit trail distinguishing VERIFIED, PARTIALLY VERIFIED, UNVERIFIED, and FOR ADMIN CONFIRMATION facts',
      countLabel: '${data.verificationSources.length} records',
      toolbar: FilledButton.icon(
        onPressed: () => _openResearchEditor(context),
        icon: const Icon(LucideIcons.plus, size: 15),
        label: const Text('Add Record'),
      ),
      columns: const ['Subject', 'Category', 'Status', 'Source', 'Checked'],
      onRowTap: (idx) {
        final r = data.verificationSources[idx];
        showAdminRecordModal(
          context,
          title: r.subject,
          subtitle: r.category.toUpperCase(),
          statusBadge: r.status,
          fields: [
            AdminDetailField(label: 'Summary', value: r.summary),
            AdminDetailField(label: 'Source Reference', value: r.sourceRef),
            AdminDetailField(label: 'Last Checked', value: r.lastCheckedDate),
            if (r.adminNotes.isNotEmpty)
              AdminDetailField(label: 'Admin Notes', value: r.adminNotes),
          ],
          actions: [
            AdminModalAction(
              label: 'Update Status / Notes',
              icon: LucideIcons.pencil,
              tone: AdminModalActionTone.primary,
              closeOnComplete: true,
              onPressed: () async => _openResearchEditor(context, existing: r),
            ),
          ],
        );
      },
      rows: data.verificationSources
          .map(
            (r) => [
              Text(
                r.subject,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              AdminPillBadge(label: r.category),
              AdminPillBadge(label: r.status),
              Text(r.sourceRef, maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(r.lastCheckedDate),
            ],
          )
          .toList(),
    );
  }

  Future<void> _openResearchEditor(
    BuildContext context, {
    VerificationSourceRecord? existing,
  }) async {
    final subjCtrl = TextEditingController(text: existing?.subject ?? '');
    final sumCtrl = TextEditingController(text: existing?.summary ?? '');
    final srcCtrl = TextEditingController(text: existing?.sourceRef ?? '');
    final notesCtrl = TextEditingController(text: existing?.adminNotes ?? '');
    String status = existing?.status ?? 'FOR ADMIN CONFIRMATION';
    String category = existing?.category ?? 'organization';

    await showModernCrudModal<void>(
      context,
      title: existing == null
          ? 'Add Verification Record'
          : 'Update Verification Record',
      subtitle: 'Never mark unverified facts as VERIFIED without reliable proof',
      icon: LucideIcons.fileCheck2,
      accentColor: BrandColors.primary,
      primaryLabel: 'Save Record',
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: subjCtrl,
            decoration: const InputDecoration(labelText: 'Subject *'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: status,
            decoration: const InputDecoration(labelText: 'Verification Status'),
            items: const [
              DropdownMenuItem(value: 'VERIFIED', child: Text('VERIFIED')),
              DropdownMenuItem(
                value: 'PARTIALLY VERIFIED',
                child: Text('PARTIALLY VERIFIED'),
              ),
              DropdownMenuItem(value: 'UNVERIFIED', child: Text('UNVERIFIED')),
              DropdownMenuItem(
                value: 'FOR ADMIN CONFIRMATION',
                child: Text('FOR ADMIN CONFIRMATION'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setModalState(() => status = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: sumCtrl,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Summary *'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: srcCtrl,
            decoration: const InputDecoration(labelText: 'Source Reference'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Admin Confirmation Notes'),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await api.adminUpsertVerificationSource({
            'subject': subjCtrl.text.trim(),
            'category': category,
            'status': status,
            'summary': sumCtrl.text.trim(),
            'sourceRef': srcCtrl.text.trim(),
            'adminNotes': notesCtrl.text.trim(),
          }, existingId: existing?.id);
          await onRefresh();
          onSnack('Verification record saved.');
        } catch (e) {
          onSnack(e.toString(), isError: true);
        }
      },
    );
    subjCtrl.dispose();
    sumCtrl.dispose();
    srcCtrl.dispose();
    notesCtrl.dispose();
  }
}

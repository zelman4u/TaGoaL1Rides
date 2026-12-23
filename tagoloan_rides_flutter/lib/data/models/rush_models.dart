import 'package:flutter/foundation.dart';

String _str(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

double _dbl(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

double? _dblNull(dynamic v) {
  if (v == null || v == '') return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int _intVal(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

bool _boolVal(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is String) return v.toLowerCase() == 'true';
  return fallback;
}

List<String> _strList(dynamic v) {
  if (v is List) return v.map((e) => e.toString()).toList();
  return const [];
}

@immutable
class BarangayRecord {
  const BarangayRecord({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.population2020,
    required this.source,
    required this.verifiedDate,
  });

  final String id;
  final String name;
  final double lat;
  final double lng;
  final int population2020;
  final String source;
  final String verifiedDate;

  factory BarangayRecord.fromJson(Map<String, dynamic> j) => BarangayRecord(
    id: _str(j['id']),
    name: _str(j['name']),
    lat: _dbl(j['lat']),
    lng: _dbl(j['lng']),
    population2020: _intVal(j['population2020']),
    source: _str(j['source']),
    verifiedDate: _str(j['verifiedDate']),
  );
}

@immutable
class TerminalRecord {
  const TerminalRecord({
    required this.id,
    required this.name,
    required this.category,
    required this.address,
    required this.barangayId,
    required this.barangayName,
    required this.landmark,
    this.lat,
    this.lng,
    required this.transportType,
    required this.isMotorcycleTerminal,
    required this.rushAffiliation,
    required this.serviceTypes,
    required this.operatingHours,
    required this.status,
    required this.verificationStatus,
    required this.source,
    required this.lastVerifiedDate,
    required this.assignedRiderIds,
    this.notes = '',
  });

  final String id;
  final String name;
  final String category;
  final String address;
  final String barangayId;
  final String barangayName;
  final String landmark;
  final double? lat;
  final double? lng;
  final String transportType;
  final bool isMotorcycleTerminal;
  final String rushAffiliation; // 'confirmed' | 'unconfirmed' | 'not_affiliated'
  final List<String> serviceTypes;
  final String operatingHours;
  final String status; // 'active' | 'inactive'
  final String verificationStatus; // VERIFIED | PARTIALLY VERIFIED | UNVERIFIED | FOR ADMIN CONFIRMATION
  final String source;
  final String lastVerifiedDate;
  final List<String> assignedRiderIds;
  final String notes;

  bool get hasVerifiedCoordinates => lat != null && lng != null;
  bool get isVerifiedRushTerminal =>
      verificationStatus == 'VERIFIED' &&
      rushAffiliation == 'confirmed' &&
      status == 'active';

  factory TerminalRecord.fromJson(Map<String, dynamic> j) => TerminalRecord(
    id: _str(j['id']),
    name: _str(j['name']),
    category: _str(j['category'], 'habal_habal'),
    address: _str(j['address']),
    barangayId: _str(j['barangayId']),
    barangayName: _str(j['barangayName']),
    landmark: _str(j['landmark']),
    lat: _dblNull(j['lat']),
    lng: _dblNull(j['lng']),
    transportType: _str(j['transportType']),
    isMotorcycleTerminal: _boolVal(j['isMotorcycleTerminal'], true),
    rushAffiliation: _str(j['rushAffiliation'], 'unconfirmed'),
    serviceTypes: _strList(j['serviceTypes']),
    operatingHours: _str(j['operatingHours'], 'Pending confirmation'),
    status: _str(j['status'], 'inactive'),
    verificationStatus: _str(j['verificationStatus'], 'UNVERIFIED'),
    source: _str(j['source']),
    lastVerifiedDate: _str(j['lastVerifiedDate']),
    assignedRiderIds: _strList(j['assignedRiderIds']),
    notes: _str(j['notes']),
  );
}

@immutable
class ServiceAreaRecord {
  const ServiceAreaRecord({
    required this.barangayId,
    required this.barangayName,
    required this.overallStatus,
    required this.services,
    required this.terminalIds,
    required this.notes,
    required this.updatedAt,
  });

  final String barangayId;
  final String barangayName;
  final String overallStatus; // 'pending_confirmation' | 'active' | 'temporarily_unavailable'
  final Map<String, String> services; // pasakay, pasugo, pabili, pickup
  final List<String> terminalIds;
  final String notes;
  final String updatedAt;

  factory ServiceAreaRecord.fromJson(Map<String, dynamic> j) {
    final rawSvc = (j['services'] as Map<String, dynamic>?) ?? const {};
    return ServiceAreaRecord(
      barangayId: _str(j['barangayId']),
      barangayName: _str(j['barangayName']),
      overallStatus: _str(j['overallStatus'], 'pending_confirmation'),
      services: {
        'pasakay': _str(rawSvc['pasakay'], 'pending_confirmation'),
        'pasugo': _str(rawSvc['pasugo'], 'pending_confirmation'),
        'pabili': _str(rawSvc['pabili'], 'pending_confirmation'),
        'pickup': _str(rawSvc['pickup'], 'pending_confirmation'),
      },
      terminalIds: _strList(j['terminalIds']),
      notes: _str(j['notes']),
      updatedAt: _str(j['updatedAt']),
    );
  }
}

@immutable
class FarePolicyRecord {
  const FarePolicyRecord({
    required this.serviceType,
    required this.label,
    required this.status,
    this.baseFee,
    this.perKmRate,
    this.waitingChargePerMin,
    this.cancellationFee,
    this.commissionPct,
    required this.paymentMethods,
    required this.notes,
    this.updatedBy,
    required this.updatedAt,
  });

  final String serviceType;
  final String label;
  final String status; // 'pending_configuration' | 'confirmed'
  final double? baseFee;
  final double? perKmRate;
  final double? waitingChargePerMin;
  final double? cancellationFee;
  final double? commissionPct;
  final List<String> paymentMethods;
  final String notes;
  final String? updatedBy;
  final String updatedAt;

  bool get isConfirmed => status == 'confirmed' && baseFee != null;

  factory FarePolicyRecord.fromJson(Map<String, dynamic> j) => FarePolicyRecord(
    serviceType: _str(j['serviceType']),
    label: _str(j['label']),
    status: _str(j['status'], 'pending_configuration'),
    baseFee: _dblNull(j['baseFee']),
    perKmRate: _dblNull(j['perKmRate']),
    waitingChargePerMin: _dblNull(j['waitingChargePerMin']),
    cancellationFee: _dblNull(j['cancellationFee']),
    commissionPct: _dblNull(j['commissionPct']),
    paymentMethods: _strList(j['paymentMethods']),
    notes: _str(j['notes']),
    updatedBy: j['updatedBy']?.toString(),
    updatedAt: _str(j['updatedAt']),
  );
}

@immutable
class FarePolicyHistoryEntry {
  const FarePolicyHistoryEntry({
    required this.id,
    required this.serviceType,
    required this.previousStatus,
    required this.nextStatus,
    required this.previousSummary,
    required this.nextSummary,
    required this.actorName,
    required this.timestamp,
  });

  final String id;
  final String serviceType;
  final String previousStatus;
  final String nextStatus;
  final String previousSummary;
  final String nextSummary;
  final String actorName;
  final String timestamp;

  factory FarePolicyHistoryEntry.fromJson(Map<String, dynamic> j) =>
      FarePolicyHistoryEntry(
        id: _str(j['id']),
        serviceType: _str(j['serviceType']),
        previousStatus: _str(j['previousStatus']),
        nextStatus: _str(j['nextStatus']),
        previousSummary: _str(j['previousSummary']),
        nextSummary: _str(j['nextSummary']),
        actorName: _str(j['actorName']),
        timestamp: _str(j['timestamp']),
      );
}

@immutable
class AnnouncementRecord {
  const AnnouncementRecord({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    required this.pinned,
    required this.active,
    required this.createdByName,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String audience;
  final bool pinned;
  final bool active;
  final String createdByName;
  final String createdAt;

  factory AnnouncementRecord.fromJson(Map<String, dynamic> j) =>
      AnnouncementRecord(
        id: _str(j['id']),
        title: _str(j['title']),
        body: _str(j['body']),
        audience: _str(j['audience'], 'all'),
        pinned: _boolVal(j['pinned']),
        active: _boolVal(j['active'], true),
        createdByName: _str(j['createdByName'], 'Admin'),
        createdAt: _str(j['createdAt']),
      );
}

@immutable
class VerificationSourceRecord {
  const VerificationSourceRecord({
    required this.id,
    required this.subject,
    required this.category,
    required this.status,
    required this.summary,
    required this.sourceRef,
    required this.lastCheckedDate,
    this.adminNotes = '',
  });

  final String id;
  final String subject;
  final String category;
  final String status;
  final String summary;
  final String sourceRef;
  final String lastCheckedDate;
  final String adminNotes;

  factory VerificationSourceRecord.fromJson(Map<String, dynamic> j) =>
      VerificationSourceRecord(
        id: _str(j['id']),
        subject: _str(j['subject']),
        category: _str(j['category'], 'organization'),
        status: _str(j['status'], 'FOR ADMIN CONFIRMATION'),
        summary: _str(j['summary']),
        sourceRef: _str(j['sourceRef']),
        lastCheckedDate: _str(j['lastCheckedDate']),
        adminNotes: _str(j['adminNotes']),
      );
}

@immutable
class AgreedPricingSnapshot {
  const AgreedPricingSnapshot({
    required this.serviceType,
    required this.policyStatus,
    required this.label,
    this.baseFee,
    this.perKmRate,
    required this.notes,
  });

  final String serviceType;
  final String policyStatus;
  final String label;
  final double? baseFee;
  final double? perKmRate;
  final String notes;

  bool get isConfirmed => policyStatus == 'confirmed' && baseFee != null;

  factory AgreedPricingSnapshot.fromJson(Map<String, dynamic> j) =>
      AgreedPricingSnapshot(
        serviceType: _str(j['serviceType']),
        policyStatus: _str(j['policyStatus'], 'pending_configuration'),
        label: _str(j['label']),
        baseFee: _dblNull(j['baseFee']),
        perKmRate: _dblNull(j['perKmRate']),
        notes: _str(j['notes']),
      );
}

@immutable
class RushRiderResponse {
  const RushRiderResponse({
    required this.id,
    required this.requestId,
    required this.riderId,
    required this.riderName,
    required this.riderAvatarUrl,
    required this.officialLogoVerified,
    this.officialLogoUrl,
    required this.reportedBarangay,
    required this.reportedLandmark,
    this.assignedTerminalName,
    required this.locationSource,
    required this.locationUpdatedAt,
    required this.locationStale,
    required this.availabilityStatus,
    this.etaNote,
    this.message,
    required this.status,
    this.conversationId,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String riderId;
  final String riderName;
  final String riderAvatarUrl;
  final bool officialLogoVerified;
  final String? officialLogoUrl;
  final String reportedBarangay;
  final String reportedLandmark;
  final String? assignedTerminalName;
  final String locationSource;
  final String locationUpdatedAt;
  final bool locationStale;
  final String availabilityStatus;
  final String? etaNote;
  final String? message;
  final String status; // 'responded' | 'selected' | 'declined' | 'withdrawn'
  final String? conversationId;
  final String createdAt;

  factory RushRiderResponse.fromJson(Map<String, dynamic> j) =>
      RushRiderResponse(
        id: _str(j['id']),
        requestId: _str(j['requestId']),
        riderId: _str(j['riderId']),
        riderName: _str(j['riderName']),
        riderAvatarUrl: _str(j['riderAvatarUrl']),
        officialLogoVerified: _boolVal(j['officialLogoVerified']),
        officialLogoUrl: j['officialLogoUrl']?.toString(),
        reportedBarangay: _str(j['reportedBarangay']),
        reportedLandmark: _str(j['reportedLandmark']),
        assignedTerminalName: j['assignedTerminalName']?.toString(),
        locationSource: _str(j['locationSource'], 'manual'),
        locationUpdatedAt: _str(j['locationUpdatedAt']),
        locationStale: _boolVal(j['locationStale']),
        availabilityStatus: _str(j['availabilityStatus'], 'available'),
        etaNote: j['etaNote']?.toString(),
        message: j['message']?.toString(),
        status: _str(j['status'], 'responded'),
        conversationId: j['conversationId']?.toString(),
        createdAt: _str(j['createdAt']),
      );
}

@immutable
class RushServiceRequest {
  const RushServiceRequest({
    required this.id,
    required this.customerId,
    required this.customerDisplayName,
    required this.customerPhone,
    required this.customerIdentityHidden,
    required this.serviceType,
    required this.title,
    required this.description,
    required this.pickupBarangay,
    required this.pickupLocation,
    required this.destinationBarangay,
    required this.destinationLocation,
    this.storeName,
    this.itemInstructions,
    this.preferredTime,
    required this.contactPreference,
    this.notes,
    required this.isAnonymous,
    required this.status,
    this.selectedRiderId,
    this.selectedRiderName,
    this.selectedResponseId,
    this.conversationId,
    this.bookedAt,
    this.bookedCommentText,
    required this.agreedPricingSnapshot,
    required this.responses,
    required this.createdAt,
  });

  final String id;
  final String customerId;
  final String customerDisplayName;
  final String customerPhone;
  final bool customerIdentityHidden;
  final String serviceType; // pasakay | pasugo | pabili | pickup
  final String title;
  final String description;
  final String pickupBarangay;
  final String pickupLocation;
  final String destinationBarangay;
  final String destinationLocation;
  final String? storeName;
  final String? itemInstructions;
  final String? preferredTime;
  final String contactPreference;
  final String? notes;
  final bool isAnonymous;
  final String status; // open | booked | in_progress | completed | cancelled
  final String? selectedRiderId;
  final String? selectedRiderName;
  final String? selectedResponseId;
  final String? conversationId;
  final String? bookedAt;
  final String? bookedCommentText;
  final AgreedPricingSnapshot agreedPricingSnapshot;
  final List<RushRiderResponse> responses;
  final String createdAt;

  static String serviceLabel(String type) {
    switch (type) {
      case 'pasakay':
        return 'Pasakay';
      case 'pasugo':
        return 'Pasugo';
      case 'pabili':
        return 'Pasa-Buy';
      case 'pickup':
        return 'Pick-Up';
      default:
        return type.toUpperCase();
    }
  }

  factory RushServiceRequest.fromJson(Map<String, dynamic> j) =>
      RushServiceRequest(
        id: _str(j['id']),
        customerId: _str(j['customerId']),
        customerDisplayName: _str(j['customerDisplayName'], 'Customer'),
        customerPhone: _str(j['customerPhone']),
        customerIdentityHidden: _boolVal(j['customerIdentityHidden']),
        serviceType: _str(j['serviceType'], 'pasugo'),
        title: _str(j['title']),
        description: _str(j['description']),
        pickupBarangay: _str(j['pickupBarangay']),
        pickupLocation: _str(j['pickupLocation']),
        destinationBarangay: _str(j['destinationBarangay']),
        destinationLocation: _str(j['destinationLocation']),
        storeName: j['storeName']?.toString(),
        itemInstructions: j['itemInstructions']?.toString(),
        preferredTime: j['preferredTime']?.toString(),
        contactPreference: _str(j['contactPreference'], 'in_app_chat'),
        notes: j['notes']?.toString(),
        isAnonymous: _boolVal(j['isAnonymous']),
        status: _str(j['status'], 'open'),
        selectedRiderId: j['selectedRiderId']?.toString(),
        selectedRiderName: j['selectedRiderName']?.toString(),
        selectedResponseId: j['selectedResponseId']?.toString(),
        conversationId: j['conversationId']?.toString(),
        bookedAt: j['bookedAt']?.toString(),
        bookedCommentText: j['bookedCommentText']?.toString(),
        agreedPricingSnapshot: AgreedPricingSnapshot.fromJson(
          (j['agreedPricingSnapshot'] as Map<String, dynamic>?) ?? const {},
        ),
        responses: (j['responses'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(RushRiderResponse.fromJson)
            .toList(),
        createdAt: _str(j['createdAt']),
      );
}

@immutable
class RushDirectoryResponse {
  const RushDirectoryResponse({
    required this.barangays,
    required this.serviceAreas,
    required this.terminals,
    required this.farePolicies,
    required this.announcements,
  });

  final List<BarangayRecord> barangays;
  final List<ServiceAreaRecord> serviceAreas;
  final List<TerminalRecord> terminals;
  final List<FarePolicyRecord> farePolicies;
  final List<AnnouncementRecord> announcements;

  factory RushDirectoryResponse.fromJson(Map<String, dynamic> j) =>
      RushDirectoryResponse(
        barangays: (j['barangays'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(BarangayRecord.fromJson)
            .toList(),
        serviceAreas: (j['serviceAreas'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ServiceAreaRecord.fromJson)
            .toList(),
        terminals: (j['terminals'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TerminalRecord.fromJson)
            .toList(),
        farePolicies: (j['farePolicies'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(FarePolicyRecord.fromJson)
            .toList(),
        announcements: (j['announcements'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AnnouncementRecord.fromJson)
            .toList(),
      );
}

@immutable
class RushAdminMetrics {
  const RushAdminMetrics({
    required this.totalCustomers,
    required this.verifiedRiders,
    required this.unverifiedRiders,
    required this.availableVerifiedRiders,
    required this.ridersOnTransactions,
    required this.pendingRequests,
    required this.confirmedBookings,
    required this.activeTransactions,
    required this.completedTransactions,
    required this.cancelledTransactions,
    required this.verifiedTerminals,
    required this.totalTerminals,
    required this.activeServiceAreas,
    required this.totalBarangays,
    required this.confirmedFarePolicies,
    required this.pendingFarePolicies,
  });

  final int totalCustomers;
  final int verifiedRiders;
  final int unverifiedRiders;
  final int availableVerifiedRiders;
  final int ridersOnTransactions;
  final int pendingRequests;
  final int confirmedBookings;
  final int activeTransactions;
  final int completedTransactions;
  final int cancelledTransactions;
  final int verifiedTerminals;
  final int totalTerminals;
  final int activeServiceAreas;
  final int totalBarangays;
  final int confirmedFarePolicies;
  final int pendingFarePolicies;

  factory RushAdminMetrics.fromJson(Map<String, dynamic> j) => RushAdminMetrics(
    totalCustomers: _intVal(j['totalCustomers']),
    verifiedRiders: _intVal(j['verifiedRiders']),
    unverifiedRiders: _intVal(j['unverifiedRiders']),
    availableVerifiedRiders: _intVal(j['availableVerifiedRiders']),
    ridersOnTransactions: _intVal(j['ridersOnTransactions']),
    pendingRequests: _intVal(j['pendingRequests']),
    confirmedBookings: _intVal(j['confirmedBookings']),
    activeTransactions: _intVal(j['activeTransactions']),
    completedTransactions: _intVal(j['completedTransactions']),
    cancelledTransactions: _intVal(j['cancelledTransactions']),
    verifiedTerminals: _intVal(j['verifiedTerminals']),
    totalTerminals: _intVal(j['totalTerminals']),
    activeServiceAreas: _intVal(j['activeServiceAreas']),
    totalBarangays: _intVal(j['totalBarangays']),
    confirmedFarePolicies: _intVal(j['confirmedFarePolicies']),
    pendingFarePolicies: _intVal(j['pendingFarePolicies']),
  );
}

@immutable
class RushAdminOverview {
  const RushAdminOverview({
    required this.metrics,
    required this.barangays,
    required this.serviceAreas,
    required this.terminals,
    required this.farePolicies,
    required this.farePolicyHistory,
    required this.announcements,
    required this.verificationSources,
    required this.serviceRequests,
  });

  final RushAdminMetrics metrics;
  final List<BarangayRecord> barangays;
  final List<ServiceAreaRecord> serviceAreas;
  final List<TerminalRecord> terminals;
  final List<FarePolicyRecord> farePolicies;
  final List<FarePolicyHistoryEntry> farePolicyHistory;
  final List<AnnouncementRecord> announcements;
  final List<VerificationSourceRecord> verificationSources;
  final List<RushServiceRequest> serviceRequests;

  factory RushAdminOverview.fromJson(Map<String, dynamic> j) =>
      RushAdminOverview(
        metrics: RushAdminMetrics.fromJson(
          (j['metrics'] as Map<String, dynamic>?) ?? const {},
        ),
        barangays: (j['barangays'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(BarangayRecord.fromJson)
            .toList(),
        serviceAreas: (j['serviceAreas'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ServiceAreaRecord.fromJson)
            .toList(),
        terminals: (j['terminals'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(TerminalRecord.fromJson)
            .toList(),
        farePolicies: (j['farePolicies'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(FarePolicyRecord.fromJson)
            .toList(),
        farePolicyHistory:
            (j['farePolicyHistory'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(FarePolicyHistoryEntry.fromJson)
                .toList(),
        announcements: (j['announcements'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(AnnouncementRecord.fromJson)
            .toList(),
        verificationSources:
            (j['verificationSources'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(VerificationSourceRecord.fromJson)
                .toList(),
        serviceRequests: (j['serviceRequests'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(RushServiceRequest.fromJson)
            .toList(),
      );
}

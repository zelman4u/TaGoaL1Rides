import 'package:flutter/foundation.dart';

/// Maps web seed image paths (`/src/assets/images/...`) to bundled Flutter asset paths.
String resolveLocalAssetPath(String rawUrl) {
  if (rawUrl.isEmpty) return '';
  if (rawUrl.startsWith('assets/')) return rawUrl;
  final fileName = rawUrl.split('/').last;
  const knownAssets = {
    'avatar_driver_carlos_1796355008569.jpg',
    'avatar_passenger_muhammad_1796355008552.jpg',
    'hero_rider_mobility_1796357427452.jpg',
    'map_city_isometric_1796355006433.jpg',
    'vehicle_motorcycle_sport_1796355007968.jpg',
    'vehicle_porsche_blue_1796355008487.jpg',
    'vehicle_sedan_silver_1796355007179.jpg',
    'logo_tagoloan.png',
  };
  if (knownAssets.contains(fileName)) {
    return 'assets/images/$fileName';
  }
  return rawUrl;
}

double _toDouble(dynamic value, [double fallback = 0.0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

int _toInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

bool _toBool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  return fallback;
}

String _toString(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

@immutable
class GeoPoint {
  const GeoPoint({
    required this.name,
    required this.district,
    required this.address,
    required this.lat,
    required this.lng,
    required this.mapX,
    required this.mapY,
  });

  final String name;
  final String district;
  final String address;
  final double lat;
  final double lng;
  final double mapX;
  final double mapY;

  factory GeoPoint.fromJson(Map<String, dynamic> json) {
    return GeoPoint(
      name: _toString(json['name']),
      district: _toString(json['district']),
      address: _toString(json['address']),
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      mapX: _toDouble(json['mapX']),
      mapY: _toDouble(json['mapY']),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'district': district,
    'address': address,
    'lat': lat,
    'lng': lng,
    'mapX': mapX,
    'mapY': mapY,
  };
}

@immutable
class SavedLocation extends GeoPoint {
  const SavedLocation({
    required this.id,
    required this.label,
    required super.name,
    required super.district,
    required super.address,
    required super.lat,
    required super.lng,
    required super.mapX,
    required super.mapY,
  });

  final String id;
  final String label; // 'Home' | 'Work' | 'Favorite'

  factory SavedLocation.fromJson(Map<String, dynamic> json) {
    return SavedLocation(
      id: _toString(json['id']),
      label: _toString(json['label'], 'Favorite'),
      name: _toString(json['name']),
      district: _toString(json['district']),
      address: _toString(json['address']),
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      mapX: _toDouble(json['mapX']),
      mapY: _toDouble(json['mapY']),
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'id': id,
    'label': label,
  };
}

@immutable
class PublicUser {
  const PublicUser({
    required this.id,
    required this.role,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.avatarUrl,
    required this.status,
    required this.verified,
    required this.permissions,
    required this.createdAt,
    this.emailVerified = true,
    this.twoFactorEnabled = false,
  });

  final String id;
  final String role; // 'passenger' | 'rider' | 'admin'
  final String fullName;
  final String email;
  final String phone;
  final String avatarUrl;
  final String status; // 'active' | 'suspended' | 'pending_otp'
  final bool verified;
  final bool emailVerified;
  final bool twoFactorEnabled;
  final List<String> permissions;
  final String createdAt;

  factory PublicUser.fromJson(Map<String, dynamic> json) {
    return PublicUser(
      id: _toString(json['id']),
      role: _toString(json['role'], 'passenger'),
      fullName: _toString(json['fullName']),
      email: _toString(json['email']),
      phone: _toString(json['phone']),
      avatarUrl: _toString(json['avatarUrl']),
      status: _toString(json['status'], 'active'),
      verified: _toBool(json['verified']),
      emailVerified: _toBool(json['emailVerified'], true),
      twoFactorEnabled: _toBool(json['twoFactorEnabled']),
      permissions: (json['permissions'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class PassengerProfile {
  const PassengerProfile({
    required this.userId,
    required this.walletBalance,
    required this.savedLocations,
    required this.totalTrips,
    required this.rating,
    this.validIdNumber,
    this.validIdImageUrl,
    this.validIdStatus = 'none',
  });

  final String userId;
  final double walletBalance;
  final List<SavedLocation> savedLocations;
  final int totalTrips;
  final double rating;
  final String? validIdNumber;
  final String? validIdImageUrl;
  final String validIdStatus;

  factory PassengerProfile.fromJson(Map<String, dynamic> json) {
    return PassengerProfile(
      userId: _toString(json['userId']),
      walletBalance: _toDouble(json['walletBalance']),
      savedLocations: (json['savedLocations'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SavedLocation.fromJson)
          .toList(),
      totalTrips: _toInt(json['totalTrips']),
      rating: _toDouble(json['rating'], 5.0),
      validIdNumber: json['validIdNumber']?.toString(),
      validIdImageUrl: json['validIdImageUrl']?.toString(),
      validIdStatus: _toString(json['validIdStatus'], 'none'),
    );
  }

  PassengerProfile copyWith({
    double? walletBalance,
    List<SavedLocation>? savedLocations,
    int? totalTrips,
    double? rating,
    String? validIdNumber,
    String? validIdImageUrl,
    String? validIdStatus,
  }) {
    return PassengerProfile(
      userId: userId,
      walletBalance: walletBalance ?? this.walletBalance,
      savedLocations: savedLocations ?? this.savedLocations,
      totalTrips: totalTrips ?? this.totalTrips,
      rating: rating ?? this.rating,
      validIdNumber: validIdNumber ?? this.validIdNumber,
      validIdImageUrl: validIdImageUrl ?? this.validIdImageUrl,
      validIdStatus: validIdStatus ?? this.validIdStatus,
    );
  }
}

@immutable
class RiderDocument {
  const RiderDocument({
    required this.id,
    required this.riderId,
    required this.docType,
    required this.documentNumber,
    required this.fileUrl,
    required this.status,
    required this.uploadedAt,
    this.notes,
  });

  final String id;
  final String riderId;
  final String docType;
  final String documentNumber;
  final String fileUrl;
  final String status; // 'pending' | 'approved' | 'rejected'
  final String? notes;
  final String uploadedAt;

  factory RiderDocument.fromJson(Map<String, dynamic> json) {
    return RiderDocument(
      id: _toString(json['id']),
      riderId: _toString(json['riderId']),
      docType: _toString(json['docType']),
      documentNumber: _toString(json['documentNumber']),
      fileUrl: _toString(json['fileUrl']),
      status: _toString(json['status'], 'pending'),
      notes: json['notes']?.toString(),
      uploadedAt: _toString(json['uploadedAt']),
    );
  }
}

@immutable
class Vehicle {
  const Vehicle({
    required this.id,
    required this.riderId,
    required this.categoryId,
    required this.makeModel,
    required this.plateNumber,
    required this.color,
    required this.year,
    required this.imageUrl,
    required this.seats,
  });

  final String id;
  final String riderId;
  final String categoryId;
  final String makeModel;
  final String plateNumber;
  final String color;
  final int year;
  final String imageUrl;
  final int seats;

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    return Vehicle(
      id: _toString(json['id']),
      riderId: _toString(json['riderId']),
      categoryId: _toString(json['categoryId']),
      makeModel: _toString(json['makeModel']),
      plateNumber: _toString(json['plateNumber']),
      color: _toString(json['color']),
      year: _toInt(json['year'], 2024),
      imageUrl: _toString(json['imageUrl']),
      seats: _toInt(json['seats'], 4),
    );
  }
}

@immutable
class RiderLocation {
  const RiderLocation({
    required this.lat,
    required this.lng,
    required this.mapX,
    required this.mapY,
    required this.updatedAt,
    this.headingDeg = 0,
    this.speedKmh = 0,
  });

  final double lat;
  final double lng;
  final double mapX;
  final double mapY;
  final double headingDeg;
  final double speedKmh;
  final String updatedAt;

  factory RiderLocation.fromJson(Map<String, dynamic> json) {
    return RiderLocation(
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      mapX: _toDouble(json['mapX']),
      mapY: _toDouble(json['mapY']),
      headingDeg: _toDouble(json['headingDeg']),
      speedKmh: _toDouble(json['speedKmh']),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class SecurityLocationPin {
  const SecurityLocationPin({
    required this.lat,
    required this.lng,
    required this.mapX,
    required this.mapY,
    required this.pinnedAt,
    this.bookingId,
    this.passengerId,
    this.passengerName,
    this.address,
  });

  final double lat;
  final double lng;
  final double mapX;
  final double mapY;
  final String? bookingId;
  final String? passengerId;
  final String? passengerName;
  final String? address;
  final String pinnedAt;

  factory SecurityLocationPin.fromJson(Map<String, dynamic> json) {
    return SecurityLocationPin(
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      mapX: _toDouble(json['mapX']),
      mapY: _toDouble(json['mapY']),
      bookingId: json['bookingId']?.toString(),
      passengerId: json['passengerId']?.toString(),
      passengerName: json['passengerName']?.toString(),
      address: json['address']?.toString(),
      pinnedAt: _toString(json['pinnedAt']),
    );
  }
}

@immutable
class LiveFleetRider {
  const LiveFleetRider({
    required this.riderId,
    required this.fullName,
    required this.isOnline,
    required this.verificationStatus,
    required this.vehicleSlug,
    required this.vehicleModel,
    required this.plateNumber,
    required this.inTransaction,
    required this.currentLocation,
    this.activeBookingId,
    this.locationSource,
    this.locationStale = false,
    this.lastDispatchPin,
    this.lastDropoffPin,
  });

  final String riderId;
  final String fullName;
  final bool isOnline;
  final String verificationStatus;
  final String vehicleSlug;
  final String vehicleModel;
  final String plateNumber;
  final String? activeBookingId;
  final bool inTransaction;
  final RiderLocation currentLocation;
  final String? locationSource;
  final bool locationStale;
  final SecurityLocationPin? lastDispatchPin;
  final SecurityLocationPin? lastDropoffPin;

  factory LiveFleetRider.fromJson(Map<String, dynamic> json) {
    return LiveFleetRider(
      riderId: _toString(json['riderId']),
      fullName: _toString(json['fullName']),
      isOnline: _toBool(json['isOnline']),
      verificationStatus: _toString(json['verificationStatus']),
      vehicleSlug: _toString(json['vehicleSlug'], 'car'),
      vehicleModel: _toString(json['vehicleModel']),
      plateNumber: _toString(json['plateNumber']),
      activeBookingId: json['activeBookingId']?.toString(),
      inTransaction: _toBool(json['inTransaction']),
      currentLocation: RiderLocation.fromJson(
        (json['currentLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      locationSource: json['locationSource']?.toString(),
      locationStale: _toBool(json['locationStale']),
      lastDispatchPin: json['lastDispatchPin'] is Map<String, dynamic>
          ? SecurityLocationPin.fromJson(
              json['lastDispatchPin'] as Map<String, dynamic>,
            )
          : null,
      lastDropoffPin: json['lastDropoffPin'] is Map<String, dynamic>
          ? SecurityLocationPin.fromJson(
              json['lastDropoffPin'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

@immutable
class LiveTransactionSnapshot {
  const LiveTransactionSnapshot({
    required this.bookingId,
    required this.status,
    required this.passengerId,
    required this.passengerName,
    required this.passengerPhone,
    required this.vehicleSlug,
    required this.vehicleModel,
    required this.plateNumber,
    required this.pickup,
    required this.destination,
    required this.currentLat,
    required this.currentLng,
    required this.currentMapX,
    required this.currentMapY,
    required this.headingDeg,
    required this.speedKmh,
    required this.progress,
    required this.finalFare,
    required this.paymentMethod,
    required this.paymentStatus,
    this.riderId,
    this.riderName,
    this.trail = const [],
  });

  final String bookingId;
  final String status;
  final String passengerId;
  final String passengerName;
  final String passengerPhone;
  final String? riderId;
  final String? riderName;
  final String vehicleSlug;
  final String vehicleModel;
  final String plateNumber;
  final GeoPoint pickup;
  final GeoPoint destination;
  final double currentLat;
  final double currentLng;
  final double currentMapX;
  final double currentMapY;
  final double headingDeg;
  final double speedKmh;
  final double progress;
  final double finalFare;
  final String paymentMethod;
  final String paymentStatus;
  final List<({double lat, double lng, double mapX, double mapY})> trail;

  factory LiveTransactionSnapshot.fromJson(Map<String, dynamic> json) {
    final rawTrail = (json['trail'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(
          (p) => (
            lat: _toDouble(p['lat']),
            lng: _toDouble(p['lng']),
            mapX: _toDouble(p['mapX']),
            mapY: _toDouble(p['mapY']),
          ),
        )
        .toList();
    return LiveTransactionSnapshot(
      bookingId: _toString(json['bookingId']),
      status: _toString(json['status'], 'searching'),
      passengerId: _toString(json['passengerId']),
      passengerName: _toString(json['passengerName']),
      passengerPhone: _toString(json['passengerPhone']),
      riderId: json['riderId']?.toString(),
      riderName: json['riderName']?.toString(),
      vehicleSlug: _toString(json['vehicleSlug'], 'car'),
      vehicleModel: _toString(json['vehicleModel']),
      plateNumber: _toString(json['plateNumber']),
      pickup: GeoPoint.fromJson(
        (json['pickup'] as Map<String, dynamic>?) ?? const {},
      ),
      destination: GeoPoint.fromJson(
        (json['destination'] as Map<String, dynamic>?) ?? const {},
      ),
      currentLat: _toDouble(json['currentLat']),
      currentLng: _toDouble(json['currentLng']),
      currentMapX: _toDouble(json['currentMapX']),
      currentMapY: _toDouble(json['currentMapY']),
      headingDeg: _toDouble(json['headingDeg']),
      speedKmh: _toDouble(json['speedKmh']),
      progress: _toDouble(json['progress']),
      finalFare: _toDouble(json['finalFare']),
      paymentMethod: _toString(json['paymentMethod'], 'cash'),
      paymentStatus: _toString(json['paymentStatus'], 'unpaid'),
      trail: rawTrail,
    );
  }
}

@immutable
class LiveFleetSnapshot {
  const LiveFleetSnapshot({
    required this.serverTime,
    required this.riders,
    required this.activeTransactions,
  });

  final String serverTime;
  final List<LiveFleetRider> riders;
  final List<LiveTransactionSnapshot> activeTransactions;

  factory LiveFleetSnapshot.fromJson(Map<String, dynamic> json) {
    return LiveFleetSnapshot(
      serverTime: _toString(json['serverTime']),
      riders: (json['riders'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LiveFleetRider.fromJson)
          .toList(),
      activeTransactions:
          (json['activeTransactions'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(LiveTransactionSnapshot.fromJson)
              .toList(),
    );
  }
}

@immutable
class RiderProfile {
  const RiderProfile({
    required this.userId,
    required this.verificationStatus,
    required this.isOnline,
    required this.currentLocation,
    required this.rating,
    required this.smoothRideScore,
    required this.completedTrips,
    required this.licenseNumber,
    required this.govIdNumber,
    required this.vehicleId,
    this.verificationNotes,
    this.availabilityRulesAcceptedAt,
    this.cooldownUntil,
    this.lastCompletedServiceAt,
  });

  final String userId;
  final String verificationStatus;
  final String? verificationNotes;
  final bool isOnline;
  final RiderLocation currentLocation;
  final double rating;
  final int smoothRideScore;
  final int completedTrips;
  final String licenseNumber;
  final String govIdNumber;
  final String vehicleId;
  final String? availabilityRulesAcceptedAt;
  final String? cooldownUntil;
  final String? lastCompletedServiceAt;

  /// Remaining seconds on the post-service 1-minute cooldown break (0 if inactive).
  int get remainingCooldownSeconds {
    if (cooldownUntil == null || cooldownUntil!.isEmpty) return 0;
    final target = DateTime.tryParse(cooldownUntil!);
    if (target == null) return 0;
    final diffMs = target.difference(DateTime.now()).inMilliseconds;
    if (diffMs <= 0) return 0;
    return (diffMs / 1000).ceil();
  }

  factory RiderProfile.fromJson(Map<String, dynamic> json) {
    return RiderProfile(
      userId: _toString(json['userId']),
      verificationStatus: _toString(json['verificationStatus'], 'pending'),
      verificationNotes: json['verificationNotes']?.toString(),
      isOnline: _toBool(json['isOnline']),
      currentLocation: RiderLocation.fromJson(
        (json['currentLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      rating: _toDouble(json['rating'], 5.0),
      smoothRideScore: _toInt(json['smoothRideScore'], 98),
      completedTrips: _toInt(json['completedTrips']),
      licenseNumber: _toString(json['licenseNumber']),
      govIdNumber: _toString(json['govIdNumber']),
      vehicleId: _toString(json['vehicleId']),
      availabilityRulesAcceptedAt:
          json['availabilityRulesAcceptedAt']?.toString(),
      cooldownUntil: json['cooldownUntil']?.toString(),
      lastCompletedServiceAt: json['lastCompletedServiceAt']?.toString(),
    );
  }

  RiderProfile copyWith({
    String? verificationStatus,
    String? verificationNotes,
    bool? isOnline,
    RiderLocation? currentLocation,
    String? availabilityRulesAcceptedAt,
    String? cooldownUntil,
    bool clearCooldown = false,
    String? lastCompletedServiceAt,
  }) {
    return RiderProfile(
      userId: userId,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      verificationNotes: verificationNotes ?? this.verificationNotes,
      isOnline: isOnline ?? this.isOnline,
      currentLocation: currentLocation ?? this.currentLocation,
      rating: rating,
      smoothRideScore: smoothRideScore,
      completedTrips: completedTrips,
      licenseNumber: licenseNumber,
      govIdNumber: govIdNumber,
      vehicleId: vehicleId,
      availabilityRulesAcceptedAt:
          availabilityRulesAcceptedAt ?? this.availabilityRulesAcceptedAt,
      cooldownUntil: clearCooldown ? null : (cooldownUntil ?? this.cooldownUntil),
      lastCompletedServiceAt:
          lastCompletedServiceAt ?? this.lastCompletedServiceAt,
    );
  }
}

@immutable
class RideCategory {
  const RideCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.description,
    required this.baseFareMultiplier,
    required this.perKmMultiplier,
    required this.maxPassengers,
    required this.active,
    required this.etaOffsetMin,
    required this.defaultImageUrl,
  });

  final String id;
  final String name;
  final String slug; // 'motorcycle' | 'car' | 'tricycle' | 'premium'
  final String description;
  final double baseFareMultiplier;
  final double perKmMultiplier;
  final int maxPassengers;
  final bool active;
  final int etaOffsetMin;
  final String defaultImageUrl;

  factory RideCategory.fromJson(Map<String, dynamic> json) {
    return RideCategory(
      id: _toString(json['id']),
      name: _toString(json['name']),
      slug: _toString(json['slug'], 'car'),
      description: _toString(json['description']),
      baseFareMultiplier: _toDouble(json['baseFareMultiplier'], 1.0),
      perKmMultiplier: _toDouble(json['perKmMultiplier'], 1.0),
      maxPassengers: _toInt(json['maxPassengers'], 4),
      active: _toBool(json['active'], true),
      etaOffsetMin: _toInt(json['etaOffsetMin']),
      defaultImageUrl: _toString(json['defaultImageUrl']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'slug': slug,
    'description': description,
    'baseFareMultiplier': baseFareMultiplier,
    'perKmMultiplier': perKmMultiplier,
    'maxPassengers': maxPassengers,
    'active': active,
    'etaOffsetMin': etaOffsetMin,
    'defaultImageUrl': defaultImageUrl,
  };

  RideCategory copyWith({
    String? name,
    String? description,
    double? baseFareMultiplier,
    double? perKmMultiplier,
    int? maxPassengers,
    bool? active,
  }) {
    return RideCategory(
      id: id,
      name: name ?? this.name,
      slug: slug,
      description: description ?? this.description,
      baseFareMultiplier: baseFareMultiplier ?? this.baseFareMultiplier,
      perKmMultiplier: perKmMultiplier ?? this.perKmMultiplier,
      maxPassengers: maxPassengers ?? this.maxPassengers,
      active: active ?? this.active,
      etaOffsetMin: etaOffsetMin,
      defaultImageUrl: defaultImageUrl,
    );
  }
}

@immutable
class FareRule {
  const FareRule({
    required this.id,
    required this.baseFare,
    required this.perKmRate,
    required this.perMinuteRate,
    required this.minimumFare,
    required this.waitingChargePerMin,
    required this.cancellationFee,
    required this.freeCancelWindowSec,
    required this.platformCommissionPct,
    required this.currency,
    required this.updatedAt,
  });

  final String id;
  final double baseFare;
  final double perKmRate;
  final double perMinuteRate;
  final double minimumFare;
  final double waitingChargePerMin;
  final double cancellationFee;
  final int freeCancelWindowSec;
  final double platformCommissionPct;
  final String currency;
  final String updatedAt;

  factory FareRule.fromJson(Map<String, dynamic> json) {
    return FareRule(
      id: _toString(json['id'], 'fare_default'),
      baseFare: _toDouble(json['baseFare'], 3.5),
      perKmRate: _toDouble(json['perKmRate'], 1.45),
      perMinuteRate: _toDouble(json['perMinuteRate'], 0.2),
      minimumFare: _toDouble(json['minimumFare'], 6.0),
      waitingChargePerMin: _toDouble(json['waitingChargePerMin'], 0.35),
      cancellationFee: _toDouble(json['cancellationFee'], 3.0),
      freeCancelWindowSec: _toInt(json['freeCancelWindowSec'], 120),
      platformCommissionPct: _toDouble(json['platformCommissionPct'], 18.0),
      currency: _toString(json['currency'], 'PHP'),
      updatedAt: _toString(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
    'baseFare': baseFare,
    'perKmRate': perKmRate,
    'perMinuteRate': perMinuteRate,
    'minimumFare': minimumFare,
    'waitingChargePerMin': waitingChargePerMin,
    'cancellationFee': cancellationFee,
    'freeCancelWindowSec': freeCancelWindowSec,
    'platformCommissionPct': platformCommissionPct,
    'currency': currency,
  };
}

@immutable
class FareBreakdown {
  const FareBreakdown({
    required this.baseFare,
    required this.distanceFare,
    required this.timeFare,
    required this.waitingFare,
    required this.subtotal,
    required this.minimumApplied,
    required this.totalFare,
    required this.platformCommission,
    required this.riderNetEarnings,
  });

  final double baseFare;
  final double distanceFare;
  final double timeFare;
  final double waitingFare;
  final double subtotal;
  final bool minimumApplied;
  final double totalFare;
  final double platformCommission;
  final double riderNetEarnings;

  factory FareBreakdown.fromJson(Map<String, dynamic> json) {
    return FareBreakdown(
      baseFare: _toDouble(json['baseFare']),
      distanceFare: _toDouble(json['distanceFare']),
      timeFare: _toDouble(json['timeFare']),
      waitingFare: _toDouble(json['waitingFare']),
      subtotal: _toDouble(json['subtotal']),
      minimumApplied: _toBool(json['minimumApplied']),
      totalFare: _toDouble(json['totalFare']),
      platformCommission: _toDouble(json['platformCommission']),
      riderNetEarnings: _toDouble(json['riderNetEarnings']),
    );
  }
}

@immutable
class BookingTimelineEntry {
  const BookingTimelineEntry({
    required this.status,
    required this.timestamp,
    this.note,
  });

  final String status;
  final String timestamp;
  final String? note;

  factory BookingTimelineEntry.fromJson(Map<String, dynamic> json) {
    return BookingTimelineEntry(
      status: _toString(json['status']),
      timestamp: _toString(json['timestamp']),
      note: json['note']?.toString(),
    );
  }
}

@immutable
class PassengerRating {
  const PassengerRating({
    required this.stars,
    required this.comment,
    required this.createdAt,
  });

  final int stars;
  final String comment;
  final String createdAt;

  factory PassengerRating.fromJson(Map<String, dynamic> json) {
    return PassengerRating(
      stars: _toInt(json['stars'], 5),
      comment: _toString(json['comment']),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class BookingPassengerSummary {
  const BookingPassengerSummary({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.avatarUrl,
    required this.rating,
  });

  final String id;
  final String fullName;
  final String phone;
  final String avatarUrl;
  final double rating;

  factory BookingPassengerSummary.fromJson(Map<String, dynamic> json) {
    return BookingPassengerSummary(
      id: _toString(json['id']),
      fullName: _toString(json['fullName']),
      phone: _toString(json['phone']),
      avatarUrl: _toString(json['avatarUrl']),
      rating: _toDouble(json['rating'], 5.0),
    );
  }
}

@immutable
class BookingRiderSummary {
  const BookingRiderSummary({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.avatarUrl,
    required this.rating,
    required this.smoothRideScore,
    required this.currentLocation,
    this.vehicle,
  });

  final String id;
  final String fullName;
  final String phone;
  final String avatarUrl;
  final double rating;
  final int smoothRideScore;
  final RiderLocation currentLocation;
  final Vehicle? vehicle;

  factory BookingRiderSummary.fromJson(Map<String, dynamic> json) {
    return BookingRiderSummary(
      id: _toString(json['id']),
      fullName: _toString(json['fullName']),
      phone: _toString(json['phone']),
      avatarUrl: _toString(json['avatarUrl']),
      rating: _toDouble(json['rating'], 5.0),
      smoothRideScore: _toInt(json['smoothRideScore'], 98),
      currentLocation: RiderLocation.fromJson(
        (json['currentLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      vehicle: json['vehicle'] is Map<String, dynamic>
          ? Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>)
          : null,
    );
  }
}

@immutable
class EnrichedBooking {
  const EnrichedBooking({
    required this.id,
    required this.passengerId,
    required this.riderId,
    this.preferredRiderId,
    required this.categoryId,
    required this.rideMode,
    required this.passengerCount,
    required this.scheduledFor,
    required this.pickup,
    required this.destination,
    required this.distanceKm,
    required this.estimatedMinutes,
    required this.waitingMinutes,
    required this.fareBreakdown,
    required this.finalFare,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.rejectedByRiderIds,
    required this.timeline,
    required this.createdAt,
    required this.updatedAt,
    this.cancellationReason,
    this.cancellationFeeCharged,
    this.cancelledBy,
    this.passengerRating,
    this.passenger,
    this.rider,
    this.category,
  });

  final String id;
  final String passengerId;
  final String? riderId;
  final String? preferredRiderId;
  final String categoryId;
  final String rideMode;
  final int passengerCount;
  final String scheduledFor;
  final GeoPoint pickup;
  final GeoPoint destination;
  final double distanceKm;
  final int estimatedMinutes;
  final int waitingMinutes;
  final FareBreakdown fareBreakdown;
  final double finalFare;
  final String status;
  final String paymentMethod;
  final String paymentStatus;
  final String? cancellationReason;
  final double? cancellationFeeCharged;
  final String? cancelledBy;
  final List<String> rejectedByRiderIds;
  final PassengerRating? passengerRating;
  final List<BookingTimelineEntry> timeline;
  final String createdAt;
  final String updatedAt;
  final BookingPassengerSummary? passenger;
  final BookingRiderSummary? rider;
  final RideCategory? category;

  bool get isActive =>
      status == 'searching' ||
      status == 'assigned' ||
      status == 'arriving' ||
      status == 'arrived' ||
      status == 'started';

  factory EnrichedBooking.fromJson(Map<String, dynamic> json) {
    return EnrichedBooking(
      id: _toString(json['id']),
      passengerId: _toString(json['passengerId']),
      riderId: json['riderId']?.toString(),
      preferredRiderId: json['preferredRiderId']?.toString(),
      categoryId: _toString(json['categoryId']),
      rideMode: _toString(json['rideMode'], 'single'),
      passengerCount: _toInt(json['passengerCount'], 1),
      scheduledFor: _toString(json['scheduledFor']),
      pickup: GeoPoint.fromJson(
        (json['pickup'] as Map<String, dynamic>?) ?? const {},
      ),
      destination: GeoPoint.fromJson(
        (json['destination'] as Map<String, dynamic>?) ?? const {},
      ),
      distanceKm: _toDouble(json['distanceKm']),
      estimatedMinutes: _toInt(json['estimatedMinutes']),
      waitingMinutes: _toInt(json['waitingMinutes']),
      fareBreakdown: FareBreakdown.fromJson(
        (json['fareBreakdown'] as Map<String, dynamic>?) ?? const {},
      ),
      finalFare: _toDouble(json['finalFare']),
      status: _toString(json['status'], 'searching'),
      paymentMethod: _toString(json['paymentMethod'], 'cash'),
      paymentStatus: _toString(json['paymentStatus'], 'unpaid'),
      cancellationReason: json['cancellationReason']?.toString(),
      cancellationFeeCharged: json['cancellationFeeCharged'] == null
          ? null
          : _toDouble(json['cancellationFeeCharged']),
      cancelledBy: json['cancelledBy']?.toString(),
      rejectedByRiderIds:
          (json['rejectedByRiderIds'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      passengerRating: json['passengerRating'] is Map<String, dynamic>
          ? PassengerRating.fromJson(
              json['passengerRating'] as Map<String, dynamic>,
            )
          : null,
      timeline: (json['timeline'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(BookingTimelineEntry.fromJson)
          .toList(),
      createdAt: _toString(json['createdAt']),
      updatedAt: _toString(json['updatedAt']),
      passenger: json['passenger'] is Map<String, dynamic>
          ? BookingPassengerSummary.fromJson(
              json['passenger'] as Map<String, dynamic>,
            )
          : null,
      rider: json['rider'] is Map<String, dynamic>
          ? BookingRiderSummary.fromJson(json['rider'] as Map<String, dynamic>)
          : null,
      category: json['category'] is Map<String, dynamic>
          ? RideCategory.fromJson(json['category'] as Map<String, dynamic>)
          : null,
    );
  }
}

@immutable
class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.userId,
    required this.type,
    required this.method,
    required this.amount,
    required this.status,
    required this.receiptNumber,
    required this.createdAt,
    this.bookingId,
    this.gatewaySessionId,
    this.gatewayReference,
    this.gcashReferenceNumber,
    this.gcashSenderName,
    this.gcashSenderNumber,
    this.checkoutUrl,
    this.failureCode,
    this.proofImageUrl,
    this.verificationMethod,
    this.verificationSummary,
    this.verifiedAmount,
    this.verifiedBy,
    this.rejectionReason,
    this.confirmedAt,
  });

  final String id;
  final String? bookingId;
  final String userId;
  final String type;
  final String method;
  final double amount;
  final String status;
  final String? gatewaySessionId;
  final String? gatewayReference;
  final String? gcashReferenceNumber;
  final String? gcashSenderName;
  final String? gcashSenderNumber;
  final String? checkoutUrl;
  final String? failureCode;
  final String? proofImageUrl;
  final String? verificationMethod;
  final String? verificationSummary;
  final double? verifiedAmount;
  final String? verifiedBy;
  final String? rejectionReason;
  final String receiptNumber;
  final String createdAt;
  final String? confirmedAt;

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    return PaymentRecord(
      id: _toString(json['id']),
      bookingId: json['bookingId']?.toString(),
      userId: _toString(json['userId']),
      type: _toString(json['type']),
      method: _toString(json['method']),
      amount: _toDouble(json['amount']),
      status: _toString(json['status']),
      gatewaySessionId: json['gatewaySessionId']?.toString(),
      gatewayReference: json['gatewayReference']?.toString(),
      gcashReferenceNumber: json['gcashReferenceNumber']?.toString(),
      gcashSenderName: json['gcashSenderName']?.toString(),
      gcashSenderNumber: json['gcashSenderNumber']?.toString(),
      checkoutUrl: json['checkoutUrl']?.toString(),
      failureCode: json['failureCode']?.toString(),
      proofImageUrl: json['proofImageUrl']?.toString(),
      verificationMethod: json['verificationMethod']?.toString(),
      verificationSummary: json['verificationSummary']?.toString(),
      verifiedAmount: json['verifiedAmount'] == null
          ? null
          : _toDouble(json['verifiedAmount']),
      verifiedBy: json['verifiedBy']?.toString(),
      rejectionReason: json['rejectionReason']?.toString(),
      receiptNumber: _toString(json['receiptNumber']),
      createdAt: _toString(json['createdAt']),
      confirmedAt: json['confirmedAt']?.toString(),
    );
  }
}

@immutable
class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.paymentId,
    required this.userId,
    required this.direction,
    required this.category,
    required this.amount,
    required this.description,
    required this.createdAt,
    this.bookingId,
    this.riderId,
  });

  final String id;
  final String paymentId;
  final String? bookingId;
  final String userId;
  final String? riderId;
  final String direction; // 'debit' | 'credit'
  final String category;
  final double amount;
  final String description;
  final String createdAt;

  factory TransactionRecord.fromJson(Map<String, dynamic> json) {
    return TransactionRecord(
      id: _toString(json['id']),
      paymentId: _toString(json['paymentId']),
      bookingId: json['bookingId']?.toString(),
      userId: _toString(json['userId']),
      riderId: json['riderId']?.toString(),
      direction: _toString(json['direction']),
      category: _toString(json['category']),
      amount: _toDouble(json['amount']),
      description: _toString(json['description']),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class NotificationRecord {
  const NotificationRecord({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.kind,
    required this.read,
    required this.createdAt,
    this.relatedBookingId,
  });

  final String id;
  final String userId;
  final String title;
  final String message;
  final String kind;
  final bool read;
  final String? relatedBookingId;
  final String createdAt;

  factory NotificationRecord.fromJson(Map<String, dynamic> json) {
    return NotificationRecord(
      id: _toString(json['id']),
      userId: _toString(json['userId']),
      title: _toString(json['title']),
      message: _toString(json['message']),
      kind: _toString(json['kind'], 'system'),
      read: _toBool(json['read']),
      relatedBookingId: json['relatedBookingId']?.toString(),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.userId,
    required this.userRole,
    required this.category,
    required this.subject,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.bookingId,
    this.resolutionNotes,
  });

  final String id;
  final String userId;
  final String userRole;
  final String? bookingId;
  final String category;
  final String subject;
  final String description;
  final String status; // 'open' | 'investigating' | 'resolved'
  final String? resolutionNotes;
  final String createdAt;
  final String updatedAt;

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: _toString(json['id']),
      userId: _toString(json['userId']),
      userRole: _toString(json['userRole']),
      bookingId: json['bookingId']?.toString(),
      category: _toString(json['category'], 'general'),
      subject: _toString(json['subject']),
      description: _toString(json['description']),
      status: _toString(json['status'], 'open'),
      resolutionNotes: json['resolutionNotes']?.toString(),
      createdAt: _toString(json['createdAt']),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class AuditLog {
  const AuditLog({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.details,
    required this.createdAt,
  });

  final String id;
  final String actorId;
  final String actorName;
  final String actorRole;
  final String action;
  final String targetType;
  final String targetId;
  final String details;
  final String createdAt;

  factory AuditLog.fromJson(Map<String, dynamic> json) {
    return AuditLog(
      id: _toString(json['id']),
      actorId: _toString(json['actorId']),
      actorName: _toString(json['actorName']),
      actorRole: _toString(json['actorRole']),
      action: _toString(json['action']),
      targetType: _toString(json['targetType']),
      targetId: _toString(json['targetId']),
      details: _toString(json['details']),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class GcashMerchantConfig {
  const GcashMerchantConfig({
    this.accountName = 'Tagoloan Rides Official',
    this.mobileNumber = '',
    this.qrImageUrl = '',
    this.instructions = '',
  });

  final String accountName;
  final String mobileNumber;
  final String qrImageUrl;
  final String instructions;

  bool get isConfigured =>
      mobileNumber.trim().isNotEmpty || qrImageUrl.trim().isNotEmpty;

  factory GcashMerchantConfig.fromJson(Map<String, dynamic> json) {
    return GcashMerchantConfig(
      accountName: _toString(json['accountName'], 'Tagoloan Rides Official'),
      mobileNumber: _toString(json['mobileNumber']),
      qrImageUrl: _toString(json['qrImageUrl']),
      instructions: _toString(json['instructions']),
    );
  }

  Map<String, dynamic> toJson() => {
    'accountName': accountName,
    'mobileNumber': mobileNumber,
    'qrImageUrl': qrImageUrl,
    'instructions': instructions,
  };
}

@immutable
class SystemSettings {
  const SystemSettings({
    required this.platformName,
    required this.operatingAreas,
    required this.supportEmail,
    required this.supportPhone,
    required this.emergencyHotline,
    required this.notificationsEnabled,
    required this.autoAssignEnabled,
    required this.updatedAt,
    this.gcashMerchant,
  });

  final String platformName;
  final List<String> operatingAreas;
  final String supportEmail;
  final String supportPhone;
  final String emergencyHotline;
  final bool notificationsEnabled;
  final bool autoAssignEnabled;
  final GcashMerchantConfig? gcashMerchant;
  final String updatedAt;

  factory SystemSettings.fromJson(Map<String, dynamic> json) {
    return SystemSettings(
      platformName: _toString(json['platformName'], 'Tagoloan Ride'),
      operatingAreas: (json['operatingAreas'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      supportEmail: _toString(json['supportEmail']),
      supportPhone: _toString(json['supportPhone']),
      emergencyHotline: _toString(json['emergencyHotline']),
      notificationsEnabled: _toBool(json['notificationsEnabled'], true),
      autoAssignEnabled: _toBool(json['autoAssignEnabled'], true),
      gcashMerchant: json['gcashMerchant'] is Map<String, dynamic>
          ? GcashMerchantConfig.fromJson(
              json['gcashMerchant'] as Map<String, dynamic>,
            )
          : null,
      updatedAt: _toString(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => {
    'platformName': platformName,
    'operatingAreas': operatingAreas,
    'supportEmail': supportEmail,
    'supportPhone': supportPhone,
    'emergencyHotline': emergencyHotline,
    'notificationsEnabled': notificationsEnabled,
    'autoAssignEnabled': autoAssignEnabled,
    if (gcashMerchant != null) 'gcashMerchant': gcashMerchant!.toJson(),
  };
}

@immutable
class NearbyDriverOption {
  const NearbyDriverOption({
    required this.riderId,
    required this.fullName,
    required this.avatarUrl,
    required this.rating,
    required this.smoothRideScore,
    required this.completedTrips,
    required this.vehicle,
    required this.category,
    required this.etaMinutes,
    required this.distanceToPickupKm,
    required this.estimatedFare,
    required this.fareBreakdown,
    required this.currentLocation,
    this.recommendedNearest = false,
    this.categoryMatched = true,
  });

  final String riderId;
  final String fullName;
  final String avatarUrl;
  final double rating;
  final int smoothRideScore;
  final int completedTrips;
  final Vehicle vehicle;
  final RideCategory category;
  final int etaMinutes;
  final double distanceToPickupKm;
  final double estimatedFare;
  final FareBreakdown fareBreakdown;
  final RiderLocation currentLocation;
  final bool recommendedNearest;
  final bool categoryMatched;

  factory NearbyDriverOption.fromJson(Map<String, dynamic> json) {
    return NearbyDriverOption(
      riderId: _toString(json['riderId']),
      fullName: _toString(json['fullName']),
      avatarUrl: _toString(json['avatarUrl']),
      rating: _toDouble(json['rating'], 5.0),
      smoothRideScore: _toInt(json['smoothRideScore'], 98),
      completedTrips: _toInt(json['completedTrips']),
      vehicle: Vehicle.fromJson(
        (json['vehicle'] as Map<String, dynamic>?) ?? const {},
      ),
      category: RideCategory.fromJson(
        (json['category'] as Map<String, dynamic>?) ?? const {},
      ),
      etaMinutes: _toInt(json['etaMinutes'], 4),
      distanceToPickupKm: _toDouble(json['distanceToPickupKm']),
      estimatedFare: _toDouble(json['estimatedFare']),
      fareBreakdown: FareBreakdown.fromJson(
        (json['fareBreakdown'] as Map<String, dynamic>?) ?? const {},
      ),
      currentLocation: RiderLocation.fromJson(
        (json['currentLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      recommendedNearest: _toBool(json['recommendedNearest']),
      categoryMatched: _toBool(json['categoryMatched'], true),
    );
  }
}

@immutable
class AuthSession {
  const AuthSession({
    required this.token,
    required this.user,
    this.passengerProfile,
    this.riderProfile,
    this.vehicle,
    this.documents = const [],
    this.compliance,
  });

  final String token;
  final PublicUser user;
  final PassengerProfile? passengerProfile;
  final RiderProfile? riderProfile;
  final Vehicle? vehicle;
  final List<RiderDocument> documents;
  final RiderComplianceSummary? compliance;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      token: _toString(json['token']),
      user: PublicUser.fromJson(
        (json['user'] as Map<String, dynamic>?) ?? const {},
      ),
      passengerProfile: json['passengerProfile'] is Map<String, dynamic>
          ? PassengerProfile.fromJson(
              json['passengerProfile'] as Map<String, dynamic>,
            )
          : null,
      riderProfile: json['riderProfile'] is Map<String, dynamic>
          ? RiderProfile.fromJson(json['riderProfile'] as Map<String, dynamic>)
          : null,
      vehicle: json['vehicle'] is Map<String, dynamic>
          ? Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>)
          : null,
      documents: (json['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RiderDocument.fromJson)
          .toList(),
      compliance: json['compliance'] is Map<String, dynamic>
          ? RiderComplianceSummary.fromJson(
              json['compliance'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  AuthSession copyWith({
    PassengerProfile? passengerProfile,
    RiderProfile? riderProfile,
    List<RiderDocument>? documents,
    RiderComplianceSummary? compliance,
  }) {
    return AuthSession(
      token: token,
      user: user,
      passengerProfile: passengerProfile ?? this.passengerProfile,
      riderProfile: riderProfile ?? this.riderProfile,
      vehicle: vehicle,
      documents: documents ?? this.documents,
      compliance: compliance ?? this.compliance,
    );
  }
}

@immutable
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.latestVersion,
    required this.minSupportedVersion,
    required this.buildNumber,
    required this.minBuildNumber,
    required this.forceUpdate,
    required this.releaseNotes,
    required this.apkFileName,
    required this.apkDownloadUrl,
    this.apkAvailable = false,
    this.apkSizeMb = 0,
    this.updatedBy,
    this.updatedAt = '',
  });

  final String latestVersion;
  final String minSupportedVersion;
  final int buildNumber;
  final int minBuildNumber;
  final bool forceUpdate;
  final String releaseNotes;
  final String apkFileName;
  final String apkDownloadUrl;
  final bool apkAvailable;
  final double apkSizeMb;
  final String? updatedBy;
  final String updatedAt;

  factory AppReleaseInfo.fromJson(Map<String, dynamic> json) {
    return AppReleaseInfo(
      latestVersion: _toString(json['latestVersion'], '1.0.0'),
      minSupportedVersion: _toString(json['minSupportedVersion'], '1.0.0'),
      buildNumber: _toInt(json['buildNumber'], 1),
      minBuildNumber: _toInt(json['minBuildNumber'], 1),
      forceUpdate: _toBool(json['forceUpdate'], true),
      releaseNotes: _toString(json['releaseNotes']),
      apkFileName: _toString(json['apkFileName'], 'TagoloanRides-latest.apk'),
      apkDownloadUrl: _toString(
        json['apkDownloadUrl'],
        '/downloads/TagoloanRides-latest.apk',
      ),
      apkAvailable: _toBool(json['apkAvailable']),
      apkSizeMb: _toDouble(json['apkSizeMb']),
      updatedBy: json['updatedBy']?.toString(),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class UserFeedbackModel {
  const UserFeedbackModel({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.userPhone,
    required this.userRole,
    required this.category,
    required this.rating,
    required this.subject,
    required this.comment,
    required this.priority,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.desiredFeature,
    this.adminReply,
    this.repliedBy,
    this.repliedAt,
    this.appVersion,
  });

  final String id;
  final String userId;
  final String userName;
  final String userEmail;
  final String userPhone;
  final String userRole; // 'passenger' | 'rider'
  final String category; // 'app_upgrade' | 'customer_service' | 'bug_report' | 'service_feedback' | 'safety'
  final int rating;
  final String subject;
  final String comment;
  final String? desiredFeature;
  final String priority; // 'low' | 'normal' | 'high'
  final String status; // 'open' | 'reviewing' | 'planned' | 'implemented' | 'resolved'
  final String? adminReply;
  final String? repliedBy;
  final String? repliedAt;
  final String? appVersion;
  final String createdAt;
  final String updatedAt;

  String get categoryLabel {
    switch (category) {
      case 'app_upgrade':
        return 'App Upgrade';
      case 'customer_service':
        return 'Customer Service';
      case 'bug_report':
        return 'Bug Report';
      case 'service_feedback':
        return 'Service Feedback';
      case 'safety':
        return 'Safety';
      default:
        return category;
    }
  }

  factory UserFeedbackModel.fromJson(Map<String, dynamic> json) {
    return UserFeedbackModel(
      id: _toString(json['id']),
      userId: _toString(json['userId']),
      userName: _toString(json['userName']),
      userEmail: _toString(json['userEmail']),
      userPhone: _toString(json['userPhone']),
      userRole: _toString(json['userRole'], 'passenger'),
      category: _toString(json['category'], 'app_upgrade'),
      rating: _toInt(json['rating'], 5),
      subject: _toString(json['subject']),
      comment: _toString(json['comment']),
      desiredFeature: json['desiredFeature']?.toString(),
      priority: _toString(json['priority'], 'normal'),
      status: _toString(json['status'], 'open'),
      adminReply: json['adminReply']?.toString(),
      repliedBy: json['repliedBy']?.toString(),
      repliedAt: json['repliedAt']?.toString(),
      appVersion: json['appVersion']?.toString(),
      createdAt: _toString(json['createdAt']),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class AdminFeedbackOverview {
  const AdminFeedbackOverview({
    required this.feedback,
    required this.total,
    required this.openCount,
    required this.upgradeRequestsCount,
    required this.customerServiceCount,
    required this.avgRating,
    required this.passengerCount,
    required this.riderCount,
  });

  final List<UserFeedbackModel> feedback;
  final int total;
  final int openCount;
  final int upgradeRequestsCount;
  final int customerServiceCount;
  final double avgRating;
  final int passengerCount;
  final int riderCount;

  factory AdminFeedbackOverview.fromJson(Map<String, dynamic> json) {
    final summary = (json['summary'] as Map<String, dynamic>?) ?? const {};
    return AdminFeedbackOverview(
      feedback: (json['feedback'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(UserFeedbackModel.fromJson)
          .toList(),
      total: _toInt(summary['total']),
      openCount: _toInt(summary['openCount']),
      upgradeRequestsCount: _toInt(summary['upgradeRequestsCount']),
      customerServiceCount: _toInt(summary['customerServiceCount']),
      avgRating: _toDouble(summary['avgRating']),
      passengerCount: _toInt(summary['passengerCount']),
      riderCount: _toInt(summary['riderCount']),
    );
  }
}

@immutable
@immutable
class GcashGatewayStatus {
  const GcashGatewayStatus({
    required this.configured,
    required this.mode,
    required this.webhookSecured,
  });

  final bool configured;
  final String mode; // 'live' | 'test' | 'unconfigured'
  final bool webhookSecured;

  bool get isLive => configured && mode == 'live';
  bool get isTest => configured && mode == 'test';

  factory GcashGatewayStatus.fromJson(Map<String, dynamic> json) {
    return GcashGatewayStatus(
      configured: _toBool(json['configured']),
      mode: _toString(json['mode'], 'unconfigured'),
      webhookSecured: _toBool(json['webhookSecured']),
    );
  }
}

class BootstrapConfig {
  const BootstrapConfig({
    required this.categories,
    required this.fareRule,
    required this.locations,
    required this.settings,
    this.appRelease,
    this.gcashGateway,
  });

  final List<RideCategory> categories;
  final FareRule fareRule;
  final List<GeoPoint> locations;
  final SystemSettings settings;
  final AppReleaseInfo? appRelease;
  final GcashGatewayStatus? gcashGateway;

  factory BootstrapConfig.fromJson(Map<String, dynamic> json) {
    return BootstrapConfig(
      categories: (json['categories'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RideCategory.fromJson)
          .toList(),
      fareRule: FareRule.fromJson(
        (json['fareRule'] as Map<String, dynamic>?) ?? const {},
      ),
      locations: (json['locations'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(GeoPoint.fromJson)
          .toList(),
      settings: SystemSettings.fromJson(
        (json['settings'] as Map<String, dynamic>?) ?? const {},
      ),
      appRelease: json['appRelease'] is Map<String, dynamic>
          ? AppReleaseInfo.fromJson(json['appRelease'] as Map<String, dynamic>)
          : null,
      gcashGateway: json['gcashGateway'] is Map<String, dynamic>
          ? GcashGatewayStatus.fromJson(
              json['gcashGateway'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

@immutable
class AuthStatusResponse {
  const AuthStatusResponse({
    required this.hasAdmin,
    required this.envPasscodeConfigured,
  });

  final bool hasAdmin;
  final bool envPasscodeConfigured;

  factory AuthStatusResponse.fromJson(Map<String, dynamic> json) {
    return AuthStatusResponse(
      hasAdmin: _toBool(json['hasAdmin']),
      envPasscodeConfigured: _toBool(json['envPasscodeConfigured']),
    );
  }
}

@immutable
class OtpRequestResponse {
  const OtpRequestResponse({
    required this.sent,
    required this.message,
    this.maskedEmail,
    this.deliveryChannel = 'local_outbox',
    this.resendCooldownSec = 30,
    this.devPreviewCode,
  });

  final bool sent;
  final String message;
  final String? maskedEmail;
  final String deliveryChannel;
  final int resendCooldownSec;
  final String? devPreviewCode;

  factory OtpRequestResponse.fromJson(Map<String, dynamic> json) {
    return OtpRequestResponse(
      sent: _toBool(json['sent']),
      message: _toString(json['message']),
      maskedEmail: json['maskedEmail']?.toString(),
      deliveryChannel: _toString(json['deliveryChannel'], 'local_outbox'),
      resendCooldownSec: _toInt(json['resendCooldownSec'], 30),
      devPreviewCode: json['devPreviewCode']?.toString(),
    );
  }
}

@immutable
class OtpChallengeResponse {
  const OtpChallengeResponse({
    required this.challengeToken,
    required this.purpose,
    required this.maskedEmail,
    required this.deliveryChannel,
    required this.resendCooldownSec,
    required this.message,
    this.accountCreated = false,
    this.emailDelivered = true,
    this.devPreviewCode,
  });

  final String challengeToken;
  final String purpose; // 'verify_email' | 'login_2fa'
  final String maskedEmail;
  final String deliveryChannel; // 'smtp' | 'local_outbox'
  final int resendCooldownSec;
  final String message;
  final bool accountCreated;
  final bool emailDelivered;
  final String? devPreviewCode;

  factory OtpChallengeResponse.fromJson(Map<String, dynamic> json) {
    return OtpChallengeResponse(
      challengeToken: _toString(json['challengeToken']),
      purpose: _toString(json['purpose'], 'login_2fa'),
      maskedEmail: _toString(json['maskedEmail']),
      deliveryChannel: _toString(json['deliveryChannel'], 'local_outbox'),
      resendCooldownSec: _toInt(json['resendCooldownSec'], 30),
      message: _toString(json['message']),
      accountCreated: _toBool(json['accountCreated']),
      emailDelivered: _toBool(json['emailDelivered'], true),
      devPreviewCode: json['devPreviewCode']?.toString(),
    );
  }
}

@immutable
class LoginResult {
  const LoginResult({this.session, this.otpChallenge});

  final AuthSession? session;
  final OtpChallengeResponse? otpChallenge;

  bool get requiresOtp => otpChallenge != null;
}

@immutable
class RiderRequestsResponse {
  const RiderRequestsResponse({
    required this.verificationBlocked,
    required this.verificationStatus,
    required this.incomingRequests,
    required this.myBookings,
    this.compliance,
  });

  final bool verificationBlocked;
  final String verificationStatus;
  final List<EnrichedBooking> incomingRequests;
  final List<EnrichedBooking> myBookings;
  final RiderComplianceSummary? compliance;

  factory RiderRequestsResponse.fromJson(Map<String, dynamic> json) {
    return RiderRequestsResponse(
      verificationBlocked: _toBool(json['verificationBlocked']),
      verificationStatus: _toString(json['verificationStatus'], 'pending'),
      incomingRequests:
          (json['incomingRequests'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(EnrichedBooking.fromJson)
              .toList(),
      myBookings: (json['myBookings'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(EnrichedBooking.fromJson)
          .toList(),
      compliance: json['compliance'] is Map<String, dynamic>
          ? RiderComplianceSummary.fromJson(
              json['compliance'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

@immutable
class RiderEarningsResponse {
  const RiderEarningsResponse({
    required this.dailyEarnings,
    required this.weeklyEarnings,
    required this.monthlyEarnings,
    required this.totalGross,
    required this.totalCommission,
    required this.totalNet,
    required this.completedTripCount,
    required this.payoutRecords,
  });

  final double dailyEarnings;
  final double weeklyEarnings;
  final double monthlyEarnings;
  final double totalGross;
  final double totalCommission;
  final double totalNet;
  final int completedTripCount;
  final List<TransactionRecord> payoutRecords;

  factory RiderEarningsResponse.fromJson(Map<String, dynamic> json) {
    return RiderEarningsResponse(
      dailyEarnings: _toDouble(json['dailyEarnings']),
      weeklyEarnings: _toDouble(json['weeklyEarnings']),
      monthlyEarnings: _toDouble(json['monthlyEarnings']),
      totalGross: _toDouble(json['totalGross']),
      totalCommission: _toDouble(json['totalCommission']),
      totalNet: _toDouble(json['totalNet']),
      completedTripCount: _toInt(json['completedTripCount']),
      payoutRecords: (json['payoutRecords'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TransactionRecord.fromJson)
          .toList(),
    );
  }
}

@immutable
class AdminKpis {
  const AdminKpis({
    required this.totalPassengers,
    required this.totalRiders,
    required this.activeRiders,
    required this.pendingApplications,
    required this.totalBookings,
    required this.completedTrips,
    required this.cancelledTrips,
    required this.totalRevenue,
    required this.platformCommission,
    required this.pendingPayments,
  });

  final int totalPassengers;
  final int totalRiders;
  final int activeRiders;
  final int pendingApplications;
  final int totalBookings;
  final int completedTrips;
  final int cancelledTrips;
  final double totalRevenue;
  final double platformCommission;
  final int pendingPayments;

  factory AdminKpis.fromJson(Map<String, dynamic> json) {
    return AdminKpis(
      totalPassengers: _toInt(json['totalPassengers']),
      totalRiders: _toInt(json['totalRiders']),
      activeRiders: _toInt(json['activeRiders']),
      pendingApplications: _toInt(json['pendingApplications']),
      totalBookings: _toInt(json['totalBookings']),
      completedTrips: _toInt(json['completedTrips']),
      cancelledTrips: _toInt(json['cancelledTrips']),
      totalRevenue: _toDouble(json['totalRevenue']),
      platformCommission: _toDouble(json['platformCommission']),
      pendingPayments: _toInt(json['pendingPayments']),
    );
  }
}

@immutable
class CategoryStat {
  const CategoryStat({
    required this.categoryId,
    required this.name,
    required this.trips,
    required this.revenue,
  });

  final String categoryId;
  final String name;
  final int trips;
  final double revenue;

  factory CategoryStat.fromJson(Map<String, dynamic> json) {
    return CategoryStat(
      categoryId: _toString(json['categoryId']),
      name: _toString(json['name']),
      trips: _toInt(json['trips']),
      revenue: _toDouble(json['revenue']),
    );
  }
}

@immutable
class AdminRiderLocation {
  const AdminRiderLocation({
    required this.riderId,
    required this.fullName,
    required this.isOnline,
    required this.verificationStatus,
    required this.currentLocation,
    required this.vehicleModel,
    required this.plateNumber,
  });

  final String riderId;
  final String fullName;
  final bool isOnline;
  final String verificationStatus;
  final RiderLocation currentLocation;
  final String vehicleModel;
  final String plateNumber;

  factory AdminRiderLocation.fromJson(Map<String, dynamic> json) {
    return AdminRiderLocation(
      riderId: _toString(json['riderId']),
      fullName: _toString(json['fullName']),
      isOnline: _toBool(json['isOnline']),
      verificationStatus: _toString(json['verificationStatus']),
      currentLocation: RiderLocation.fromJson(
        (json['currentLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      vehicleModel: _toString(json['vehicleModel']),
      plateNumber: _toString(json['plateNumber']),
    );
  }
}

@immutable
class AdminOverviewResponse {
  const AdminOverviewResponse({
    required this.kpis,
    required this.categoryStats,
    required this.riderLocations,
    required this.fareRule,
    required this.categories,
    required this.settings,
  });

  final AdminKpis kpis;
  final List<CategoryStat> categoryStats;
  final List<AdminRiderLocation> riderLocations;
  final FareRule fareRule;
  final List<RideCategory> categories;
  final SystemSettings settings;

  factory AdminOverviewResponse.fromJson(Map<String, dynamic> json) {
    return AdminOverviewResponse(
      kpis: AdminKpis.fromJson(
        (json['kpis'] as Map<String, dynamic>?) ?? const {},
      ),
      categoryStats: (json['categoryStats'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CategoryStat.fromJson)
          .toList(),
      riderLocations: (json['riderLocations'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AdminRiderLocation.fromJson)
          .toList(),
      fareRule: FareRule.fromJson(
        (json['fareRule'] as Map<String, dynamic>?) ?? const {},
      ),
      categories: (json['categories'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RideCategory.fromJson)
          .toList(),
      settings: SystemSettings.fromJson(
        (json['settings'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

@immutable
class AdminUserItem {
  const AdminUserItem({
    required this.user,
    this.passenger,
    this.rider,
    this.vehicle,
  });

  final PublicUser user;
  final PassengerProfile? passenger;
  final RiderProfile? rider;
  final Vehicle? vehicle;

  factory AdminUserItem.fromJson(Map<String, dynamic> json) {
    return AdminUserItem(
      user: PublicUser.fromJson(json),
      passenger: json['passenger'] is Map<String, dynamic>
          ? PassengerProfile.fromJson(json['passenger'] as Map<String, dynamic>)
          : null,
      rider: json['rider'] is Map<String, dynamic>
          ? RiderProfile.fromJson(json['rider'] as Map<String, dynamic>)
          : null,
      vehicle: json['vehicle'] is Map<String, dynamic>
          ? Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>)
          : null,
    );
  }
}

@immutable
class RiderComplianceSummary {
  const RiderComplianceSummary({
    required this.requiredDocTypes,
    required this.submittedDocTypes,
    required this.missingDocTypes,
    required this.allRequirementsMet,
    required this.complianceDeadlineAt,
    required this.remainingMs,
    required this.isExpired,
  });

  final List<String> requiredDocTypes;
  final List<String> submittedDocTypes;
  final List<String> missingDocTypes;
  final bool allRequirementsMet;
  final String complianceDeadlineAt;
  final int remainingMs;
  final bool isExpired;

  String get remainingLabel {
    if (allRequirementsMet) return 'All requirements submitted';
    if (isExpired || remainingMs <= 0) return 'Deadline expired';
    final totalHours = (remainingMs / (1000 * 60 * 60)).floor();
    final days = totalHours ~/ 24;
    final hours = totalHours % 24;
    if (days > 0) return '${days}d ${hours}h left before auto-deletion';
    return '${hours}h left before auto-deletion';
  }

  static String labelForDocType(String docType) {
    switch (docType) {
      case 'profile_photo':
        return 'Clear Profile Picture (Auto Avatar)';
      case 'drivers_license':
        return "Driver's License";
      case 'government_id':
        return 'Clear Valid Government ID';
      case 'vehicle_registration':
        return 'Vehicle Registration (OR/CR)';
      case 'vehicle_photo':
        return 'Vehicle Photo / Inspection Ref';
      case 'franchise_permit':
        return 'Franchise / MTOP Permit';
      default:
        return docType.replaceAll('_', ' ');
    }
  }

  factory RiderComplianceSummary.fromJson(Map<String, dynamic> json) {
    return RiderComplianceSummary(
      requiredDocTypes: (json['requiredDocTypes'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      submittedDocTypes:
          (json['submittedDocTypes'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      missingDocTypes: (json['missingDocTypes'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      allRequirementsMet: _toBool(json['allRequirementsMet']),
      complianceDeadlineAt: _toString(json['complianceDeadlineAt']),
      remainingMs: _toInt(json['remainingMs']),
      isExpired: _toBool(json['isExpired']),
    );
  }
}

@immutable
class RegistrationResult {
  const RegistrationResult({
    this.session,
    this.otpChallenge,
    required this.pendingApproval,
    this.message,
    this.pendingUser,
    this.compliance,
    this.documents = const [],
  });

  final AuthSession? session;
  final OtpChallengeResponse? otpChallenge;
  final bool pendingApproval;
  final String? message;
  final PublicUser? pendingUser;
  final RiderComplianceSummary? compliance;
  final List<RiderDocument> documents;
}

@immutable
class AdminRiderApplication {
  const AdminRiderApplication({
    required this.rider,
    required this.documents,
    this.user,
    this.vehicle,
    this.compliance,
  });

  final RiderProfile rider;
  final PublicUser? user;
  final Vehicle? vehicle;
  final List<RiderDocument> documents;
  final RiderComplianceSummary? compliance;

  factory AdminRiderApplication.fromJson(Map<String, dynamic> json) {
    return AdminRiderApplication(
      rider: RiderProfile.fromJson(
        (json['rider'] as Map<String, dynamic>?) ?? const {},
      ),
      user: json['user'] is Map<String, dynamic>
          ? PublicUser.fromJson(json['user'] as Map<String, dynamic>)
          : null,
      vehicle: json['vehicle'] is Map<String, dynamic>
          ? Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>)
          : null,
      documents: (json['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RiderDocument.fromJson)
          .toList(),
      compliance: json['compliance'] is Map<String, dynamic>
          ? RiderComplianceSummary.fromJson(
              json['compliance'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

// ==================== GAMIFICATION, REWARDS & LEADERBOARDS ====================

@immutable
class MembershipTier {
  const MembershipTier({
    required this.id,
    required this.role,
    required this.slug,
    required this.name,
    required this.minPoints,
    required this.minRides,
    required this.minRating,
    required this.pointsMultiplier,
    required this.benefits,
    required this.badgeColor,
    required this.active,
  });

  final String id;
  final String role;
  final String slug;
  final String name;
  final int minPoints;
  final int minRides;
  final double minRating;
  final double pointsMultiplier;
  final List<String> benefits;
  final String badgeColor;
  final bool active;

  factory MembershipTier.fromJson(Map<String, dynamic> json) {
    return MembershipTier(
      id: _toString(json['id']),
      role: _toString(json['role'], 'passenger'),
      slug: _toString(json['slug'], 'bronze'),
      name: _toString(json['name'], 'Bronze'),
      minPoints: _toInt(json['minPoints']),
      minRides: _toInt(json['minRides']),
      minRating: _toDouble(json['minRating']),
      pointsMultiplier: _toDouble(json['pointsMultiplier'], 1.0),
      benefits: (json['benefits'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      badgeColor: _toString(json['badgeColor'], '#CD7F32'),
      active: _toBool(json['active'], true),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'slug': slug,
    'name': name,
    'minPoints': minPoints,
    'minRides': minRides,
    'minRating': minRating,
    'pointsMultiplier': pointsMultiplier,
    'benefits': benefits,
    'badgeColor': badgeColor,
    'active': active,
  };
}

@immutable
class RewardAccount {
  const RewardAccount({
    required this.userId,
    required this.role,
    required this.currentTierId,
    required this.currentTierSlug,
    required this.availablePoints,
    required this.lifetimePoints,
    required this.redeemedPoints,
    required this.currentStreak,
    required this.longestStreak,
    required this.referralCode,
    required this.referralRewarded,
    required this.monthlyScore,
    required this.updatedAt,
    this.lastRideDate,
    this.referredByUserId,
    this.fullName,
    this.verifiedRides,
  });

  final String userId;
  final String role;
  final String currentTierId;
  final String currentTierSlug;
  final int availablePoints;
  final int lifetimePoints;
  final int redeemedPoints;
  final int currentStreak;
  final int longestStreak;
  final String? lastRideDate;
  final String referralCode;
  final String? referredByUserId;
  final bool referralRewarded;
  final double monthlyScore;
  final String updatedAt;
  final String? fullName;
  final int? verifiedRides;

  factory RewardAccount.fromJson(Map<String, dynamic> json) {
    return RewardAccount(
      userId: _toString(json['userId']),
      role: _toString(json['role'], 'passenger'),
      currentTierId: _toString(json['currentTierId']),
      currentTierSlug: _toString(json['currentTierSlug'], 'bronze'),
      availablePoints: _toInt(json['availablePoints']),
      lifetimePoints: _toInt(json['lifetimePoints']),
      redeemedPoints: _toInt(json['redeemedPoints']),
      currentStreak: _toInt(json['currentStreak']),
      longestStreak: _toInt(json['longestStreak']),
      lastRideDate: json['lastRideDate']?.toString(),
      referralCode: _toString(json['referralCode']),
      referredByUserId: json['referredByUserId']?.toString(),
      referralRewarded: _toBool(json['referralRewarded']),
      monthlyScore: _toDouble(json['monthlyScore']),
      updatedAt: _toString(json['updatedAt']),
      fullName: json['fullName']?.toString(),
      verifiedRides: json['verifiedRides'] != null ? _toInt(json['verifiedRides']) : null,
    );
  }
}

@immutable
class RewardTransaction {
  const RewardTransaction({
    required this.id,
    required this.userId,
    required this.txType,
    required this.pointsDelta,
    required this.description,
    required this.suspicious,
    required this.reviewed,
    required this.createdAt,
    this.bookingId,
  });

  final String id;
  final String userId;
  final String? bookingId;
  final String txType;
  final int pointsDelta;
  final String description;
  final bool suspicious;
  final bool reviewed;
  final String createdAt;

  factory RewardTransaction.fromJson(Map<String, dynamic> json) {
    return RewardTransaction(
      id: _toString(json['id']),
      userId: _toString(json['userId']),
      bookingId: json['bookingId']?.toString(),
      txType: _toString(json['txType'], 'ride_earned'),
      pointsDelta: _toInt(json['pointsDelta']),
      description: _toString(json['description']),
      suspicious: _toBool(json['suspicious']),
      reviewed: _toBool(json['reviewed'], true),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class AchievementDef {
  const AchievementDef({
    required this.id,
    required this.role,
    required this.slug,
    required this.name,
    required this.description,
    required this.iconKey,
    required this.bonusPoints,
    required this.limitedTime,
    required this.active,
  });

  final String id;
  final String role;
  final String slug;
  final String name;
  final String description;
  final String iconKey;
  final int bonusPoints;
  final bool limitedTime;
  final bool active;

  factory AchievementDef.fromJson(Map<String, dynamic> json) {
    return AchievementDef(
      id: _toString(json['id']),
      role: _toString(json['role'], 'rider'),
      slug: _toString(json['slug']),
      name: _toString(json['name']),
      description: _toString(json['description']),
      iconKey: _toString(json['iconKey'], 'star'),
      bonusPoints: _toInt(json['bonusPoints']),
      limitedTime: _toBool(json['limitedTime']),
      active: _toBool(json['active'], true),
    );
  }
}

@immutable
class AchievementBadge {
  const AchievementBadge({
    required this.id,
    required this.userId,
    required this.achievementId,
    required this.slug,
    required this.name,
    required this.description,
    required this.iconKey,
    required this.periodKey,
    required this.limitedTime,
    required this.unlockedAt,
  });

  final String id;
  final String userId;
  final String achievementId;
  final String slug;
  final String name;
  final String description;
  final String iconKey;
  final String periodKey;
  final bool limitedTime;
  final String unlockedAt;

  factory AchievementBadge.fromJson(Map<String, dynamic> json) {
    return AchievementBadge(
      id: _toString(json['id']),
      userId: _toString(json['userId']),
      achievementId: _toString(json['achievementId']),
      slug: _toString(json['slug']),
      name: _toString(json['name']),
      description: _toString(json['description']),
      iconKey: _toString(json['iconKey'], 'star'),
      periodKey: _toString(json['periodKey'], 'lifetime'),
      limitedTime: _toBool(json['limitedTime']),
      unlockedAt: _toString(json['unlockedAt']),
    );
  }
}

@immutable
class RewardVoucher {
  const RewardVoucher({
    required this.id,
    required this.role,
    required this.title,
    required this.description,
    required this.pointsCost,
    required this.discountPhp,
    required this.minTierSlug,
    required this.stock,
    required this.expiresAt,
    required this.active,
  });

  final String id;
  final String role;
  final String title;
  final String description;
  final int pointsCost;
  final double discountPhp;
  final String minTierSlug;
  final int stock;
  final String expiresAt;
  final bool active;

  factory RewardVoucher.fromJson(Map<String, dynamic> json) {
    return RewardVoucher(
      id: _toString(json['id']),
      role: _toString(json['role'], 'passenger'),
      title: _toString(json['title']),
      description: _toString(json['description']),
      pointsCost: _toInt(json['pointsCost']),
      discountPhp: _toDouble(json['discountPhp']),
      minTierSlug: _toString(json['minTierSlug'], 'bronze'),
      stock: _toInt(json['stock']),
      expiresAt: _toString(json['expiresAt']),
      active: _toBool(json['active'], true),
    );
  }
}

@immutable
class VoucherRedemption {
  const VoucherRedemption({
    required this.id,
    required this.voucherId,
    required this.voucherTitle,
    required this.discountPhp,
    required this.userId,
    required this.code,
    required this.status,
    required this.redeemedAt,
    required this.expiresAt,
    this.usedAt,
  });

  final String id;
  final String voucherId;
  final String voucherTitle;
  final double discountPhp;
  final String userId;
  final String code;
  final String status;
  final String redeemedAt;
  final String? usedAt;
  final String expiresAt;

  factory VoucherRedemption.fromJson(Map<String, dynamic> json) {
    return VoucherRedemption(
      id: _toString(json['id']),
      voucherId: _toString(json['voucherId']),
      voucherTitle: _toString(json['voucherTitle']),
      discountPhp: _toDouble(json['discountPhp']),
      userId: _toString(json['userId']),
      code: _toString(json['code']),
      status: _toString(json['status'], 'available'),
      redeemedAt: _toString(json['redeemedAt']),
      usedAt: json['usedAt']?.toString(),
      expiresAt: _toString(json['expiresAt']),
    );
  }
}

@immutable
class GamificationChallenge {
  const GamificationChallenge({
    required this.id,
    required this.role,
    required this.title,
    required this.description,
    required this.cadence,
    required this.metric,
    required this.targetCount,
    required this.bonusPoints,
    required this.startsAt,
    required this.endsAt,
    required this.active,
    this.currentCount = 0,
    this.completed = false,
  });

  final String id;
  final String role;
  final String title;
  final String description;
  final String cadence;
  final String metric;
  final int targetCount;
  final int bonusPoints;
  final String startsAt;
  final String endsAt;
  final bool active;
  final int currentCount;
  final bool completed;

  factory GamificationChallenge.fromJson(Map<String, dynamic> json) {
    return GamificationChallenge(
      id: _toString(json['id']),
      role: _toString(json['role'], 'passenger'),
      title: _toString(json['title']),
      description: _toString(json['description']),
      cadence: _toString(json['cadence'], 'weekly'),
      metric: _toString(json['metric'], 'completed_rides'),
      targetCount: _toInt(json['targetCount'], 1),
      bonusPoints: _toInt(json['bonusPoints']),
      startsAt: _toString(json['startsAt']),
      endsAt: _toString(json['endsAt']),
      active: _toBool(json['active'], true),
      currentCount: _toInt(json['currentCount']),
      completed: _toBool(json['completed']),
    );
  }
}

@immutable
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.monthKey,
    required this.role,
    required this.category,
    required this.userId,
    required this.fullName,
    required this.avatarUrl,
    required this.tierSlug,
    required this.rank,
    required this.score,
    required this.metricValue,
    required this.metricLabel,
    required this.verifiedRides,
    required this.rating,
  });

  final String monthKey;
  final String role;
  final String category;
  final String userId;
  final String fullName;
  final String avatarUrl;
  final String tierSlug;
  final int rank;
  final double score;
  final double metricValue;
  final String metricLabel;
  final int verifiedRides;
  final double rating;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      monthKey: _toString(json['monthKey']),
      role: _toString(json['role'], 'passenger'),
      category: _toString(json['category']),
      userId: _toString(json['userId']),
      fullName: _toString(json['fullName']),
      avatarUrl: _toString(json['avatarUrl']),
      tierSlug: _toString(json['tierSlug'], 'bronze'),
      rank: _toInt(json['rank'], 1),
      score: _toDouble(json['score']),
      metricValue: _toDouble(json['metricValue']),
      metricLabel: _toString(json['metricLabel']),
      verifiedRides: _toInt(json['verifiedRides']),
      rating: _toDouble(json['rating'], 5.0),
    );
  }
}

@immutable
class LeaderboardResponse {
  const LeaderboardResponse({
    required this.monthKey,
    required this.role,
    required this.category,
    required this.availableMonths,
    required this.entries,
  });

  final String monthKey;
  final String role;
  final String category;
  final List<String> availableMonths;
  final List<LeaderboardEntry> entries;

  factory LeaderboardResponse.fromJson(Map<String, dynamic> json) {
    return LeaderboardResponse(
      monthKey: _toString(json['monthKey']),
      role: _toString(json['role'], 'passenger'),
      category: _toString(json['category']),
      availableMonths: (json['availableMonths'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      entries: (json['entries'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LeaderboardEntry.fromJson)
          .toList(),
    );
  }
}

@immutable
class MonthlyAward {
  const MonthlyAward({
    required this.id,
    required this.monthKey,
    required this.awardType,
    required this.userId,
    required this.fullName,
    required this.avatarUrl,
    required this.tierSlug,
    required this.score,
    required this.bonusPoints,
    required this.summary,
    required this.announcedAt,
  });

  final String id;
  final String monthKey;
  final String awardType;
  final String userId;
  final String fullName;
  final String avatarUrl;
  final String tierSlug;
  final double score;
  final int bonusPoints;
  final String summary;
  final String announcedAt;

  factory MonthlyAward.fromJson(Map<String, dynamic> json) {
    return MonthlyAward(
      id: _toString(json['id']),
      monthKey: _toString(json['monthKey']),
      awardType: _toString(json['awardType']),
      userId: _toString(json['userId']),
      fullName: _toString(json['fullName']),
      avatarUrl: _toString(json['avatarUrl']),
      tierSlug: _toString(json['tierSlug'], 'gold'),
      score: _toDouble(json['score']),
      bonusPoints: _toInt(json['bonusPoints']),
      summary: _toString(json['summary']),
      announcedAt: _toString(json['announcedAt']),
    );
  }
}

@immutable
class RiderPerformanceMetrics {
  const RiderPerformanceMetrics({
    required this.score,
    required this.verifiedRides,
    required this.rating,
    required this.completionRatePct,
    required this.safetyScore,
  });

  final double score;
  final int verifiedRides;
  final double rating;
  final double completionRatePct;
  final double safetyScore;

  factory RiderPerformanceMetrics.fromJson(Map<String, dynamic> json) {
    return RiderPerformanceMetrics(
      score: _toDouble(json['score']),
      verifiedRides: _toInt(json['verifiedRides']),
      rating: _toDouble(json['rating'], 5.0),
      completionRatePct: _toDouble(json['completionRatePct'], 100.0),
      safetyScore: _toDouble(json['safetyScore'], 98.0),
    );
  }
}

@immutable
class PromoCampaignInfo {
  const PromoCampaignInfo({
    required this.name,
    required this.multiplier,
    required this.active,
  });

  final String name;
  final double multiplier;
  final bool active;

  factory PromoCampaignInfo.fromJson(Map<String, dynamic> json) {
    return PromoCampaignInfo(
      name: _toString(json['name']),
      multiplier: _toDouble(json['multiplier'], 1.0),
      active: _toBool(json['active']),
    );
  }
}

@immutable
class GamificationDashboard {
  const GamificationDashboard({
    required this.account,
    required this.currentTier,
    required this.allTiers,
    required this.completedRides,
    required this.progressToNextPct,
    required this.pointsToNextTier,
    required this.ridesToNextTier,
    required this.achievements,
    required this.allAchievementDefs,
    required this.availableVouchers,
    required this.myVouchers,
    required this.challenges,
    required this.transactions,
    required this.monthlyAwards,
    required this.promoCampaign,
    this.nextTier,
    this.currentRank,
    this.riderPerformance,
  });

  final RewardAccount account;
  final MembershipTier currentTier;
  final MembershipTier? nextTier;
  final List<MembershipTier> allTiers;
  final int completedRides;
  final int progressToNextPct;
  final int pointsToNextTier;
  final int ridesToNextTier;
  final int? currentRank;
  final RiderPerformanceMetrics? riderPerformance;
  final List<AchievementBadge> achievements;
  final List<AchievementDef> allAchievementDefs;
  final List<RewardVoucher> availableVouchers;
  final List<VoucherRedemption> myVouchers;
  final List<GamificationChallenge> challenges;
  final List<RewardTransaction> transactions;
  final List<MonthlyAward> monthlyAwards;
  final PromoCampaignInfo promoCampaign;

  factory GamificationDashboard.fromJson(Map<String, dynamic> json) {
    return GamificationDashboard(
      account: RewardAccount.fromJson(
        (json['account'] as Map<String, dynamic>?) ?? const {},
      ),
      currentTier: MembershipTier.fromJson(
        (json['currentTier'] as Map<String, dynamic>?) ?? const {},
      ),
      nextTier: json['nextTier'] is Map<String, dynamic>
          ? MembershipTier.fromJson(json['nextTier'] as Map<String, dynamic>)
          : null,
      allTiers: (json['allTiers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MembershipTier.fromJson)
          .toList(),
      completedRides: _toInt(json['completedRides']),
      progressToNextPct: _toInt(json['progressToNextPct']),
      pointsToNextTier: _toInt(json['pointsToNextTier']),
      ridesToNextTier: _toInt(json['ridesToNextTier']),
      currentRank: json['currentRank'] != null ? _toInt(json['currentRank']) : null,
      riderPerformance: json['riderPerformance'] is Map<String, dynamic>
          ? RiderPerformanceMetrics.fromJson(
              json['riderPerformance'] as Map<String, dynamic>,
            )
          : null,
      achievements: (json['achievements'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AchievementBadge.fromJson)
          .toList(),
      allAchievementDefs: (json['allAchievementDefs'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AchievementDef.fromJson)
          .toList(),
      availableVouchers: (json['availableVouchers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RewardVoucher.fromJson)
          .toList(),
      myVouchers: (json['myVouchers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(VoucherRedemption.fromJson)
          .toList(),
      challenges: (json['challenges'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(GamificationChallenge.fromJson)
          .toList(),
      transactions: (json['transactions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RewardTransaction.fromJson)
          .toList(),
      monthlyAwards: (json['monthlyAwards'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyAward.fromJson)
          .toList(),
      promoCampaign: PromoCampaignInfo.fromJson(
        (json['promoCampaign'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

@immutable
class GamificationConfigModel {
  const GamificationConfigModel({
    required this.passengerPointsPerRide,
    required this.riderPointsPerRide,
    required this.streakTargetDays,
    required this.streakBonusPoints,
    required this.referralBonusPoints,
    required this.fiveStarRatingBonus,
    required this.monthlyAwardBonusPoints,
    required this.riderScoreWeightRides,
    required this.riderScoreWeightRating,
    required this.riderScoreWeightReliability,
    required this.riderScoreWeightSafety,
    required this.promoCampaignName,
    required this.promoCampaignMultiplier,
    required this.promoCampaignActive,
    required this.updatedAt,
  });

  final int passengerPointsPerRide;
  final int riderPointsPerRide;
  final int streakTargetDays;
  final int streakBonusPoints;
  final int referralBonusPoints;
  final int fiveStarRatingBonus;
  final int monthlyAwardBonusPoints;
  final double riderScoreWeightRides;
  final double riderScoreWeightRating;
  final double riderScoreWeightReliability;
  final double riderScoreWeightSafety;
  final String promoCampaignName;
  final double promoCampaignMultiplier;
  final bool promoCampaignActive;
  final String updatedAt;

  factory GamificationConfigModel.fromJson(Map<String, dynamic> json) {
    return GamificationConfigModel(
      passengerPointsPerRide: _toInt(json['passengerPointsPerRide'], 50),
      riderPointsPerRide: _toInt(json['riderPointsPerRide'], 40),
      streakTargetDays: _toInt(json['streakTargetDays'], 3),
      streakBonusPoints: _toInt(json['streakBonusPoints'], 75),
      referralBonusPoints: _toInt(json['referralBonusPoints'], 150),
      fiveStarRatingBonus: _toInt(json['fiveStarRatingBonus'], 20),
      monthlyAwardBonusPoints: _toInt(json['monthlyAwardBonusPoints'], 500),
      riderScoreWeightRides: _toDouble(json['riderScoreWeightRides'], 2.5),
      riderScoreWeightRating: _toDouble(json['riderScoreWeightRating'], 25.0),
      riderScoreWeightReliability: _toDouble(json['riderScoreWeightReliability'], 0.8),
      riderScoreWeightSafety: _toDouble(json['riderScoreWeightSafety'], 0.5),
      promoCampaignName: _toString(json['promoCampaignName']),
      promoCampaignMultiplier: _toDouble(json['promoCampaignMultiplier'], 1.5),
      promoCampaignActive: _toBool(json['promoCampaignActive']),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class TierDistributionItem {
  const TierDistributionItem({
    required this.tierId,
    required this.role,
    required this.name,
    required this.slug,
    required this.memberCount,
  });

  final String tierId;
  final String role;
  final String name;
  final String slug;
  final int memberCount;

  factory TierDistributionItem.fromJson(Map<String, dynamic> json) {
    return TierDistributionItem(
      tierId: _toString(json['tierId']),
      role: _toString(json['role'], 'passenger'),
      name: _toString(json['name']),
      slug: _toString(json['slug'], 'bronze'),
      memberCount: _toInt(json['memberCount']),
    );
  }
}

@immutable
class AdminGamificationOverview {
  const AdminGamificationOverview({
    required this.monthKey,
    required this.config,
    required this.tiers,
    required this.vouchers,
    required this.challenges,
    required this.achievements,
    required this.monthlyAwards,
    required this.totalPointsIssued,
    required this.totalPointsRedeemed,
    required this.totalVoucherRedemptions,
    required this.totalAchievementsUnlocked,
    required this.suspiciousCount,
    required this.tierDistribution,
    required this.passengerAccounts,
    required this.riderAccounts,
    required this.suspiciousTransactions,
    required this.topRiders,
    required this.topPassengers,
  });

  final String monthKey;
  final GamificationConfigModel config;
  final List<MembershipTier> tiers;
  final List<RewardVoucher> vouchers;
  final List<GamificationChallenge> challenges;
  final List<AchievementDef> achievements;
  final List<MonthlyAward> monthlyAwards;
  final int totalPointsIssued;
  final int totalPointsRedeemed;
  final int totalVoucherRedemptions;
  final int totalAchievementsUnlocked;
  final int suspiciousCount;
  final List<TierDistributionItem> tierDistribution;
  final List<RewardAccount> passengerAccounts;
  final List<RewardAccount> riderAccounts;
  final List<RewardTransaction> suspiciousTransactions;
  final List<LeaderboardEntry> topRiders;
  final List<LeaderboardEntry> topPassengers;

  factory AdminGamificationOverview.fromJson(Map<String, dynamic> json) {
    final analytics = (json['analytics'] as Map<String, dynamic>?) ?? const {};
    return AdminGamificationOverview(
      monthKey: _toString(json['monthKey']),
      config: GamificationConfigModel.fromJson(
        (json['config'] as Map<String, dynamic>?) ?? const {},
      ),
      tiers: (json['tiers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MembershipTier.fromJson)
          .toList(),
      vouchers: (json['vouchers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RewardVoucher.fromJson)
          .toList(),
      challenges: (json['challenges'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(GamificationChallenge.fromJson)
          .toList(),
      achievements: (json['achievements'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AchievementDef.fromJson)
          .toList(),
      monthlyAwards: (json['monthlyAwards'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyAward.fromJson)
          .toList(),
      totalPointsIssued: _toInt(analytics['totalPointsIssued']),
      totalPointsRedeemed: _toInt(analytics['totalPointsRedeemed']),
      totalVoucherRedemptions: _toInt(analytics['totalVoucherRedemptions']),
      totalAchievementsUnlocked: _toInt(analytics['totalAchievementsUnlocked']),
      suspiciousCount: _toInt(analytics['suspiciousCount']),
      tierDistribution: (analytics['tierDistribution'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TierDistributionItem.fromJson)
          .toList(),
      passengerAccounts: (json['passengerAccounts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RewardAccount.fromJson)
          .toList(),
      riderAccounts: (json['riderAccounts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RewardAccount.fromJson)
          .toList(),
      suspiciousTransactions:
          (json['suspiciousTransactions'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(RewardTransaction.fromJson)
              .toList(),
      topRiders: (json['topRiders'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LeaderboardEntry.fromJson)
          .toList(),
      topPassengers: (json['topPassengers'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LeaderboardEntry.fromJson)
          .toList(),
    );
  }
}

// ==================== PA-SUGO (BUY & DELIVER) MODELS ====================

@immutable
class PasugoStore {
  const PasugoStore({
    required this.id,
    required this.name,
    required this.category,
    required this.barangay,
    required this.address,
    required this.lat,
    required this.lng,
    required this.mapX,
    required this.mapY,
    required this.openHours,
    required this.active,
  });

  final String id;
  final String name;
  final String category;
  final String barangay;
  final String address;
  final double lat;
  final double lng;
  final double mapX;
  final double mapY;
  final String openHours;
  final bool active;

  GeoPoint toGeoPoint() => GeoPoint(
    name: name,
    district: '$barangay, Tagoloan',
    address: address,
    lat: lat,
    lng: lng,
    mapX: mapX,
    mapY: mapY,
  );

  factory PasugoStore.fromJson(Map<String, dynamic> json) {
    return PasugoStore(
      id: _toString(json['id']),
      name: _toString(json['name']),
      category: _toString(json['category'], 'Food & Drinks'),
      barangay: _toString(json['barangay'], 'Poblacion'),
      address: _toString(json['address']),
      lat: _toDouble(json['lat'], 8.5394),
      lng: _toDouble(json['lng'], 124.7538),
      mapX: _toDouble(json['mapX'], 25),
      mapY: _toDouble(json['mapY'], 44),
      openHours: _toString(json['openHours'], '07:00 - 22:00'),
      active: _toBool(json['active'], true),
    );
  }
}

@immutable
class PasugoConfig {
  const PasugoConfig({
    required this.serviceFee,
    required this.baseDeliveryFee,
    required this.perKmDeliveryRate,
    required this.groupHandlingFee,
    required this.maxPurchaseLimit,
    required this.riderCommissionPct,
    required this.permittedCategories,
    required this.updatedAt,
  });

  final double serviceFee;
  final double baseDeliveryFee;
  final double perKmDeliveryRate;
  final double groupHandlingFee;
  final double maxPurchaseLimit;
  final double riderCommissionPct;
  final List<String> permittedCategories;
  final String updatedAt;

  factory PasugoConfig.fromJson(Map<String, dynamic> json) {
    return PasugoConfig(
      serviceFee: _toDouble(json['serviceFee'], 35.0),
      baseDeliveryFee: _toDouble(json['baseDeliveryFee'], 25.0),
      perKmDeliveryRate: _toDouble(json['perKmDeliveryRate'], 10.0),
      groupHandlingFee: _toDouble(json['groupHandlingFee'], 20.0),
      maxPurchaseLimit: _toDouble(json['maxPurchaseLimit'], 3000.0),
      riderCommissionPct: _toDouble(json['riderCommissionPct'], 15.0),
      permittedCategories:
          (json['permittedCategories'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class PasugoItem {
  const PasugoItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.variantSize,
    required this.estimatedPrice,
    required this.instructions,
    required this.status,
    this.actualPrice,
  });

  final String id;
  final String name;
  final int quantity;
  final String variantSize;
  final double estimatedPrice;
  final double? actualPrice;
  final String instructions;
  final String status;

  factory PasugoItem.fromJson(Map<String, dynamic> json) {
    return PasugoItem(
      id: _toString(json['id']),
      name: _toString(json['name']),
      quantity: _toInt(json['quantity'], 1),
      variantSize: _toString(json['variantSize']),
      estimatedPrice: _toDouble(json['estimatedPrice']),
      actualPrice: json['actualPrice'] == null
          ? null
          : _toDouble(json['actualPrice']),
      instructions: _toString(json['instructions']),
      status: _toString(json['status'], 'pending'),
    );
  }
}

@immutable
class PasugoSubstitution {
  const PasugoSubstitution({
    required this.id,
    required this.itemId,
    required this.originalItemName,
    required this.proposedName,
    required this.proposedPrice,
    required this.notes,
    required this.status,
    required this.createdAt,
    this.respondedAt,
  });

  final String id;
  final String itemId;
  final String originalItemName;
  final String proposedName;
  final double proposedPrice;
  final String notes;
  final String status;
  final String createdAt;
  final String? respondedAt;

  factory PasugoSubstitution.fromJson(Map<String, dynamic> json) {
    return PasugoSubstitution(
      id: _toString(json['id']),
      itemId: _toString(json['itemId']),
      originalItemName: _toString(json['originalItemName']),
      proposedName: _toString(json['proposedName']),
      proposedPrice: _toDouble(json['proposedPrice']),
      notes: _toString(json['notes']),
      status: _toString(json['status'], 'pending'),
      createdAt: _toString(json['createdAt']),
      respondedAt: json['respondedAt']?.toString(),
    );
  }
}

@immutable
class PasugoReceipt {
  const PasugoReceipt({
    required this.id,
    required this.requestId,
    required this.riderId,
    required this.storeName,
    required this.receiptImageUrl,
    required this.actualPurchaseAmount,
    required this.verifiedByAdmin,
    required this.discrepancyFlagged,
    required this.uploadedAt,
    this.adminNotes,
  });

  final String id;
  final String requestId;
  final String riderId;
  final String storeName;
  final String receiptImageUrl;
  final double actualPurchaseAmount;
  final bool verifiedByAdmin;
  final bool discrepancyFlagged;
  final String? adminNotes;
  final String uploadedAt;

  factory PasugoReceipt.fromJson(Map<String, dynamic> json) {
    return PasugoReceipt(
      id: _toString(json['id']),
      requestId: _toString(json['requestId']),
      riderId: _toString(json['riderId']),
      storeName: _toString(json['storeName']),
      receiptImageUrl: _toString(json['receiptImageUrl']),
      actualPurchaseAmount: _toDouble(json['actualPurchaseAmount']),
      verifiedByAdmin: _toBool(json['verifiedByAdmin']),
      discrepancyFlagged: _toBool(json['discrepancyFlagged']),
      adminNotes: json['adminNotes']?.toString(),
      uploadedAt: _toString(json['uploadedAt']),
    );
  }
}

@immutable
class PasugoMessage {
  const PasugoMessage({
    required this.id,
    required this.requestId,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.message,
    required this.messageType,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String message;
  final String messageType;
  final String createdAt;

  factory PasugoMessage.fromJson(Map<String, dynamic> json) {
    return PasugoMessage(
      id: _toString(json['id']),
      requestId: _toString(json['requestId']),
      senderId: _toString(json['senderId']),
      senderName: _toString(json['senderName']),
      senderRole: _toString(json['senderRole'], 'passenger'),
      message: _toString(json['message']),
      messageType: _toString(json['messageType'], 'text'),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class PasugoStatusEntry {
  const PasugoStatusEntry({
    required this.status,
    required this.timestamp,
    required this.note,
  });

  final String status;
  final String timestamp;
  final String note;

  factory PasugoStatusEntry.fromJson(Map<String, dynamic> json) {
    return PasugoStatusEntry(
      status: _toString(json['status']),
      timestamp: _toString(json['timestamp']),
      note: _toString(json['note']),
    );
  }
}

@immutable
class PasugoRequest {
  const PasugoRequest({
    required this.id,
    required this.customerId,
    required this.serviceMode,
    required this.category,
    required this.storeName,
    required this.storeLocation,
    required this.deliveryLocation,
    required this.customerContact,
    required this.deliveryInstructions,
    required this.preferredDeliveryNotes,
    required this.scheduledFor,
    required this.maxBudget,
    required this.allowRiderContact,
    required this.allowSubstitutions,
    required this.requireApprovalForSubs,
    required this.distanceKm,
    required this.estimatedItemsCost,
    required this.serviceFee,
    required this.deliveryFee,
    required this.additionalFee,
    required this.estimatedTotal,
    required this.riderNetEarnings,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.status,
    required this.items,
    required this.substitutions,
    required this.timeline,
    required this.messages,
    required this.createdAt,
    required this.updatedAt,
    this.riderId,
    this.storeId,
    this.actualItemsCost,
    this.finalTotal,
    this.cancellationReason,
    this.receipt,
    this.customerName,
    this.customerPhone,
    this.riderName,
    this.riderPhone,
    this.riderAvatarUrl,
    this.riderLocation,
  });

  final String id;
  final String customerId;
  final String? riderId;
  final String serviceMode;
  final String category;
  final String? storeId;
  final String storeName;
  final GeoPoint storeLocation;
  final GeoPoint deliveryLocation;
  final String customerContact;
  final String deliveryInstructions;
  final String preferredDeliveryNotes;
  final String scheduledFor;
  final double maxBudget;
  final bool allowRiderContact;
  final bool allowSubstitutions;
  final bool requireApprovalForSubs;
  final double distanceKm;
  final double estimatedItemsCost;
  final double? actualItemsCost;
  final double serviceFee;
  final double deliveryFee;
  final double additionalFee;
  final double estimatedTotal;
  final double? finalTotal;
  final double riderNetEarnings;
  final String paymentMethod;
  final String paymentStatus;
  final String status;
  final String? cancellationReason;
  final List<PasugoItem> items;
  final List<PasugoSubstitution> substitutions;
  final PasugoReceipt? receipt;
  final List<PasugoStatusEntry> timeline;
  final List<PasugoMessage> messages;
  final String createdAt;
  final String updatedAt;
  final String? customerName;
  final String? customerPhone;
  final String? riderName;
  final String? riderPhone;
  final String? riderAvatarUrl;
  final RiderLocation? riderLocation;

  bool get isActive => !const [
    'completed',
    'cancelled',
    'failed_purchase',
    'unable_to_complete',
    'refunded',
  ].contains(status);

  static String statusLabel(String s) {
    switch (s) {
      case 'pending_request':
        return 'Pending Request';
      case 'searching_for_rider':
        return 'Searching for Rider';
      case 'rider_assigned':
        return 'Rider Assigned';
      case 'rider_heading_to_store':
        return 'Heading to Store';
      case 'arrived_at_store':
        return 'Arrived at Store';
      case 'purchasing_items':
        return 'Purchasing Items';
      case 'waiting_for_customer_approval':
        return 'Awaiting Approval';
      case 'purchase_completed':
        return 'Purchase Completed';
      case 'heading_to_delivery':
        return 'Heading to Delivery';
      case 'arrived_at_customer':
        return 'Arrived at Destination';
      case 'delivered':
        return 'Delivered';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'failed_purchase':
        return 'Failed Purchase';
      case 'unable_to_complete':
        return 'Unable to Complete';
      case 'refunded':
        return 'Refunded';
      default:
        return s.replaceAll('_', ' ');
    }
  }

  factory PasugoRequest.fromJson(Map<String, dynamic> json) {
    final cust = json['customer'] as Map<String, dynamic>?;
    final rdr = json['rider'] as Map<String, dynamic>?;
    return PasugoRequest(
      id: _toString(json['id']),
      customerId: _toString(json['customerId']),
      riderId: json['riderId']?.toString(),
      serviceMode: _toString(json['serviceMode'], 'standard'),
      category: _toString(json['category'], 'Food & Drinks'),
      storeId: json['storeId']?.toString(),
      storeName: _toString(json['storeName']),
      storeLocation: GeoPoint.fromJson(
        (json['storeLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      deliveryLocation: GeoPoint.fromJson(
        (json['deliveryLocation'] as Map<String, dynamic>?) ?? const {},
      ),
      customerContact: _toString(json['customerContact']),
      deliveryInstructions: _toString(json['deliveryInstructions']),
      preferredDeliveryNotes: _toString(json['preferredDeliveryNotes']),
      scheduledFor: _toString(json['scheduledFor']),
      maxBudget: _toDouble(json['maxBudget']),
      allowRiderContact: _toBool(json['allowRiderContact'], true),
      allowSubstitutions: _toBool(json['allowSubstitutions'], true),
      requireApprovalForSubs: _toBool(json['requireApprovalForSubs'], true),
      distanceKm: _toDouble(json['distanceKm']),
      estimatedItemsCost: _toDouble(json['estimatedItemsCost']),
      actualItemsCost: json['actualItemsCost'] == null
          ? null
          : _toDouble(json['actualItemsCost']),
      serviceFee: _toDouble(json['serviceFee']),
      deliveryFee: _toDouble(json['deliveryFee']),
      additionalFee: _toDouble(json['additionalFee']),
      estimatedTotal: _toDouble(json['estimatedTotal']),
      finalTotal: json['finalTotal'] == null
          ? null
          : _toDouble(json['finalTotal']),
      riderNetEarnings: _toDouble(json['riderNetEarnings']),
      paymentMethod: _toString(json['paymentMethod'], 'cash'),
      paymentStatus: _toString(json['paymentStatus'], 'unpaid'),
      status: _toString(json['status'], 'searching_for_rider'),
      cancellationReason: json['cancellationReason']?.toString(),
      items: (json['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoItem.fromJson)
          .toList(),
      substitutions: (json['substitutions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoSubstitution.fromJson)
          .toList(),
      receipt: json['receipt'] is Map<String, dynamic>
          ? PasugoReceipt.fromJson(json['receipt'] as Map<String, dynamic>)
          : null,
      timeline: (json['timeline'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoStatusEntry.fromJson)
          .toList(),
      messages: (json['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoMessage.fromJson)
          .toList(),
      createdAt: _toString(json['createdAt']),
      updatedAt: _toString(json['updatedAt']),
      customerName: cust?['fullName']?.toString(),
      customerPhone: cust?['phone']?.toString(),
      riderName: rdr?['fullName']?.toString(),
      riderPhone: rdr?['phone']?.toString(),
      riderAvatarUrl: rdr?['avatarUrl']?.toString(),
      riderLocation: rdr?['currentLocation'] is Map<String, dynamic>
          ? RiderLocation.fromJson(
              rdr!['currentLocation'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

@immutable
class AdminPasugoOverview {
  const AdminPasugoOverview({
    required this.totalRequests,
    required this.activeRequests,
    required this.completedRequests,
    required this.cancelledRequests,
    required this.totalVolume,
    required this.totalFees,
    required this.discrepancies,
    required this.config,
    required this.stores,
    required this.requests,
  });

  final int totalRequests;
  final int activeRequests;
  final int completedRequests;
  final int cancelledRequests;
  final double totalVolume;
  final double totalFees;
  final int discrepancies;
  final PasugoConfig config;
  final List<PasugoStore> stores;
  final List<PasugoRequest> requests;

  factory AdminPasugoOverview.fromJson(Map<String, dynamic> json) {
    final k = (json['kpis'] as Map<String, dynamic>?) ?? const {};
    return AdminPasugoOverview(
      totalRequests: _toInt(k['totalRequests']),
      activeRequests: _toInt(k['activeRequests']),
      completedRequests: _toInt(k['completedRequests']),
      cancelledRequests: _toInt(k['cancelledRequests']),
      totalVolume: _toDouble(k['totalVolume']),
      totalFees: _toDouble(k['totalFees']),
      discrepancies: _toInt(k['discrepancies']),
      config: PasugoConfig.fromJson(
        (json['config'] as Map<String, dynamic>?) ?? const {},
      ),
      stores: (json['stores'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoStore.fromJson)
          .toList(),
      requests: (json['requests'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoRequest.fromJson)
          .toList(),
    );
  }
}

// ==================== LIVE TAGOLOAN WEATHER MODEL ====================

@immutable
class WeatherUpdate {
  const WeatherUpdate({
    required this.location,
    required this.temperatureC,
    required this.feelsLikeC,
    required this.humidityPct,
    required this.windKmh,
    required this.precipitationMm,
    required this.weatherCode,
    required this.condition,
    required this.timePeriod,
    required this.isDay,
    required this.isRaining,
    required this.isMidnight,
    required this.headline,
    required this.advisoryMessage,
    required this.riderTip,
    required this.passengerTip,
    required this.alertKey,
    required this.source,
    required this.updatedAt,
  });

  final String location;
  final double temperatureC;
  final double feelsLikeC;
  final int humidityPct;
  final double windKmh;
  final double precipitationMm;
  final int weatherCode;
  final String condition; // sunny | cloudy | rainy | stormy | clear_night | clear_midnight | rainy_midnight
  final String timePeriod; // morning | afternoon | evening | midnight
  final bool isDay;
  final bool isRaining;
  final bool isMidnight;
  final String headline;
  final String advisoryMessage;
  final String riderTip;
  final String passengerTip;
  final String alertKey;
  final String source;
  final String updatedAt;

  factory WeatherUpdate.fromJson(Map<String, dynamic> json) {
    return WeatherUpdate(
      location: _toString(json['location'], 'Tagoloan, Misamis Oriental'),
      temperatureC: _toDouble(json['temperatureC'], 28.0),
      feelsLikeC: _toDouble(json['feelsLikeC'], 30.0),
      humidityPct: _toInt(json['humidityPct'], 75),
      windKmh: _toDouble(json['windKmh'], 8.0),
      precipitationMm: _toDouble(json['precipitationMm']),
      weatherCode: _toInt(json['weatherCode']),
      condition: _toString(json['condition'], 'sunny'),
      timePeriod: _toString(json['timePeriod'], 'afternoon'),
      isDay: _toBool(json['isDay'], true),
      isRaining: _toBool(json['isRaining']),
      isMidnight: _toBool(json['isMidnight']),
      headline: _toString(json['headline'], 'Tagoloan Live Weather'),
      advisoryMessage: _toString(json['advisoryMessage']),
      riderTip: _toString(json['riderTip']),
      passengerTip: _toString(json['passengerTip']),
      alertKey: _toString(json['alertKey']),
      source: _toString(json['source'], 'open-meteo'),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

// ==================== IN-APP MESSENGER MODELS (TEXT & PHOTO ONLY) ====================

@immutable
class MessengerConfigModel {
  const MessengerConfigModel({
    required this.photoSharingEnabled,
    required this.maxPhotoSizeMb,
    required this.allowedMimeTypes,
    required this.retentionDays,
    required this.rateLimitPerMinute,
    required this.updatedAt,
  });

  final bool photoSharingEnabled;
  final double maxPhotoSizeMb;
  final List<String> allowedMimeTypes;
  final int retentionDays;
  final int rateLimitPerMinute;
  final String updatedAt;

  factory MessengerConfigModel.fromJson(Map<String, dynamic> json) {
    return MessengerConfigModel(
      photoSharingEnabled: _toBool(json['photoSharingEnabled'], true),
      maxPhotoSizeMb: _toDouble(json['maxPhotoSizeMb'], 5.0),
      allowedMimeTypes: (json['allowedMimeTypes'] as List<dynamic>? ?? const ['image/jpeg', 'image/png', 'image/webp'])
          .map((e) => e.toString())
          .toList(),
      retentionDays: _toInt(json['retentionDays'], 180),
      rateLimitPerMinute: _toInt(json['rateLimitPerMinute'], 25),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class ChatCounterpart {
  const ChatCounterpart({
    required this.id,
    required this.fullName,
    required this.role,
    required this.avatarUrl,
    required this.isOnline,
    required this.rating,
  });

  final String id;
  final String fullName;
  final String role;
  final String avatarUrl;
  final bool isOnline;
  final double rating;

  factory ChatCounterpart.fromJson(Map<String, dynamic> json) {
    return ChatCounterpart(
      id: _toString(json['id']),
      fullName: _toString(json['fullName']),
      role: _toString(json['role']),
      avatarUrl: _toString(json['avatarUrl']),
      isOnline: _toBool(json['isOnline']),
      rating: _toDouble(json['rating'], 5.0),
    );
  }
}

@immutable
class MessageAttachmentModel {
  const MessageAttachmentModel({
    required this.id,
    required this.conversationId,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.url,
    required this.createdAt,
  });

  final String id;
  final String conversationId;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String url;
  final String createdAt;

  factory MessageAttachmentModel.fromJson(Map<String, dynamic> json) {
    return MessageAttachmentModel(
      id: _toString(json['id']),
      conversationId: _toString(json['conversationId']),
      fileName: _toString(json['fileName']),
      mimeType: _toString(json['mimeType'], 'image/jpeg'),
      sizeBytes: _toInt(json['sizeBytes']),
      url: _toString(json['url']),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class MessageReactionModel {
  const MessageReactionModel({
    required this.userId,
    required this.userName,
    required this.reactionKey,
    required this.emoji,
    required this.createdAt,
  });

  final String userId;
  final String userName;
  final String reactionKey;
  final String emoji;
  final String createdAt;

  factory MessageReactionModel.fromJson(Map<String, dynamic> json) {
    return MessageReactionModel(
      userId: _toString(json['userId']),
      userName: _toString(json['userName']),
      reactionKey: _toString(json['reactionKey'], 'like'),
      emoji: _toString(json['emoji'], '👍'),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.messageType,
    required this.body,
    required this.reactions,
    required this.deliveryStatus,
    required this.createdAt,
    this.clientTempId,
    this.attachment,
    this.deliveredAt,
    this.readAt,
    this.localPending = false,
    this.localFailed = false,
    this.localPhotoDataUrl,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;
  final String senderRole; // 'passenger' | 'rider' | 'system'
  final String messageType; // 'text' | 'photo' | 'emoji' | 'system'
  final String body;
  final String? clientTempId;
  final MessageAttachmentModel? attachment;
  final List<MessageReactionModel> reactions;
  final String deliveryStatus; // 'sent' | 'delivered' | 'read'
  final String? deliveredAt;
  final String? readAt;
  final String createdAt;
  final bool localPending;
  final bool localFailed;
  final String? localPhotoDataUrl;

  ChatMessageModel copyWith({
    List<MessageReactionModel>? reactions,
    String? deliveryStatus,
    String? readAt,
    bool? localPending,
    bool? localFailed,
  }) {
    return ChatMessageModel(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      senderRole: senderRole,
      messageType: messageType,
      body: body,
      clientTempId: clientTempId,
      attachment: attachment,
      reactions: reactions ?? this.reactions,
      deliveryStatus: deliveryStatus ?? this.deliveryStatus,
      deliveredAt: deliveredAt,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
      localPending: localPending ?? this.localPending,
      localFailed: localFailed ?? this.localFailed,
      localPhotoDataUrl: localPhotoDataUrl,
    );
  }

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: _toString(json['id']),
      conversationId: _toString(json['conversationId']),
      senderId: _toString(json['senderId']),
      senderName: _toString(json['senderName']),
      senderRole: _toString(json['senderRole'], 'passenger'),
      messageType: _toString(json['messageType'], 'text'),
      body: _toString(json['body']),
      clientTempId: json['clientTempId']?.toString(),
      attachment: json['attachment'] is Map<String, dynamic>
          ? MessageAttachmentModel.fromJson(
              json['attachment'] as Map<String, dynamic>,
            )
          : null,
      reactions: (json['reactions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MessageReactionModel.fromJson)
          .toList(),
      deliveryStatus: _toString(json['deliveryStatus'], 'sent'),
      deliveredAt: json['deliveredAt']?.toString(),
      readAt: json['readAt']?.toString(),
      createdAt: _toString(json['createdAt']),
    );
  }
}

@immutable
class ChatConversationModel {
  const ChatConversationModel({
    required this.id,
    required this.contextType,
    required this.contextId,
    required this.passengerId,
    required this.riderId,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.contextStatus,
    required this.contextSummary,
    required this.lastMessagePreview,
    required this.unreadCount,
    required this.muted,
    required this.archived,
    required this.notificationsEnabled,
    required this.createdAt,
    required this.updatedAt,
    this.lastMessageAt,
    this.counterpart,
    this.passengerName,
    this.riderName,
  });

  final String id;
  final String contextType; // 'ride' | 'pasugo'
  final String contextId;
  final String passengerId;
  final String riderId;
  final String title;
  final String subtitle;
  final String status;
  final String contextStatus;
  final String contextSummary;
  final String lastMessagePreview;
  final String? lastMessageAt;
  final int unreadCount;
  final bool muted;
  final bool archived;
  final bool notificationsEnabled;
  final ChatCounterpart? counterpart;
  final String? passengerName;
  final String? riderName;
  final String createdAt;
  final String updatedAt;

  factory ChatConversationModel.fromJson(Map<String, dynamic> json) {
    return ChatConversationModel(
      id: _toString(json['id']),
      contextType: _toString(json['contextType'], 'ride'),
      contextId: _toString(json['contextId']),
      passengerId: _toString(json['passengerId']),
      riderId: _toString(json['riderId']),
      title: _toString(json['title']),
      subtitle: _toString(json['subtitle']),
      status: _toString(json['status'], 'active'),
      contextStatus: _toString(json['contextStatus'], 'active'),
      contextSummary: _toString(json['contextSummary']),
      lastMessagePreview: _toString(json['lastMessagePreview']),
      lastMessageAt: json['lastMessageAt']?.toString(),
      unreadCount: _toInt(json['unreadCount']),
      muted: _toBool(json['muted']),
      archived: _toBool(json['archived']),
      notificationsEnabled: _toBool(json['notificationsEnabled'], true),
      counterpart: json['counterpart'] is Map<String, dynamic>
          ? ChatCounterpart.fromJson(
              json['counterpart'] as Map<String, dynamic>,
            )
          : null,
      passengerName: json['passengerName']?.toString(),
      riderName: json['riderName']?.toString(),
      createdAt: _toString(json['createdAt']),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class AdminMessageReportItem {
  const AdminMessageReportItem({
    required this.id,
    required this.conversationId,
    required this.reporterId,
    required this.reportedUserId,
    required this.reporterName,
    required this.reportedUserName,
    required this.reportedUserStatus,
    required this.conversationTitle,
    required this.contextType,
    required this.contextId,
    required this.reason,
    required this.details,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.messageId,
    this.resolutionNotes,
  });

  final String id;
  final String conversationId;
  final String? messageId;
  final String reporterId;
  final String reportedUserId;
  final String reporterName;
  final String reportedUserName;
  final String reportedUserStatus;
  final String conversationTitle;
  final String contextType;
  final String contextId;
  final String reason;
  final String details;
  final String status;
  final String? resolutionNotes;
  final String createdAt;
  final String updatedAt;

  factory AdminMessageReportItem.fromJson(Map<String, dynamic> json) {
    return AdminMessageReportItem(
      id: _toString(json['id']),
      conversationId: _toString(json['conversationId']),
      messageId: json['messageId']?.toString(),
      reporterId: _toString(json['reporterId']),
      reportedUserId: _toString(json['reportedUserId']),
      reporterName: _toString(json['reporterName']),
      reportedUserName: _toString(json['reportedUserName']),
      reportedUserStatus: _toString(json['reportedUserStatus'], 'active'),
      conversationTitle: _toString(json['conversationTitle']),
      contextType: _toString(json['contextType'], 'ride'),
      contextId: _toString(json['contextId']),
      reason: _toString(json['reason']),
      details: _toString(json['details']),
      status: _toString(json['status'], 'open'),
      resolutionNotes: json['resolutionNotes']?.toString(),
      createdAt: _toString(json['createdAt']),
      updatedAt: _toString(json['updatedAt']),
    );
  }
}

@immutable
class AdminMessengerOverview {
  const AdminMessengerOverview({
    required this.totalConversations,
    required this.activeConversations,
    required this.totalMessages,
    required this.photoMessages,
    required this.openReports,
    required this.resolvedReports,
    required this.config,
    required this.reports,
  });

  final int totalConversations;
  final int activeConversations;
  final int totalMessages;
  final int photoMessages;
  final int openReports;
  final int resolvedReports;
  final MessengerConfigModel config;
  final List<AdminMessageReportItem> reports;

  factory AdminMessengerOverview.fromJson(Map<String, dynamic> json) {
    final s = (json['stats'] as Map<String, dynamic>?) ?? const {};
    return AdminMessengerOverview(
      totalConversations: _toInt(s['totalConversations']),
      activeConversations: _toInt(s['activeConversations']),
      totalMessages: _toInt(s['totalMessages']),
      photoMessages: _toInt(s['photoMessages']),
      openReports: _toInt(s['openReports']),
      resolvedReports: _toInt(s['resolvedReports']),
      config: MessengerConfigModel.fromJson(
        (json['config'] as Map<String, dynamic>?) ?? const {},
      ),
      reports: (json['reports'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AdminMessageReportItem.fromJson)
          .toList(),
    );
  }
}

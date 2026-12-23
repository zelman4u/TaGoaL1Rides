import 'dart:math' as math;

import '../../data/models/models.dart';

double _toRad(double deg) => (deg * math.pi) / 180.0;

double roundCurrency(double value) => ((value + 1e-9) * 100).round() / 100.0;

String formatPhp(double amount) => '₱${amount.toStringAsFixed(2)}';

/// Great-circle distance in kilometers using the Haversine formula with urban road factor.
double haversineDistanceKm({
  required double lat1,
  required double lng1,
  required double lat2,
  required double lng2,
}) {
  const earthRadiusKm = 6371.0;
  final dLat = _toRad(lat2 - lat1);
  final dLng = _toRad(lng2 - lng1);
  final rLat1 = _toRad(lat1);
  final rLat2 = _toRad(lat2);

  final sinDLat = math.sin(dLat / 2);
  final sinDLng = math.sin(dLng / 2);

  final h =
      sinDLat * sinDLat + math.cos(rLat1) * math.cos(rLat2) * sinDLng * sinDLng;
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  const roadFactor = 1.24;
  return math.max(0.5, roundCurrency(earthRadiusKm * c * roadFactor));
}

int estimateTravelMinutes(double distanceKm, String categorySlug) {
  const speedMap = <String, double>{
    'motorcycle': 32,
    'car': 26,
    'tricycle': 20,
    'premium': 28,
  };
  final speed = speedMap[categorySlug] ?? 25.0;
  final rawMinutes = (distanceKm / speed) * 60.0;
  return math.max(4, (rawMinutes + 2).round());
}

FareBreakdown calculateFareBreakdown({
  required double distanceKm,
  required int durationMinutes,
  int waitingMinutes = 0,
  required double baseFareMultiplier,
  required double perKmMultiplier,
  required FareRule fareRule,
  String rideMode = 'single',
}) {
  final safeDist = math.max(0.0, distanceKm);
  final safeDur = math.max(0, durationMinutes);
  final safeWait = math.max(0, waitingMinutes);
  final groupDiscount = rideMode == 'group' ? 0.88 : 1.0;

  final baseFare = roundCurrency(fareRule.baseFare * baseFareMultiplier);
  final distanceFare = roundCurrency(
    safeDist * fareRule.perKmRate * perKmMultiplier,
  );
  final timeFare = roundCurrency(safeDur * fareRule.perMinuteRate);
  final waitingFare = roundCurrency(safeWait * fareRule.waitingChargePerMin);

  final rawSubtotal = roundCurrency(
    (baseFare + distanceFare + timeFare + waitingFare) * groupDiscount,
  );
  final minFloor = roundCurrency(fareRule.minimumFare * baseFareMultiplier);
  final minimumApplied = rawSubtotal < minFloor;
  final totalFare = minimumApplied ? minFloor : rawSubtotal;

  final commissionRate = (fareRule.platformCommissionPct / 100.0).clamp(
    0.0,
    0.5,
  );
  final platformCommission = roundCurrency(totalFare * commissionRate);
  final riderNetEarnings = roundCurrency(totalFare - platformCommission);

  return FareBreakdown(
    baseFare: baseFare,
    distanceFare: distanceFare,
    timeFare: timeFare,
    waitingFare: waitingFare,
    subtotal: rawSubtotal,
    minimumApplied: minimumApplied,
    totalFare: totalFare,
    platformCommission: platformCommission,
    riderNetEarnings: riderNetEarnings,
  );
}

class CancellationDecision {
  const CancellationDecision({
    required this.allowed,
    required this.fee,
    this.reason,
  });

  final bool allowed;
  final double fee;
  final String? reason;
}

CancellationDecision calculateCancellationFee({
  required String status,
  required FareRule fareRule,
  required int elapsedSinceAssignedSec,
  required String cancelledBy,
}) {
  if (status == 'completed' || status == 'cancelled') {
    return CancellationDecision(
      allowed: false,
      fee: 0,
      reason: 'Cannot cancel a booking that is already $status.',
    );
  }
  if (status == 'started') {
    return const CancellationDecision(
      allowed: false,
      fee: 0,
      reason:
          'Trip is already in progress. Complete trip or trigger safety assistance.',
    );
  }
  if (cancelledBy == 'admin' || status == 'searching') {
    return const CancellationDecision(allowed: true, fee: 0);
  }
  if (cancelledBy == 'passenger' &&
      (status == 'arrived' ||
          elapsedSinceAssignedSec > fareRule.freeCancelWindowSec)) {
    return CancellationDecision(
      allowed: true,
      fee: roundCurrency(fareRule.cancellationFee),
    );
  }
  return const CancellationDecision(allowed: true, fee: 0);
}

const Map<String, List<String>> _riderTransitions = {
  'searching': ['assigned'],
  'assigned': ['arriving', 'arrived'],
  'arriving': ['arrived'],
  'arrived': ['started'],
  'started': ['completed'],
  'completed': [],
  'cancelled': [],
};

class TransitionValidation {
  const TransitionValidation({required this.valid, this.error});

  final bool valid;
  final String? error;
}

TransitionValidation canTransitionBookingStatus({
  required String current,
  required String next,
  required String actorRole,
}) {
  if (current == next) {
    return TransitionValidation(
      valid: false,
      error: 'Booking is already in $current status.',
    );
  }
  if (next == 'cancelled') {
    if (current == 'completed' ||
        current == 'cancelled' ||
        current == 'started') {
      return TransitionValidation(
        valid: false,
        error: 'Cannot cancel booking from $current status.',
      );
    }
    return const TransitionValidation(valid: true);
  }
  if (actorRole == 'passenger') {
    return const TransitionValidation(
      valid: false,
      error: 'Passengers cannot advance driver trip execution states.',
    );
  }
  if (actorRole == 'rider' || actorRole == 'admin') {
    final allowed = _riderTransitions[current] ?? const [];
    if (!allowed.contains(next)) {
      return TransitionValidation(
        valid: false,
        error: 'Invalid state transition from $current to $next.',
      );
    }
    return const TransitionValidation(valid: true);
  }
  return const TransitionValidation(
    valid: false,
    error: 'Unauthorized actor role.',
  );
}

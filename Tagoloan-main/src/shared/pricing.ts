import type {
  BookingStatus,
  FareBreakdown,
  FareRule,
  GeoPoint,
  RideCategory,
  UserRole,
} from './types';

function toRad(deg: number): number {
  return (deg * Math.PI) / 180;
}

export function roundCurrency(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

/**
 * Great-circle distance in kilometers using the Haversine formula.
 */
export function haversineDistanceKm(
  a: Pick<GeoPoint, 'lat' | 'lng'>,
  b: Pick<GeoPoint, 'lat' | 'lng'>,
): number {
  const R = 6371;
  const dLat = toRad(b.lat - a.lat);
  const dLng = toRad(b.lng - a.lng);
  const lat1 = toRad(a.lat);
  const lat2 = toRad(b.lat);

  const sinDLat = Math.sin(dLat / 2);
  const sinDLng = Math.sin(dLng / 2);

  const h =
    sinDLat * sinDLat + Math.cos(lat1) * Math.cos(lat2) * sinDLng * sinDLng;
  const c = 2 * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
  const roadFactor = 1.24; // urban road distance correction
  return Math.max(0.5, roundCurrency(R * c * roadFactor));
}

export function estimateTravelMinutes(
  distanceKm: number,
  categorySlug: RideCategory['slug'],
): number {
  const speedMap: Record<RideCategory['slug'], number> = {
    motorcycle: 32,
    car: 26,
    tricycle: 20,
    premium: 28,
  };
  const speed = speedMap[categorySlug] ?? 25;
  const rawMinutes = (distanceKm / speed) * 60;
  return Math.max(4, Math.round(rawMinutes + 2));
}

export function calculateFareBreakdown(input: {
  distanceKm: number;
  durationMinutes: number;
  waitingMinutes?: number;
  category: Pick<RideCategory, 'baseFareMultiplier' | 'perKmMultiplier'>;
  fareRule: FareRule;
  rideMode?: 'single' | 'group';
}): FareBreakdown {
  const distanceKm = Math.max(0, input.distanceKm);
  const durationMinutes = Math.max(0, input.durationMinutes);
  const waitingMinutes = Math.max(0, input.waitingMinutes ?? 0);
  const groupDiscount = input.rideMode === 'group' ? 0.88 : 1;

  const baseFare = roundCurrency(
    input.fareRule.baseFare * input.category.baseFareMultiplier,
  );
  const distanceFare = roundCurrency(
    distanceKm * input.fareRule.perKmRate * input.category.perKmMultiplier,
  );
  const timeFare = roundCurrency(durationMinutes * input.fareRule.perMinuteRate);
  const waitingFare = roundCurrency(
    waitingMinutes * input.fareRule.waitingChargePerMin,
  );

  const rawSubtotal = roundCurrency(
    (baseFare + distanceFare + timeFare + waitingFare) * groupDiscount,
  );
  const minFloor = roundCurrency(
    input.fareRule.minimumFare * input.category.baseFareMultiplier,
  );
  const minimumApplied = rawSubtotal < minFloor;
  const totalFare = minimumApplied ? minFloor : rawSubtotal;

  const commissionRate = Math.min(
    0.5,
    Math.max(0, input.fareRule.platformCommissionPct / 100),
  );
  const platformCommission = roundCurrency(totalFare * commissionRate);
  const riderNetEarnings = roundCurrency(totalFare - platformCommission);

  return {
    baseFare,
    distanceFare,
    timeFare,
    waitingFare,
    subtotal: rawSubtotal,
    minimumApplied,
    totalFare,
    platformCommission,
    riderNetEarnings,
  };
}

export function calculateCancellationFee(input: {
  status: BookingStatus;
  fareRule: FareRule;
  elapsedSinceAssignedSec: number;
  cancelledBy: UserRole;
}): { allowed: boolean; fee: number; reason?: string } {
  if (input.status === 'completed' || input.status === 'cancelled') {
    return {
      allowed: false,
      fee: 0,
      reason: `Cannot cancel a booking that is already ${input.status}.`,
    };
  }
  if (input.status === 'started') {
    return {
      allowed: false,
      fee: 0,
      reason: 'Trip is already in progress. Complete trip or trigger safety assistance.',
    };
  }
  if (input.cancelledBy === 'admin') {
    return { allowed: true, fee: 0 };
  }
  if (input.status === 'searching') {
    return { allowed: true, fee: 0 };
  }
  if (
    input.cancelledBy === 'passenger' &&
    (input.status === 'arrived' ||
      input.elapsedSinceAssignedSec > input.fareRule.freeCancelWindowSec)
  ) {
    return {
      allowed: true,
      fee: roundCurrency(input.fareRule.cancellationFee),
    };
  }
  return { allowed: true, fee: 0 };
}

const RIDER_TRANSITIONS: Record<BookingStatus, BookingStatus[]> = {
  searching: ['assigned'],
  assigned: ['arriving', 'arrived'],
  arriving: ['arrived'],
  arrived: ['started'],
  started: ['completed'],
  completed: [],
  cancelled: [],
};

export function canTransitionBookingStatus(
  current: BookingStatus,
  next: BookingStatus,
  actorRole: UserRole,
): { valid: boolean; error?: string } {
  if (current === next) {
    return { valid: false, error: `Booking is already in ${current} status.` };
  }
  if (next === 'cancelled') {
    if (current === 'completed' || current === 'cancelled' || current === 'started') {
      return {
        valid: false,
        error: `Cannot cancel booking from ${current} status.`,
      };
    }
    return { valid: true };
  }
  if (actorRole === 'passenger') {
    return {
      valid: false,
      error: 'Passengers cannot advance driver trip execution states.',
    };
  }
  if (actorRole === 'rider' || actorRole === 'admin') {
    const allowedNext = RIDER_TRANSITIONS[current] ?? [];
    if (!allowedNext.includes(next)) {
      return {
        valid: false,
        error: `Invalid state transition from ${current} to ${next}.`,
      };
    }
    return { valid: true };
  }
  return { valid: false, error: 'Unauthorized actor role.' };
}

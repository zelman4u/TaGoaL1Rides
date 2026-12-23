import test from 'node:test';
import assert from 'node:assert/strict';
import {
  calculateCancellationFee,
  calculateFareBreakdown,
  canTransitionBookingStatus,
  estimateTravelMinutes,
  haversineDistanceKm,
} from './pricing';
import type { FareRule } from './types';

const SAMPLE_RULE: FareRule = {
  id: 'fare_test',
  baseFare: 3.5,
  perKmRate: 1.5,
  perMinuteRate: 0.2,
  minimumFare: 6.0,
  waitingChargePerMin: 0.35,
  cancellationFee: 3.0,
  freeCancelWindowSec: 120,
  platformCommissionPct: 20,
  currency: 'PHP',
  updatedAt: '2026-12-03T00:00:00.000Z',
};

test('haversineDistanceKm computes realistic Tagoloan route distance', () => {
  const casinglot = { lat: 8.5178, lng: 124.755 };
  const santaAna = { lat: 8.55, lng: 124.78 };
  const km = haversineDistanceKm(casinglot, santaAna);
  assert.ok(km > 3 && km < 8, `Expected 3-8km, got ${km}`);
});

test('calculateFareBreakdown enforces minimum fare and commission split', () => {
  const shortTrip = calculateFareBreakdown({
    distanceKm: 0.8,
    durationMinutes: 4,
    category: { baseFareMultiplier: 1, perKmMultiplier: 1 },
    fareRule: SAMPLE_RULE,
  });
  assert.equal(shortTrip.minimumApplied, true);
  assert.equal(shortTrip.totalFare, 6.0);
  assert.equal(shortTrip.platformCommission, 1.2);
  assert.equal(shortTrip.riderNetEarnings, 4.8);
});

test('calculateFareBreakdown applies category multipliers and waiting charges', () => {
  const premiumTrip = calculateFareBreakdown({
    distanceKm: 10,
    durationMinutes: 25,
    waitingMinutes: 4,
    category: { baseFareMultiplier: 1.5, perKmMultiplier: 1.4 },
    fareRule: SAMPLE_RULE,
  });
  // base: 5.25 + dist: 21.00 + time: 5.00 + wait: 1.40 = 32.65
  assert.equal(premiumTrip.minimumApplied, false);
  assert.equal(premiumTrip.totalFare, 32.65);
  assert.equal(premiumTrip.platformCommission, 6.53);
  assert.equal(premiumTrip.riderNetEarnings, 26.12);
});

test('calculateCancellationFee follows window and status rules', () => {
  const freeSearch = calculateCancellationFee({
    status: 'searching',
    fareRule: SAMPLE_RULE,
    elapsedSinceAssignedSec: 300,
    cancelledBy: 'passenger',
  });
  assert.deepEqual(freeSearch, { allowed: true, fee: 0 });

  const lateCancel = calculateCancellationFee({
    status: 'assigned',
    fareRule: SAMPLE_RULE,
    elapsedSinceAssignedSec: 180,
    cancelledBy: 'passenger',
  });
  assert.deepEqual(lateCancel, { allowed: true, fee: 3.0 });

  const startedBlocked = calculateCancellationFee({
    status: 'started',
    fareRule: SAMPLE_RULE,
    elapsedSinceAssignedSec: 300,
    cancelledBy: 'passenger',
  });
  assert.equal(startedBlocked.allowed, false);
});

test('canTransitionBookingStatus enforces role and state machine rules', () => {
  assert.equal(canTransitionBookingStatus('assigned', 'arrived', 'passenger').valid, false);
  assert.equal(canTransitionBookingStatus('searching', 'completed', 'rider').valid, false);
  assert.equal(canTransitionBookingStatus('assigned', 'arrived', 'rider').valid, true);
  assert.equal(canTransitionBookingStatus('arrived', 'started', 'rider').valid, true);
  assert.equal(canTransitionBookingStatus('started', 'completed', 'rider').valid, true);
  assert.ok(estimateTravelMinutes(15, 'car') >= 4);
});

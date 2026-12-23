import 'package:flutter_test/flutter_test.dart';
import 'package:tagoloan_rides/data/models/models.dart';
import 'package:tagoloan_rides/data/services/platform_guard.dart';
import 'package:tagoloan_rides/domain/use_cases/map_tracker.dart';
import 'package:tagoloan_rides/domain/use_cases/pricing_engine.dart';

void main() {
  const sampleFareRule = FareRule(
    id: 'fare_default',
    baseFare: 3.5,
    perKmRate: 1.45,
    perMinuteRate: 0.2,
    minimumFare: 6.0,
    waitingChargePerMin: 0.35,
    cancellationFee: 3.0,
    freeCancelWindowSec: 120,
    platformCommissionPct: 18,
    currency: 'PHP',
    updatedAt: '2026-01-01T00:00:00Z',
  );

  group('Pricing Engine', () {
    test('haversineDistanceKm computes positive road-adjusted distance', () {
      final km = haversineDistanceKm(
        lat1: 8.5394,
        lng1: 124.7538,
        lat2: 8.5504,
        lng2: 124.7659,
      );
      expect(km, greaterThan(1.5));
      expect(km, lessThan(4.0));
    });

    test('calculateFareBreakdown applies minimum fare and commission split', () {
      final shortTrip = calculateFareBreakdown(
        distanceKm: 0.5,
        durationMinutes: 4,
        baseFareMultiplier: 1.0,
        perKmMultiplier: 1.0,
        fareRule: sampleFareRule,
      );
      expect(shortTrip.minimumApplied, isTrue);
      expect(shortTrip.totalFare, equals(6.0));
      expect(
        roundCurrency(
          shortTrip.platformCommission + shortTrip.riderNetEarnings,
        ),
        equals(shortTrip.totalFare),
      );
    });

    test('group ride applies 12% discount', () {
      final single = calculateFareBreakdown(
        distanceKm: 8.0,
        durationMinutes: 20,
        baseFareMultiplier: 1.0,
        perKmMultiplier: 1.0,
        fareRule: sampleFareRule,
        rideMode: 'single',
      );
      final group = calculateFareBreakdown(
        distanceKm: 8.0,
        durationMinutes: 20,
        baseFareMultiplier: 1.0,
        perKmMultiplier: 1.0,
        fareRule: sampleFareRule,
        rideMode: 'group',
      );
      expect(group.totalFare, lessThan(single.totalFare));
    });

    test('booking state transitions follow strict driver lifecycle', () {
      expect(
        canTransitionBookingStatus(
          current: 'assigned',
          next: 'arriving',
          actorRole: 'rider',
        ).valid,
        isTrue,
      );
      expect(
        canTransitionBookingStatus(
          current: 'assigned',
          next: 'completed',
          actorRole: 'rider',
        ).valid,
        isFalse,
      );
      expect(
        canTransitionBookingStatus(
          current: 'arrived',
          next: 'started',
          actorRole: 'passenger',
        ).valid,
        isFalse,
      );
    });

    test('cancellation fee applies after free window for passengers', () {
      final freeCancel = calculateCancellationFee(
        status: 'assigned',
        fareRule: sampleFareRule,
        elapsedSinceAssignedSec: 45,
        cancelledBy: 'passenger',
      );
      expect(freeCancel.allowed, isTrue);
      expect(freeCancel.fee, equals(0));

      final paidCancel = calculateCancellationFee(
        status: 'assigned',
        fareRule: sampleFareRule,
        elapsedSinceAssignedSec: 180,
        cancelledBy: 'passenger',
      );
      expect(paidCancel.allowed, isTrue);
      expect(paidCancel.fee, equals(3.0));
    });
  });

  group('Map Tracker', () {
    test('projectTagoloanLatLngToPercent stays within bounds', () {
      final pt = projectTagoloanLatLngToPercent(8.5394, 124.7538);
      expect(pt.x, inInclusiveRange(4.0, 96.0));
      expect(pt.y, inInclusiveRange(6.0, 94.0));
    });

    test('evaluateRouteBezierPose interpolates start and end accurately', () {
      const start = MapPoint2D(20, 40);
      const end = MapPoint2D(70, 80);
      final p0 = evaluateRouteBezierPose(start, end, 0.0);
      final p1 = evaluateRouteBezierPose(start, end, 1.0);
      expect(p0.x, closeTo(20, 0.01));
      expect(p0.y, closeTo(40, 0.01));
      expect(p1.x, closeTo(70, 0.01));
      expect(p1.y, closeTo(80, 0.01));
    });
  });

  group('Platform Isolation & Unified Routing Guard', () {
    test('unified auto mode routes all 3 roles to their own portals', () {
      final mode = PlatformGuard.resolveMode(PlatformScope.auto);
      expect(mode, equals(AppPortalMode.unified));
      expect(PlatformGuard.isRoleAllowed('passenger', mode), isTrue);
      expect(PlatformGuard.isRoleAllowed('rider', mode), isTrue);
      expect(PlatformGuard.isRoleAllowed('admin', mode), isTrue);
    });

    test('mobile scope allows passenger and rider only, denies admin', () {
      expect(
        PlatformGuard.isRoleAllowed('passenger', AppPortalMode.mobile),
        isTrue,
      );
      expect(PlatformGuard.isRoleAllowed('rider', AppPortalMode.mobile), isTrue);
      expect(
        PlatformGuard.isRoleAllowed('admin', AppPortalMode.mobile),
        isFalse,
      );
    });

    test('admin scope allows admin only, denies passenger/rider', () {
      expect(PlatformGuard.isRoleAllowed('admin', AppPortalMode.admin), isTrue);
      expect(
        PlatformGuard.isRoleAllowed('passenger', AppPortalMode.admin),
        isFalse,
      );
      expect(
        PlatformGuard.isRoleAllowed('rider', AppPortalMode.admin),
        isFalse,
      );
    });
  });
}

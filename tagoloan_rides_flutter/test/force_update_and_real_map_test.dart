import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagoloan_rides/data/models/models.dart';
import 'package:tagoloan_rides/data/services/api_client.dart';
import 'package:tagoloan_rides/data/services/app_update_service.dart';
import 'package:tagoloan_rides/ui/core/widgets/customer_service_feedback_sheet.dart';
import 'package:tagoloan_rides/ui/core/widgets/force_update_gate.dart';
import 'package:tagoloan_rides/ui/core/widgets/interactive_tagoloan_map.dart';

void main() {
  group('AppUpdateService Force Update logic', () {
    const releaseV2 = AppReleaseInfo(
      latestVersion: '1.1.0',
      minSupportedVersion: '1.0.0',
      buildNumber: 2,
      minBuildNumber: 2,
      forceUpdate: true,
      releaseNotes: 'Real-GPS tracking & Pasa-Buy updates',
      apkFileName: 'TagoloanRides-latest.apk',
      apkDownloadUrl: '/downloads/TagoloanRides-latest.apk',
      apkAvailable: true,
      apkSizeMb: 42.5,
    );

    test('triggers force update on mobile when build is behind server', () {
      expect(
        AppUpdateService.requiresForceUpdate(
          releaseV2,
          currentBuild: 1,
          currentVersion: '1.0.0',
          isMobileOverride: true,
        ),
        isTrue,
      );
    });

    test('does NOT trigger force update when mobile build matches latest', () {
      expect(
        AppUpdateService.requiresForceUpdate(
          releaseV2,
          currentBuild: 2,
          currentVersion: '1.1.0',
          isMobileOverride: true,
        ),
        isFalse,
      );
    });

    test('never locks out Web/Desktop Admin portal', () {
      expect(
        AppUpdateService.requiresForceUpdate(
          releaseV2,
          currentBuild: 1,
          currentVersion: '1.0.0',
          isMobileOverride: false,
        ),
        isFalse,
      );
    });

    test('resolves relative APK download paths cleanly against API base URL', () {
      expect(
        AppUpdateService.resolveDownloadUrl(
          'https://tagoloan.up.railway.app/',
          '/downloads/TagoloanRides-latest.apk',
        ),
        'https://tagoloan.up.railway.app/downloads/TagoloanRides-latest.apk',
      );
    });
  });

  testWidgets('ForceUpdateGate renders without overflow on 320px compact phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const release = AppReleaseInfo(
      latestVersion: '1.2.0',
      minSupportedVersion: '1.2.0',
      buildNumber: 3,
      minBuildNumber: 3,
      forceUpdate: true,
      releaseNotes: 'Mandatory update with Pasa-Buy improvements.',
      apkFileName: 'TagoloanRides-latest.apk',
      apkDownloadUrl: '/downloads/TagoloanRides-latest.apk',
      apkAvailable: true,
      apkSizeMb: 45.0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ForceUpdateGate(
          release: release,
          apiBaseUrl: 'https://tagoloan.up.railway.app',
          onRecheck: () async {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Update Tagoloan Rides'), findsOneWidget);
    expect(find.text('Download Latest APK'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('InteractiveTagoloanMap displays Stationary when speed is 0', (
    tester,
  ) async {
    const pickup = GeoPoint(
      name: 'Tagoloan Municipal Hall',
      district: 'Poblacion',
      address: 'Poblacion, Tagoloan',
      lat: 8.5394,
      lng: 124.7538,
      mapX: 50,
      mapY: 50,
    );
    const dest = GeoPoint(
      name: 'Tagoloan Community College',
      district: 'Baluarte',
      address: 'Baluarte, Tagoloan',
      lat: 8.5407,
      lng: 124.7478,
      mapX: 40,
      mapY: 45,
    );
    const liveTx = LiveTransactionSnapshot(
      bookingId: 'bk_1',
      status: 'started',
      passengerId: 'p1',
      passengerName: 'Ana',
      passengerPhone: '+63917',
      riderId: 'r1',
      riderName: 'Juan Dela Cruz',
      vehicleSlug: 'motorcycle',
      vehicleModel: 'Honda XRM',
      plateNumber: 'TAG-101',
      pickup: pickup,
      destination: dest,
      currentLat: 8.5394,
      currentLng: 124.7538,
      currentMapX: 50,
      currentMapY: 50,
      headingDeg: 0,
      speedKmh: 0,
      progress: 0,
      finalFare: 45,
      paymentMethod: 'cash',
      paymentStatus: 'unpaid',
      trail: [],
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: InteractiveTagoloanMap(
            pickup: pickup,
            destination: dest,
            liveTransaction: liveTx,
            initialVectorMode: true,
            height: 300,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('Stationary'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'CustomerServicePromptCard renders cleanly at 320px compact width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: CustomerServicePromptCard(
                api: ApiClient(),
                role: 'passenger',
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Customer Service & App Upgrades'), findsOneWidget);
      expect(find.text('Comment / Request App Upgrade'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

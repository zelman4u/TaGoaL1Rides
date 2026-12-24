import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/use_cases/map_tracker.dart';
import '../models/models.dart';
import 'server_config.dart';

const String _kBgSyncChannelId = 'tagoloan_bg_sync';
const String _kAlertsChannelId = 'tagoloan_live_alerts';
const String _kWeatherChannelId = 'tagoloan_weather_alerts';
const int _kForegroundServiceNotifId = 8842;

@immutable
class MobilePermissionSnapshot {
  const MobilePermissionSnapshot({
    required this.supported,
    required this.notifications,
    required this.locationWhenInUse,
    required this.locationAlways,
    required this.gallery,
    required this.camera,
    required this.batteryUnrestricted,
    required this.backgroundSyncEnabled,
    required this.backgroundServiceRunning,
  });

  final bool supported;
  final bool notifications;
  final bool locationWhenInUse;
  final bool locationAlways;
  final bool gallery;
  final bool camera;
  final bool batteryUnrestricted;
  final bool backgroundSyncEnabled;
  final bool backgroundServiceRunning;

  bool get allCoreGranted =>
      notifications && locationWhenInUse && locationAlways && gallery;

  static const MobilePermissionSnapshot desktopFallback =
      MobilePermissionSnapshot(
        supported: false,
        notifications: true,
        locationWhenInUse: true,
        locationAlways: true,
        gallery: true,
        camera: true,
        batteryUnrestricted: true,
        backgroundSyncEnabled: false,
        backgroundServiceRunning: false,
      );
}

/// Top-level iOS background fetch entrypoint required by `flutter_background_service`.
@pragma('vm:entry-point')
Future<bool> tagoloanIosBackgroundHandler(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await _runBackgroundSyncCycle(service);
  return true;
}

/// Top-level background isolate entrypoint running even when the mobile app is closed.
@pragma('vm:entry-point')
Future<void> tagoloanBackgroundOnStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();

  final notifications = FlutterLocalNotificationsPlugin();
  await _initLocalNotificationsPlugin(notifications);

  if (service is AndroidServiceInstance) {
    service.on('setAsForeground').listen((_) {
      service.setAsForegroundService();
    });
    service.on('setAsBackground').listen((_) {
      service.setAsBackgroundService();
    });
  }

  Timer? timer;
  service.on('stopService').listen((_) {
    timer?.cancel();
    service.stopSelf();
  });

  // Immediate first sync + every 6 seconds thereafter while running in background
  // so moving riders stay smoothly live on the Admin map under the 12s stationary window.
  await _runBackgroundSyncCycle(service, notifications: notifications);
  timer = Timer.periodic(const Duration(seconds: 6), (_) async {
    await _runBackgroundSyncCycle(service, notifications: notifications);
  });
}

Future<void> _initLocalNotificationsPlugin(
  FlutterLocalNotificationsPlugin plugin,
) async {
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const darwinInit = DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );
  await plugin.initialize(
    const InitializationSettings(android: androidInit, iOS: darwinInit),
  );

  final androidImpl = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  if (androidImpl != null) {
    await androidImpl.createNotificationChannel(
      const AndroidNotificationChannel(
        _kBgSyncChannelId,
        'Tagoloan Ride Always-On Sync',
        description:
            'Keeps live notifications, ride dispatches, Pa-Sugo updates, and GPS active even when the app is closed.',
        importance: Importance.low,
      ),
    );
    await androidImpl.createNotificationChannel(
      const AndroidNotificationChannel(
        _kAlertsChannelId,
        'Tagoloan Ride Live Alerts',
        description:
            'Instant ride requests, driver arrivals, Pa-Sugo substitution approvals, and reward notifications.',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
    await androidImpl.createNotificationChannel(
      const AndroidNotificationChannel(
        _kWeatherChannelId,
        'Tagoloan Weather & Midnight Advisories',
        description:
            'All-time weather updates and alerts when it is raining, sunny, or midnight in Tagoloan.',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
  }
}

Future<void> _runBackgroundSyncCycle(
  ServiceInstance service, {
  FlutterLocalNotificationsPlugin? notifications,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    final enabled = prefs.getBool('tagoloan_bg_sync_enabled') ?? true;
    final token = prefs.getString('tagoloan_auth_token');
    final baseUrl = prefs.getString('tagoloan_api_base_url') ?? '';
    final role = prefs.getString('tagoloan_user_role') ?? '';

    if (!enabled || token == null || token.isEmpty || baseUrl.isEmpty) {
      return;
    }

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };

    // 1. Poll server notifications & deliver native OS heads-up notifications for any new items
    final notifRes = await http
        .get(Uri.parse('$cleanBase/api/notifications'), headers: headers)
        .timeout(const Duration(seconds: 8));
    if (notifRes.statusCode >= 200 && notifRes.statusCode < 300) {
      final decoded = jsonDecode(notifRes.body);
      final list = (decoded is Map<String, dynamic>)
          ? (decoded['notifications'] as List<dynamic>? ?? const [])
          : const <dynamic>[];
      final seen = (prefs.getStringList('tagoloan_seen_notif_ids') ?? const [])
          .toSet();
      bool changed = false;

      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        final id = raw['id']?.toString() ?? '';
        final isRead = raw['read'] == true;
        if (id.isEmpty || isRead || seen.contains(id)) continue;

        seen.add(id);
        changed = true;

        final title = raw['title']?.toString() ?? 'Tagoloan Ride Update';
        final body = raw['message']?.toString() ?? '';
        final plugin = notifications ?? FlutterLocalNotificationsPlugin();
        await plugin.show(
          id.hashCode & 0x7fffffff,
          title,
          body,
          const NotificationDetails(
            android: AndroidNotificationDetails(
              _kAlertsChannelId,
              'Tagoloan Ride Live Alerts',
              channelDescription:
                  'Live ride, Pa-Sugo, and delivery status updates',
              importance: Importance.high,
              priority: Priority.high,
              icon: '@mipmap/ic_launcher',
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
        );
      }

      if (changed) {
        final trimmed = seen.length > 250
            ? seen.toList().sublist(seen.length - 250)
            : seen.toList();
        await prefs.setStringList('tagoloan_seen_notif_ids', trimmed);
      }
    }

    // 2. Poll live Tagoloan Weather & deliver OS weather alerts when raining, sunny, or midnight
    String weatherSummary = '';
    try {
      final weatherRes = await http
          .get(Uri.parse('$cleanBase/api/weather/current'), headers: headers)
          .timeout(const Duration(seconds: 6));
      if (weatherRes.statusCode >= 200 && weatherRes.statusCode < 300) {
        final wJson = jsonDecode(weatherRes.body);
        if (wJson is Map<String, dynamic>) {
          final w = WeatherUpdate.fromJson(wJson);
          weatherSummary = '${w.temperatureC.toStringAsFixed(0)}°C ${w.headline}';
          final lastKey = prefs.getString('tagoloan_last_weather_alert_key') ?? '';
          if (w.alertKey.isNotEmpty && w.alertKey != lastKey) {
            await prefs.setString('tagoloan_last_weather_alert_key', w.alertKey);
            final tip = role == 'rider' ? w.riderTip : w.passengerTip;
            final plugin = notifications ?? FlutterLocalNotificationsPlugin();
            await plugin.show(
              ('weather_${w.alertKey}').hashCode & 0x7fffffff,
              '${w.headline} · ${w.temperatureC.toStringAsFixed(0)}°C',
              '${w.advisoryMessage} $tip'.trim(),
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  _kWeatherChannelId,
                  'Tagoloan Weather & Midnight Advisories',
                  channelDescription:
                      'Live Tagoloan weather updates for rain, sunny skies, and midnight travel',
                  importance: Importance.high,
                  priority: Priority.high,
                  icon: '@mipmap/ic_launcher',
                ),
                iOS: DarwinNotificationDetails(
                  presentAlert: true,
                  presentBadge: true,
                  presentSound: true,
                ),
              ),
            );
          }
        }
      }
    } catch (_) {
      // Keep background cycle resilient if weather fetch times out
    }

    // 3. If signed in as Rider, stream live background GPS coordinates to backend
    String gpsSummary = 'Live alerts active';
    if (role == 'rider') {
      try {
        final locEnabled = await Geolocator.isLocationServiceEnabled();
        final locPerm = await Geolocator.checkPermission();
        if (locEnabled &&
            (locPerm == LocationPermission.always ||
                locPerm == LocationPermission.whileInUse)) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 6),
            ),
          );
          final projected = projectTagoloanLatLngToPercent(
            pos.latitude,
            pos.longitude,
          );
          await http
              .post(
                Uri.parse('$cleanBase/api/rider/location'),
                headers: headers,
                body: jsonEncode({
                  'lat': pos.latitude,
                  'lng': pos.longitude,
                  'mapX': projected.x,
                  'mapY': projected.y,
                }),
              )
              .timeout(const Duration(seconds: 6));
          gpsSummary =
              'Live GPS shared (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
        }
      } catch (_) {
        // Ignore transient GPS timeout inside background cycle
      }
    }

    if (service is AndroidServiceInstance) {
      if (await service.isForegroundService()) {
        final now = DateTime.now();
        final hh = now.hour.toString().padLeft(2, '0');
        final mm = now.minute.toString().padLeft(2, '0');
        await service.setForegroundNotificationInfo(
          title: 'Tagoloan Ride · Always-On Active',
          content: [
            if (weatherSummary.isNotEmpty) weatherSummary,
            gpsSummary,
            'Synced $hh:$mm',
          ].join(' · '),
        );
      }
    }
  } catch (_) {
    // Keep background isolate resilient on offline/timeout conditions
  }
}

/// Manages mobile OS permissions (Notifications, Foreground & Background Location,
/// Gallery/Photos, Camera, Battery Exemption), native local notifications,
/// live GPS capture, and the persistent Always-On background service.
class MobileDeviceService {
  MobileDeviceService._();
  static final MobileDeviceService instance = MobileDeviceService._();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get isMobileNative =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> initialize() async {
    if (_initialized || !isMobileNative) return;
    _initialized = true;

    try {
      await _initLocalNotificationsPlugin(_localNotifications);

      final service = FlutterBackgroundService();
      await service.configure(
        androidConfiguration: AndroidConfiguration(
          onStart: tagoloanBackgroundOnStart,
          autoStart: false,
          autoStartOnBoot: true,
          isForegroundMode: true,
          notificationChannelId: _kBgSyncChannelId,
          initialNotificationTitle: 'Tagoloan Ride · Always-On Active',
          initialNotificationContent:
              'Receiving live ride, Pa-Sugo, and location updates even when closed.',
          foregroundServiceNotificationId: _kForegroundServiceNotifId,
          foregroundServiceTypes: [
            AndroidForegroundType.location,
            AndroidForegroundType.dataSync,
          ],
        ),
        iosConfiguration: IosConfiguration(
          autoStart: false,
          onForeground: tagoloanBackgroundOnStart,
          onBackground: tagoloanIosBackgroundHandler,
        ),
      );
    } catch (_) {
      // Safe guard for unit tests or unsupported emulators
    }
  }

  Future<MobilePermissionSnapshot> checkPermissions() async {
    if (!isMobileNative) return MobilePermissionSnapshot.desktopFallback;

    try {
      final notif = await Permission.notification.isGranted;
      final locUse = await Permission.locationWhenInUse.isGranted;
      final locAlways = await Permission.locationAlways.isGranted;
      final photos = await Permission.photos.isGranted ||
          await Permission.photos.isLimited ||
          await Permission.storage.isGranted;
      final camera = await Permission.camera.isGranted;
      final battery = defaultTargetPlatform == TargetPlatform.android
          ? await Permission.ignoreBatteryOptimizations.isGranted
          : true;
      final bgEnabled = await ServerConfig.loadBackgroundSyncEnabled();
      bool running = false;
      try {
        running = await FlutterBackgroundService().isRunning();
      } catch (_) {}

      return MobilePermissionSnapshot(
        supported: true,
        notifications: notif,
        locationWhenInUse: locUse,
        locationAlways: locAlways,
        gallery: photos,
        camera: camera,
        batteryUnrestricted: battery,
        backgroundSyncEnabled: bgEnabled,
        backgroundServiceRunning: running,
      );
    } catch (_) {
      return MobilePermissionSnapshot.desktopFallback;
    }
  }

  /// Requests all required mobile permissions in the OS-compliant sequence:
  /// 1. Notifications -> 2. Foreground Location -> 3. Always/Background Location
  /// -> 4. Gallery/Photos & Camera -> 5. Unrestricted Battery (Android) -> 6. Start Always-On Background Service.
  Future<MobilePermissionSnapshot> requestAllMobilePermissions() async {
    if (!isMobileNative) return MobilePermissionSnapshot.desktopFallback;
    await initialize();

    try {
      await Permission.notification.request();

      final iosImpl = _localNotifications
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      await iosImpl?.requestPermissions(alert: true, badge: true, sound: true);

      final whenInUse = await Permission.locationWhenInUse.request();
      if (whenInUse.isGranted) {
        // Android 11+ requires locationAlways to be requested AFTER locationWhenInUse is granted
        await Permission.locationAlways.request();
      }

      final photos = await Permission.photos.request();
      if (!photos.isGranted && !photos.isLimited) {
        await Permission.storage.request();
      }
      await Permission.camera.request();

      if (defaultTargetPlatform == TargetPlatform.android) {
        final batteryStatus = await Permission.ignoreBatteryOptimizations.status;
        if (!batteryStatus.isGranted) {
          await Permission.ignoreBatteryOptimizations.request();
        }
      }

      await ServerConfig.saveBackgroundSyncEnabled(true);
      await startBackgroundUpdates();
    } catch (_) {}

    return checkPermissions();
  }

  /// Ensures Gallery (Photos/Storage) or Camera permission is requested before picking media.
  Future<bool> ensureMediaPermission({required bool fromCamera}) async {
    if (!isMobileNative) return true;
    try {
      if (fromCamera) {
        final status = await Permission.camera.request();
        return status.isGranted;
      }
      final photos = await Permission.photos.request();
      if (photos.isGranted || photos.isLimited) return true;
      final storage = await Permission.storage.request();
      return storage.isGranted;
    } catch (_) {
      return true;
    }
  }

  GeoPoint? _cachedGpsPoint;
  GeoPoint? get cachedGpsPoint => _cachedGpsPoint;

  /// Opens a continuous real-time GPS stream (`distanceFilter: 3m`) for riders
  /// so the Admin & Passenger live maps move automatically without manual pings.
  Future<Stream<Position>?> watchLiveGpsStream() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }

      return Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 3,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// Captures the device's live GPS position and wraps it as a Tagoloan `GeoPoint`.
  Future<GeoPoint?> getCurrentGpsPoint() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final projected = projectTagoloanLatLngToPercent(
        pos.latitude,
        pos.longitude,
      );
      final pt = GeoPoint(
        name: 'My Current GPS Location',
        district: 'Live GPS, Tagoloan',
        address:
            'Lat ${pos.latitude.toStringAsFixed(5)}, Lng ${pos.longitude.toStringAsFixed(5)}',
        lat: pos.latitude,
        lng: pos.longitude,
        mapX: projected.x,
        mapY: projected.y,
      );
      _cachedGpsPoint = pt;
      return pt;
    } catch (_) {
      return null;
    }
  }

  Future<void> startBackgroundUpdates() async {
    if (!isMobileNative) return;
    await initialize();
    try {
      final enabled = await ServerConfig.loadBackgroundSyncEnabled();
      if (!enabled) return;
      final service = FlutterBackgroundService();
      final isRunning = await service.isRunning();
      if (!isRunning) {
        await service.startService();
      }
    } catch (_) {}
  }

  Future<void> stopBackgroundUpdates() async {
    if (!isMobileNative) return;
    try {
      final service = FlutterBackgroundService();
      if (await service.isRunning()) {
        service.invoke('stopService');
      }
    } catch (_) {}
  }

  Future<void> showInstantNotification({
    required String dedupId,
    required String title,
    required String body,
  }) async {
    if (!isMobileNative) return;
    await initialize();
    try {
      final seen = await ServerConfig.loadSeenNotificationIds();
      if (seen.contains(dedupId)) return;
      seen.add(dedupId);
      await ServerConfig.saveSeenNotificationIds(seen);

      await _localNotifications.show(
        dedupId.hashCode & 0x7fffffff,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _kAlertsChannelId,
            'Tagoloan Ride Live Alerts',
            channelDescription:
                'Instant ride, Pa-Sugo, and delivery notifications',
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<bool> openSystemAppSettings() async {
    if (!isMobileNative) return false;
    return openAppSettings();
  }
}

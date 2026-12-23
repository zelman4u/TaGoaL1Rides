import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/models.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/ride_repository.dart';
import '../data/services/app_update_service.dart';
import '../data/services/mobile_device_service.dart';
import '../data/services/platform_guard.dart';
import '../data/services/realtime_service.dart';

/// Root State Management Controller (MVVM ChangeNotifier) coordinating
/// authentication session, theme mode, bootstrap config, and real-time notifications.
class AppSessionController extends ChangeNotifier {
  AppSessionController({
    required AuthRepository authRepository,
    required RideRepository rideRepository,
    required this.portalMode,
  }) : _authRepo = authRepository,
       _rideRepo = rideRepository;

  final AuthRepository _authRepo;
  final RideRepository _rideRepo;
  final AppPortalMode portalMode;

  bool _darkMode = false;
  bool _bootSplashDone = false;
  bool _portalTransitioning = false;
  BootstrapConfig? _config;
  AppReleaseInfo? _appRelease;
  AuthSession? _session;
  String? _bootError;
  StreamSubscription<WsEvent>? _wsSub;

  bool get darkMode => _darkMode;
  bool get bootSplashDone => _bootSplashDone;
  bool get portalTransitioning => _portalTransitioning;
  BootstrapConfig? get config => _config;
  AppReleaseInfo? get appRelease => _appRelease ?? _config?.appRelease;
  bool get forceUpdateRequired =>
      AppUpdateService.requiresForceUpdate(appRelease);
  AuthSession? get session => _session;
  String? get bootError => _bootError;

  Future<void> initialize({VoidCallback? onMobileSessionActive}) async {
    _wsSub?.cancel();
    _wsSub = _authRepo.realtime.events.listen(_handleRealtimeEvent);

    final baseUrl = await _authRepo.loadBaseUrl();
    final dark = await _authRepo.loadDarkMode();
    _authRepo.api.setBaseUrl(baseUrl);
    _darkMode = dark;
    notifyListeners();

    await Future.wait([
      loadBootstrapConfig(force: true),
      Future<void>.delayed(const Duration(milliseconds: 3500)),
    ]);

    if (_config != null) {
      final restored = await _authRepo.restoreSession();
      if (restored != null &&
          PlatformGuard.isRoleAllowed(restored.user.role, portalMode)) {
        _session = restored;
        unawaited(MobileDeviceService.instance.startBackgroundUpdates());
        onMobileSessionActive?.call();
      } else if (restored != null) {
        await _authRepo.clearSession();
      }
    }

    _bootSplashDone = true;
    notifyListeners();
  }

  void _handleRealtimeEvent(WsEvent ev) {
    if (ev.type == 'app:update_required' && ev.payload is Map<String, dynamic>) {
      _appRelease = AppReleaseInfo.fromJson(ev.payload as Map<String, dynamic>);
      notifyListeners();
      return;
    }
    if (ev.type == 'config:updated') {
      unawaited(loadBootstrapConfig(force: true));
      return;
    }
    final activeSession = _session;
    if (activeSession == null || !MobileDeviceService.instance.isMobileNative) {
      return;
    }
    if (ev.type == 'weather:updated' && ev.payload is Map<String, dynamic>) {
      final w = WeatherUpdate.fromJson(ev.payload as Map<String, dynamic>);
      final tip = activeSession.user.role == 'rider'
          ? w.riderTip
          : w.passengerTip;
      if (w.alertKey.isNotEmpty) {
        unawaited(
          MobileDeviceService.instance.showInstantNotification(
            dedupId: 'weather_${w.alertKey}',
            title: '${w.headline} · ${w.temperatureC.toStringAsFixed(0)}°C',
            body: '${w.advisoryMessage} $tip'.trim(),
          ),
        );
      }
    } else if (ev.type == 'messenger:message' &&
        ev.payload is Map<String, dynamic>) {
      final p = ev.payload as Map<String, dynamic>;
      final msgRaw = p['message'];
      final convRaw = p['conversation'];
      if (msgRaw is Map<String, dynamic>) {
        final msg = ChatMessageModel.fromJson(msgRaw);
        final muted =
            convRaw is Map<String, dynamic> && convRaw['muted'] == true;
        if (!muted &&
            msg.senderId != activeSession.user.id &&
            msg.senderRole != 'system') {
          final isPhoto = msg.messageType == 'photo';
          final title = msg.senderRole == 'rider'
              ? (isPhoto
                    ? 'Your rider sent you a photo.'
                    : 'You have a new message from your rider.')
              : (isPhoto
                    ? 'Your passenger sent you a photo.'
                    : 'Your passenger sent you a message.');
          unawaited(
            MobileDeviceService.instance.showInstantNotification(
              dedupId: 'chat_msg:${msg.id}',
              title: title,
              body: '${msg.senderName}: ${isPhoto ? '📷 Photo' : msg.body}',
            ),
          );
        }
      }
    } else if (ev.type == 'booking:created' ||
        ev.type == 'booking:priority_request' ||
        ev.type == 'booking:updated' ||
        ev.type == 'pasugo:created' ||
        ev.type == 'pasugo:updated' ||
        ev.type == 'pasugo:message') {
      final dedup =
          'ws_${ev.type}_${DateTime.now().millisecondsSinceEpoch ~/ 3000}';
      final title = ev.type.startsWith('pasugo:')
          ? 'Pa-Sugo Live Update'
          : 'Tagoloan Ride Update';
      final body = ev.type == 'booking:priority_request'
          ? 'A passenger selected you as their preferred nearest rider!'
          : (ev.type == 'pasugo:created'
                ? 'New Pa-Sugo Buy & Deliver errand available nearby.'
                : 'Your ride or Pa-Sugo order status has been updated.');
      unawaited(
        MobileDeviceService.instance.showInstantNotification(
          dedupId: dedup,
          title: title,
          body: body,
        ),
      );
    }
  }

  Future<void> loadBootstrapConfig({bool force = false}) async {
    try {
      _config = await _rideRepo.fetchBootstrapConfig(force: force);
      if (_config?.appRelease != null) {
        _appRelease = _config!.appRelease;
      }
      _bootError = null;
    } catch (e) {
      _bootError = e.toString();
    }
    notifyListeners();
  }

  Future<void> recheckAppVersion() async {
    try {
      _appRelease = await _authRepo.api.getAppVersion();
      notifyListeners();
    } catch (_) {
      await loadBootstrapConfig(force: true);
    }
  }

  Future<void> handleAuthenticated(
    AuthSession session, {
    VoidCallback? onMobileSessionActive,
  }) async {
    await _authRepo.persistSession(session);
    unawaited(MobileDeviceService.instance.startBackgroundUpdates());
    _session = session;
    _portalTransitioning = true;
    notifyListeners();

    await Future<void>.delayed(const Duration(milliseconds: 520));
    _portalTransitioning = false;
    notifyListeners();
    onMobileSessionActive?.call();
  }

  void updateSession(AuthSession next) {
    _session = next;
    notifyListeners();
  }

  Future<void> handleLogout() async {
    await _authRepo.clearSession();
    _session = null;
    _portalTransitioning = false;
    notifyListeners();
  }

  Future<void> toggleDarkMode() async {
    _darkMode = !_darkMode;
    notifyListeners();
    await _authRepo.saveDarkMode(_darkMode);
  }

  Future<void> saveServerUrl(String url) async {
    await _authRepo.saveBaseUrl(url);
    await loadBootstrapConfig(force: true);
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }
}

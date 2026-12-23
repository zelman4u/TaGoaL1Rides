import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'data/services/mobile_device_service.dart';
import 'data/services/platform_guard.dart';

/// Explicit Mobile entrypoint (Passenger & Rider portals only).
/// Useful for running or testing mobile flows on any simulator/device:
/// `flutter run -t lib/main_mobile.dart`
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(MobileDeviceService.instance.initialize());
  runApp(const TagoloanRideApp(scope: PlatformScope.mobile));
}

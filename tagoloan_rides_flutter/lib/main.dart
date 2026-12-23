import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'data/services/mobile_device_service.dart';
import 'data/services/platform_guard.dart';

/// Default multi-platform entrypoint:
/// - Android / iOS -> Mobile App (Passenger & Rider portals only)
/// - Web / Windows / Desktop -> Admin Command Center (Admin portal only)
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(MobileDeviceService.instance.initialize());
  runApp(const TagoloanRideApp(scope: PlatformScope.auto));
}

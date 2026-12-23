import 'package:flutter/material.dart';

import 'app.dart';
import 'data/services/platform_guard.dart';

/// Explicit Admin entrypoint (Web & Windows Admin Command Center only).
/// Useful for running or building the admin web/desktop target:
/// `flutter run -d chrome -t lib/main_admin.dart`
/// `flutter run -d windows -t lib/main_admin.dart`
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TagoloanRideApp(scope: PlatformScope.admin));
}

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';

/// Compile-time mobile application version metadata.
/// Bump via pubspec.yaml AND --dart-define=APP_VERSION=... --dart-define=APP_BUILD_NUMBER=...
/// when publishing a new Android APK release.
const String kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.7',
);

const int kAppBuildNumber = int.fromEnvironment(
  'APP_BUILD_NUMBER',
  defaultValue: 8,
);

class AppUpdateService {
  AppUpdateService._();

  static const MethodChannel _channel = MethodChannel(
    'tagoloan_rides/app_update',
  );

  static bool get isMobileApp =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Compares two dot-separated semver strings (e.g. "1.0.0" vs "1.2.0").
  /// Returns negative if [a] < [b], 0 if equal, positive if [a] > [b].
  static int compareSemver(String a, String b) {
    List<int> parse(String s) {
      final clean = s.split('+').first.split('-').first.trim();
      return clean
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (int i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va - vb;
    }
    return 0;
  }

  /// Determines whether the installed mobile app MUST update before continuing.
  /// Enforces update whenever the server's release has a newer build or version
  /// (when forceUpdate is enabled) or when below minBuildNumber / minSupportedVersion.
  static bool requiresForceUpdate(
    AppReleaseInfo? release, {
    int currentBuild = kAppBuildNumber,
    String currentVersion = kAppVersion,
    bool? isMobileOverride,
  }) {
    if (release == null) return false;
    final mobile = isMobileOverride ?? isMobileApp;
    if (!mobile) return false;

    final belowMinBuild = currentBuild < release.minBuildNumber;
    final belowMinVersion =
        compareSemver(currentVersion, release.minSupportedVersion) < 0;
    if (belowMinBuild || belowMinVersion) return true;

    if (release.forceUpdate) {
      final behindLatestBuild = currentBuild < release.buildNumber;
      final behindLatestVersion =
          compareSemver(currentVersion, release.latestVersion) < 0;
      if (behindLatestBuild || behindLatestVersion) return true;
    }
    return false;
  }

  /// Resolves a relative `/downloads/TagoloanRides-latest.apk` URL against [apiBaseUrl].
  static String resolveDownloadUrl(String apiBaseUrl, String apkDownloadUrl) {
    final trimmed = apkDownloadUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final cleanBase = apiBaseUrl.endsWith('/')
        ? apiBaseUrl.substring(0, apiBaseUrl.length - 1)
        : apiBaseUrl;
    final cleanPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$cleanBase$cleanPath';
  }

  /// Opens the APK download URL in the Android browser / download manager.
  /// Returns true if launched natively, or false if copied to clipboard as fallback.
  static Future<bool> openDownloadUrl(String fullUrl) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final ok = await _channel.invokeMethod<bool>('openDownloadUrl', {
          'url': fullUrl,
        });
        if (ok == true) return true;
      } catch (_) {
        // Fall back to clipboard copy below
      }
    }
    await Clipboard.setData(ClipboardData(text: fullUrl));
    return false;
  }
}

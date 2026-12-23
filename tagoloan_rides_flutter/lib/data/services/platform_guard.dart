/// Portal routing mode for the app:
/// - [unified]: Single login page routing every authenticated user strictly to
///   their own role-isolated portal (`passenger`, `rider`, or `admin`).
/// - [mobile]: Optional build-time scope restricting to Passenger & Rider only.
/// - [admin]: Optional build-time scope restricting to Admin only.
enum AppPortalMode { unified, mobile, admin }

/// Entry-point scope selector:
/// - [auto] (`lib/main.dart`): Unified single login connecting all 3 portals.
/// - [mobile] (`lib/main_mobile.dart`): Dedicated mobile-only build.
/// - [admin] (`lib/main_admin.dart`): Dedicated admin-only build.
enum PlatformScope { auto, unified, mobile, admin }

class PlatformGuard {
  const PlatformGuard._();

  static AppPortalMode resolveMode(PlatformScope scope) {
    switch (scope) {
      case PlatformScope.auto:
      case PlatformScope.unified:
        return AppPortalMode.unified;
      case PlatformScope.mobile:
        return AppPortalMode.mobile;
      case PlatformScope.admin:
        return AppPortalMode.admin;
    }
  }

  static bool isRoleAllowed(String role, AppPortalMode mode) {
    switch (mode) {
      case AppPortalMode.unified:
        return role == 'passenger' || role == 'rider' || role == 'admin';
      case AppPortalMode.mobile:
        return role == 'passenger' || role == 'rider';
      case AppPortalMode.admin:
        return role == 'admin';
    }
  }

  static String roleDeniedMessage(String role, AppPortalMode mode) {
    if (mode == AppPortalMode.mobile && role == 'admin') {
      return 'This account cannot be opened on this mobile build. Please sign in on the web or desktop app.';
    }
    if (mode == AppPortalMode.admin &&
        (role == 'passenger' || role == 'rider')) {
      return 'Passenger and rider accounts are available on the Tagoloan Ride Mobile App.';
    }
    return 'This account is not enabled for this app build.';
  }

  /// Neutral branding subtitle so the unified login screen never reveals portal privileges.
  static String platformLabel(AppPortalMode mode) {
    return 'Tagoloan, Misamis Oriental';
  }
}

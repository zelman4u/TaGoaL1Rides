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
      case PlatformScope.mobile:
        return AppPortalMode.mobile;
      case PlatformScope.admin:
        return AppPortalMode.admin;
      case PlatformScope.unified:
        return AppPortalMode.unified;
      case PlatformScope.auto:
        const envScope = String.fromEnvironment('PLATFORM_SCOPE');
        if (envScope == 'admin') return AppPortalMode.admin;
        if (envScope == 'mobile') return AppPortalMode.mobile;
        return AppPortalMode.unified;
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
      return 'Access denied: This is a ${role == 'rider' ? 'Rider' : 'Passenger'} account, not an Administrator account. Sign in with your Administrator credentials, or use the mobile app for Passenger/Rider accounts.';
    }
    return 'This account is not enabled for this app build.';
  }

  /// Neutral branding subtitle so the unified login screen never reveals portal privileges.
  static String platformLabel(AppPortalMode mode) {
    return 'Tagoloan, Misamis Oriental';
  }
}

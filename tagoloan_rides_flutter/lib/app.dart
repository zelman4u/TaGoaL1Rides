import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;
import 'package:toastification/toastification.dart';

import 'data/repositories/auth_repository.dart';
import 'data/repositories/ride_repository.dart';
import 'data/services/api_client.dart';
import 'data/services/mobile_device_service.dart';
import 'data/services/platform_guard.dart';
import 'data/services/realtime_service.dart';
import 'state/app_session_controller.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/core/widgets/force_update_gate.dart';
import 'ui/core/widgets/mobile_permissions_card.dart';
import 'ui/core/widgets/modern_ux_kit.dart';
import 'ui/core/widgets/motorcycle_splash_loader.dart';
import 'ui/features/admin/views/admin_portal_screen.dart';
import 'ui/features/auth/views/auth_portal_screen.dart';
import 'ui/features/passenger/views/passenger_portal_screen.dart';
import 'ui/features/rider/views/rider_portal_screen.dart';

class TagoloanRideApp extends StatefulWidget {
  const TagoloanRideApp({super.key, this.scope = PlatformScope.auto});

  final PlatformScope scope;

  @override
  State<TagoloanRideApp> createState() => _TagoloanRideAppState();
}

class _TagoloanRideAppState extends State<TagoloanRideApp>
    with WidgetsBindingObserver {
  final ApiClient _api = ApiClient();
  final RealtimeService _realtime = RealtimeService();
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  late final AppPortalMode _portalMode;
  late final AppSessionController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _portalMode = PlatformGuard.resolveMode(widget.scope);
    _controller = AppSessionController(
      authRepository: AuthRepository(api: _api, realtime: _realtime),
      rideRepository: RideRepository(api: _api),
      portalMode: _portalMode,
    );
    unawaited(
      _controller.initialize(
        onMobileSessionActive: _scheduleMobilePermissionOnboarding,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.recheckAppVersion());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _realtime.dispose();
    super.dispose();
  }

  void _scheduleMobilePermissionOnboarding() {
    if (!MobileDeviceService.instance.isMobileNative) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _navKey.currentContext;
      if (ctx != null && ctx.mounted) {
        unawaited(showMobilePermissionsOnboardingDialog(ctx));
      }
    });
  }

  Future<void> _showServerConfigDialog() async {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final ctrl = TextEditingController(text: _api.baseUrl);
    await showModernCrudModal<void>(
      ctx,
      title: 'Connection Settings',
      subtitle: 'Configure your Tagoloan Ride API server endpoint',
      icon: LucideIcons.server,
      accentColor: BrandColors.primary,
      primaryLabel: 'Save & Connect',
      primaryIcon: LucideIcons.check,
      onPrimary: (_) async {
        await _controller.saveServerUrl(ctrl.text);
      },
      bodyBuilder: (_, _) => TextField(
        controller: ctrl,
        decoration: const InputDecoration(
          labelText: 'Server URL',
          hintText: 'http://localhost:3001',
          prefixIcon: Icon(LucideIcons.globe, size: 18),
        ),
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return ToastificationWrapper(
          child: MaterialApp(
            navigatorKey: _navKey,
            title: 'Tagoloan Rides',
            debugShowCheckedModeBanner: false,
            scrollBehavior: const MaterialScrollBehavior().copyWith(
              dragDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
                PointerDeviceKind.unknown,
              },
            ),
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: _controller.darkMode ? ThemeMode.dark : ThemeMode.light,
            builder: (context, child) {
              final media = MediaQuery.of(context);
              // Clamp extreme system font scaling & gently scale down on ultra-compact <350px devices
              // so every mobile screen model renders consistently without clipping or text overflow.
              final baseScale = media.size.width < 350 ? 0.92 : 1.0;
              final clampedScaler = media.textScaler.clamp(
                minScaleFactor: 0.85 * baseScale,
                maxScaleFactor: 1.20 * baseScale,
              );
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return MediaQuery(
                data: media.copyWith(textScaler: clampedScaler),
                child: ShadTheme(
                  data: buildTagoloanShadTheme(isDark: isDark),
                  child: child ?? const SizedBox.shrink(),
                ),
              );
            },
            home: PageTransitionSwitcher(
              duration: const Duration(milliseconds: 380),
              transitionBuilder: (child, primary, secondary) =>
                  FadeThroughTransition(
                    animation: primary,
                    secondaryAnimation: secondary,
                    child: child,
                  ),
              child: _buildHome(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHome() {
    if (!_controller.bootSplashDone) {
      return const MotorcycleSplashLoader(
        key: ValueKey('boot-splash'),
        title: 'TAGOLOAN RIDES',
        subtitle: 'Starting your ride experience...',
      );
    }

    if (_controller.portalTransitioning) {
      return const MotorcycleSplashLoader(
        key: ValueKey('portal-splash'),
        title: 'TAGOLOAN RIDES',
        subtitle: 'Opening your workspace...',
      );
    }

    final cfg = _controller.config;
    if (cfg == null) {
      return Scaffold(
        key: const ValueKey('offline-state'),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_rounded,
                        size: 48,
                        color: BrandColors.rose,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Unable to Connect',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _controller.bootError ??
                            'Server is currently unreachable.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          if (_portalMode == AppPortalMode.admin)
                            OutlinedButton.icon(
                              onPressed: _showServerConfigDialog,
                              icon: const Icon(Icons.dns_rounded),
                              label: const Text('Server URL'),
                            ),
                          FilledButton.icon(
                            onPressed: () =>
                                _controller.loadBootstrapConfig(force: true),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (_controller.forceUpdateRequired && _controller.appRelease != null) {
      return ForceUpdateGate(
        key: const ValueKey('force-update-gate'),
        release: _controller.appRelease!,
        apiBaseUrl: _api.baseUrl,
        onRecheck: _controller.recheckAppVersion,
      );
    }

    final session = _controller.session;
    if (session == null) {
      return AuthPortalScreen(
        key: const ValueKey('auth-portal'),
        api: _api,
        portalMode: _portalMode,
        categories: cfg.categories,
        darkMode: _controller.darkMode,
        onToggleDark: _controller.toggleDarkMode,
        onAuthenticated: (s) => _controller.handleAuthenticated(
          s,
          onMobileSessionActive: _scheduleMobilePermissionOnboarding,
        ),
        onConfigureServer: _showServerConfigDialog,
      );
    }

    // Strict role-isolated portal routing from the single unified login
    if (PlatformGuard.isRoleAllowed(session.user.role, _portalMode)) {
      if (session.user.role == 'admin') {
        if (MobileDeviceService.instance.isMobileNative) {
          return _buildAdminDesktopOnlyGuard();
        }
        return AdminPortalScreen(
          key: const ValueKey('admin-portal'),
          api: _api,
          wsEvents: _realtime.events,
          session: session,
          config: cfg,
          darkMode: _controller.darkMode,
          onToggleDark: _controller.toggleDarkMode,
          onConfigChanged: () => _controller.loadBootstrapConfig(force: true),
          onLogout: _controller.handleLogout,
        );
      }
      if (session.user.role == 'passenger') {
        return PassengerPortalScreen(
          key: const ValueKey('passenger-portal'),
          api: _api,
          wsEvents: _realtime.events,
          session: session,
          config: cfg,
          darkMode: _controller.darkMode,
          onToggleDark: _controller.toggleDarkMode,
          onSessionUpdate: _controller.updateSession,
          onLogout: _controller.handleLogout,
        );
      }
      if (session.user.role == 'rider') {
        return RiderPortalScreen(
          key: const ValueKey('rider-portal'),
          api: _api,
          wsEvents: _realtime.events,
          session: session,
          config: cfg,
          darkMode: _controller.darkMode,
          onToggleDark: _controller.toggleDarkMode,
          onSessionUpdate: _controller.updateSession,
          onLogout: _controller.handleLogout,
        );
      }
    }

    return Scaffold(
      key: const ValueKey('guard-blocked'),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block_rounded, size: 48, color: BrandColors.rose),
              const SizedBox(height: 12),
              Text(
                PlatformGuard.roleDeniedMessage(session.user.role, _portalMode),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _controller.handleLogout,
                child: const Text('Back to Sign In'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdminDesktopOnlyGuard() {
    return Scaffold(
      key: const ValueKey('admin-desktop-only-guard'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: BrandColors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.desktop_windows_rounded,
                          size: 30,
                          color: BrandColors.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Desktop Window Required',
                        textAlign: TextAlign.center,
                        style: AppTheme.displayStyle(fontSize: 20),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'To guarantee consistent tables, live fleet maps, and approval workflows, the Operations Suite is reserved for Desktop Windows and Web browsers. Please sign in on a computer or switch to a Passenger/Rider account on mobile.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, height: 1.45),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                        ),
                        onPressed: _controller.handleLogout,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Sign Out & Switch Account'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

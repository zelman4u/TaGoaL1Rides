import 'package:animations/animations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/platform_guard.dart';
import '../../../../data/services/server_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/app_walkthrough_guide.dart';
import '../../../core/widgets/cartoon_fleet_stage.dart';
import '../../../core/widgets/modern_ui.dart';
import 'otp_verification_screen.dart';

enum _AuthView { login, register, otp, forgot, operatorInit }

/// Unified, modern, discreet authentication screen shared by all portals.
/// Deliberately reveals zero administrative branding, buttons, or hints publicly.
/// First-run operator initialization is accessible only via `/?setup=admin`
/// or a hidden 5-tap gesture on the brand emblem on desktop/web.
class AuthPortalScreen extends StatefulWidget {
  const AuthPortalScreen({
    super.key,
    required this.api,
    required this.portalMode,
    required this.categories,
    required this.darkMode,
    required this.onToggleDark,
    required this.onAuthenticated,
    required this.onConfigureServer,
  });

  final ApiClient api;
  final AppPortalMode portalMode;
  final List<RideCategory> categories;
  final bool darkMode;
  final VoidCallback onToggleDark;
  final ValueChanged<AuthSession> onAuthenticated;
  final VoidCallback onConfigureServer;

  @override
  State<AuthPortalScreen> createState() => _AuthPortalScreenState();
}

class _AuthPortalScreenState extends State<AuthPortalScreen> {
  _AuthView _view = _AuthView.login;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;
  String? _notice;
  String? _devOtpHint;
  AuthStatusResponse? _authStatus;
  int _logoTapCount = 0;
  final ScrollController _pageScrollCtrl = ScrollController();

  // Login controllers
  final _loginIdCtrl = TextEditingController();
  final _loginPassCtrl = TextEditingController();

  // OTP controllers
  final _otpIdCtrl = TextEditingController();
  final _otpCodeCtrl = TextEditingController();
  bool _otpRequested = false;

  // Forgot password controllers
  final _resetIdCtrl = TextEditingController();
  final _resetCodeCtrl = TextEditingController();
  final _resetNewPassCtrl = TextEditingController();
  bool _resetCodeSent = false;

  // Registration controllers (basic account details only — vehicle & compliance completed inside Rider Portal)
  String _regRole = 'passenger';
  final _regNameCtrl = TextEditingController();
  final _regEmailCtrl = TextEditingController();
  final _regPhoneCtrl = TextEditingController();
  final _regPassCtrl = TextEditingController();
  final _regReferralCtrl = TextEditingController();

  // Hidden operator initialization controllers
  final _initNameCtrl = TextEditingController();
  final _initEmailCtrl = TextEditingController();
  final _initPhoneCtrl = TextEditingController();
  final _initPassCtrl = TextEditingController();
  final _initPasscodeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final wantsSetup =
        kIsWeb &&
        widget.portalMode != AppPortalMode.mobile &&
        Uri.base.queryParameters['setup'] == 'admin';
    if (widget.portalMode == AppPortalMode.admin || wantsSetup) {
      _loadAuthStatus(autoOpenSetupIfNoAdmin: wantsSetup);
    }
    if (widget.portalMode == AppPortalMode.admin) {
      _prefillSavedAdminEmail();
    }
  }

  Future<void> _prefillSavedAdminEmail() async {
    final savedEmail = await ServerConfig.loadLastAdminEmail();
    if (!mounted) return;
    if (savedEmail != null &&
        savedEmail.isNotEmpty &&
        _loginIdCtrl.text.trim().isEmpty) {
      setState(() {
        _loginIdCtrl.text = savedEmail;
      });
    }
  }

  @override
  void dispose() {
    _pageScrollCtrl.dispose();
    _loginIdCtrl.dispose();
    _loginPassCtrl.dispose();
    _otpIdCtrl.dispose();
    _otpCodeCtrl.dispose();
    _resetIdCtrl.dispose();
    _resetCodeCtrl.dispose();
    _resetNewPassCtrl.dispose();
    _regNameCtrl.dispose();
    _regEmailCtrl.dispose();
    _regPhoneCtrl.dispose();
    _regPassCtrl.dispose();
    _regReferralCtrl.dispose();
    _initNameCtrl.dispose();
    _initEmailCtrl.dispose();
    _initPhoneCtrl.dispose();
    _initPassCtrl.dispose();
    _initPasscodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAuthStatus({bool autoOpenSetupIfNoAdmin = false}) async {
    try {
      final status = await widget.api.authStatus();
      if (!mounted) return;
      setState(() {
        _authStatus = status;
        // STRICT SINGLE-ADMIN RULE: once 1 admin account exists, NEVER open
        // workspace initialization on logout or reload — even if ?setup=admin
        // remained in the browser address bar.
        if (status.hasAdmin) {
          if (_view == _AuthView.operatorInit) {
            _view = _AuthView.login;
          }
        } else if (autoOpenSetupIfNoAdmin) {
          _view = _AuthView.operatorInit;
        }
      });
    } catch (_) {
      // Ignore quietly
    }
  }

  void _handleBrandLogoTap() {
    if (widget.portalMode == AppPortalMode.mobile) return;
    _logoTapCount += 1;
    if (_logoTapCount >= 5) {
      _logoTapCount = 0;
      if (_authStatus?.hasAdmin == true) {
        setState(() {
          _error = null;
          _notice =
              'Administrator account is already saved. Only 1 administrator account is permitted — please sign in below.';
          _view = _AuthView.login;
        });
        return;
      }
      _loadAuthStatus(autoOpenSetupIfNoAdmin: true);
    }
  }

  void _completeIfAllowed(AuthSession session) {
    if (!PlatformGuard.isRoleAllowed(session.user.role, widget.portalMode)) {
      setState(() {
        _error = PlatformGuard.roleDeniedMessage(
          session.user.role,
          widget.portalMode,
        );
      });
      return;
    }
    widget.onAuthenticated(session);
  }

  Future<void> _openSeparateOtpScreen(
    OtpChallengeResponse challenge, {
    bool isNewRegistration = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OtpVerificationScreen(
          api: widget.api,
          challenge: challenge,
          onVerified: (session) {
            if (isNewRegistration) {
              AppWalkthroughStorage.markNewlyRegistered(session.user.id);
            }
            _completeIfAllowed(session);
          },
        ),
      ),
    );
  }

  Future<void> _handleLogin() async {
    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
    });
    try {
      final result = await widget.api.loginWithChallenge(
        _loginIdCtrl.text.trim(),
        _loginPassCtrl.text,
      );
      if (!mounted) return;
      if (result.requiresOtp && result.otpChallenge != null) {
        await _openSeparateOtpScreen(result.otpChallenge!);
      } else if (result.session != null) {
        _completeIfAllowed(result.session!);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleRegister() async {
    final fullName = _regNameCtrl.text.trim();
    final email = _regEmailCtrl.text.trim();
    final phone = _regPhoneCtrl.text.trim();
    final password = _regPassCtrl.text;

    if (fullName.length < 2) {
      setState(() {
        _error = 'Account not created: please enter your full name (at least 2 characters).';
        _notice = null;
      });
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      setState(() {
        _error = 'Account not created: please enter a valid email address for OTP verification.';
        _notice = null;
      });
      return;
    }
    if (!RegExp(r'^\d{11}$').hasMatch(phone)) {
      setState(() {
        _error = 'Account not created: mobile number must be exactly 11 digits (e.g. 09171234567).';
        _notice = null;
      });
      return;
    }
    if (password.length < 8) {
      setState(() {
        _error = 'Account not created: password must be at least 8 characters.';
        _notice = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
    });
    try {
      final payload = <String, dynamic>{
        'role': _regRole,
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'password': password,
        'requireEmailOtp': true,
        if (_regRole == 'passenger' && _regReferralCtrl.text.trim().isNotEmpty)
          'referralCode': _regReferralCtrl.text.trim().toUpperCase(),
      };
      final result = await widget.api.register(payload);
      if (!mounted) return;
      if (result.otpChallenge != null) {
        setState(() {
          _notice =
              'OTP sent to ${result.otpChallenge!.maskedEmail}. Account is not created until you verify the 6-digit code.';
        });
        await _openSeparateOtpScreen(
          result.otpChallenge!,
          isNewRegistration: true,
        );
      } else if (result.session != null) {
        AppWalkthroughStorage.markNewlyRegistered(result.session!.user.id);
        _completeIfAllowed(result.session!);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _notice = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Account was NOT created: $e';
        _notice = null;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleRequestOtp() async {
    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
      _devOtpHint = null;
    });
    try {
      final res = await widget.api.requestOtp(_otpIdCtrl.text.trim(), 'login');
      if (!mounted) return;
      setState(() {
        _otpRequested = true;
        _notice = res.message;
        _devOtpHint = res.devPreviewCode;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleVerifyOtp() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = await widget.api.verifyOtp(
        _otpIdCtrl.text.trim(),
        _otpCodeCtrl.text.trim(),
      );
      if (!mounted) return;
      _completeIfAllowed(session);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleRequestReset() async {
    setState(() {
      _loading = true;
      _error = null;
      _notice = null;
      _devOtpHint = null;
    });
    try {
      final res = await widget.api.requestOtp(
        _resetIdCtrl.text.trim(),
        'reset',
      );
      if (!mounted) return;
      setState(() {
        _resetCodeSent = true;
        _notice = res.message;
        _devOtpHint = res.devPreviewCode;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleConfirmReset() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final msg = await widget.api.resetPassword(
        identifier: _resetIdCtrl.text.trim(),
        code: _resetCodeCtrl.text.trim(),
        newPassword: _resetNewPassCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _notice = msg;
        _devOtpHint = null;
        _resetCodeSent = false;
        _view = _AuthView.login;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleOperatorInit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final session = await widget.api.bootstrapAdmin(
        fullName: _initNameCtrl.text.trim(),
        email: _initEmailCtrl.text.trim(),
        phone: _initPhoneCtrl.text.trim(),
        password: _initPassCtrl.text,
        passcode: _initPasscodeCtrl.text.trim(),
      );
      if (!mounted) return;
      _completeIfAllowed(session);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _switchAuthView(_AuthView next) {
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _notice = null;
      _view = next;
    });
    if (_pageScrollCtrl.hasClients && _pageScrollCtrl.offset > 0) {
      _pageScrollCtrl.jumpTo(0);
    }
  }

  String? get _selectedVehicleSlug => null;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 960;
    if (!isWide) {
      return _buildMobileGroundedAuth(context, isDark);
    }
    const hPad = 36.0;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // Subtle modern ambient background mesh (Desktop)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? [
                          BrandColors.deepSpace,
                          BrandColors.darkBg,
                          const Color(0xFF0B1638),
                        ]
                      : [
                          const Color(0xFFEDF2FF),
                          BrandColors.lightBg,
                          const Color(0xFFE7F0FF),
                        ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, viewport) {
                return Scrollbar(
                  controller: _pageScrollCtrl,
                  thumbVisibility: false,
                  child: SingleChildScrollView(
                    controller: _pageScrollCtrl,
                    physics: const ClampingScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (viewport.maxHeight - 40).clamp(0.0, 2000.0),
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildTopBar(isDark),
                              const SizedBox(height: 28),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 11,
                                    child: _buildShowcaseColumn(isDark),
                                  ),
                                  const SizedBox(width: 36),
                                  Expanded(
                                    flex: 9,
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: _buildFormColumn(isDark),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Full-bleed native mobile Auth layout:
  /// Fixed, non-scrolling dark-violet brand header locked seamlessly at top,
  /// paired with an Expanded edge-to-edge bottom sheet whose internal form
  /// scrolls ONLY when needed (e.g. keyboard open or ultra-short phones) —
  /// completely eliminating inconsistent whole-page scrolling, header drift,
  /// and bounce jitter across Login and Registration.
  Widget _buildMobileGroundedAuth(BuildContext context, bool isDark) {
    final media = MediaQuery.of(context);
    final isCompact = AppResponsive.isCompactPhone(context);
    final isShort = media.size.height < 660;
    final keyboardOpen = media.viewInsets.bottom > 80;
    final sheetBg = isDark ? BrandColors.darkSurface : Colors.white;
    final showExpandedHero = _view == _AuthView.login && !keyboardOpen;
    final logoSize = showExpandedHero
        ? (isShort ? 72.0 : (isCompact ? 92.0 : 108.0))
        : 40.0;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: const Color(0xFF12052C),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.58),
            radius: 1.05,
            colors: [
              Color(0xFF3A1680),
              Color(0xFF1D0A45),
              Color(0xFF12052C),
            ],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Fixed Non-Scrolling Dark-Violet Brand Header (adapts smoothly to view & keyboard)
            SafeArea(
              bottom: false,
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.fromLTRB(
                  18,
                  isShort ? 4 : 8,
                  10,
                  showExpandedHero ? (isShort ? 10 : 16) : 10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (!showExpandedHero) ...[
                          GestureDetector(
                            onTap: _handleBrandLogoTap,
                            child: Image.asset(
                              'assets/images/branding/tagoloan_rides_logo.png',
                              width: logoSize,
                              height: logoSize,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.two_wheeler_rounded,
                                color: Color(0xFFFFC107),
                                size: 26,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tagoloan Rides',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.displayStyle(
                                    fontSize: 16.5,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  PlatformGuard.platformLabel(
                                    widget.portalMode,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.72),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else
                          Expanded(
                            child: Text(
                              'TAGOLOAN, MISAMIS ORIENTAL',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.monoStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                        IconButton(
                          tooltip: widget.darkMode
                              ? 'Light theme'
                              : 'Dark theme',
                          visualDensity: VisualDensity.compact,
                          onPressed: widget.onToggleDark,
                          icon: Icon(
                            widget.darkMode
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      child: showExpandedHero
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GestureDetector(
                                  onTap: _handleBrandLogoTap,
                                  child: Image.asset(
                                    'assets/images/branding/tagoloan_rides_logo.png',
                                    width: logoSize,
                                    height: logoSize,
                                    fit: BoxFit.contain,
                                    filterQuality: FilterQuality.high,
                                    errorBuilder: (_, _, _) => const Icon(
                                      Icons.two_wheeler_rounded,
                                      color: Color(0xFFFFC107),
                                      size: 56,
                                    ),
                                  ),
                                ).animate().fadeIn(duration: 300.ms).scale(
                                  begin: const Offset(0.95, 0.95),
                                  end: const Offset(1, 1),
                                  curve: Curves.easeOutCubic,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Move Across Tagoloan With Ease.',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.displayStyle(
                                    fontSize: isCompact ? 16.5 : 18.5,
                                    color: Colors.white,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'PASAKAY · PASUGO · PASA-BUY · PICK-UP',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.monoStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFFFD166),
                                  ),
                                ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),

            // Flush Edge-to-Edge Grounded Bottom Sheet — ONLY internal form scrolls when needed
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 24,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: SafeArea(
                  top: false,
                  child: LayoutBuilder(
                    builder: (context, sheetConstraints) {
                      return SingleChildScrollView(
                        controller: _pageScrollCtrl,
                        physics: keyboardOpen
                            ? const ClampingScrollPhysics()
                            : (sheetConstraints.maxHeight < 560
                                  ? const ClampingScrollPhysics()
                                  : const NeverScrollableScrollPhysics()),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          isCompact ? 16 : 22,
                          isShort ? 12 : 18,
                          isCompact ? 16 : 22,
                          isShort ? 12 : 16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_error != null) _banner(_error!, isError: true),
                            if (_notice != null)
                              _banner(_notice!, isError: false),
                            if (_devOtpHint != null)
                              _banner(
                                'Verification Code: $_devOtpHint',
                                isError: false,
                                color: BrandColors.primary,
                              ),
                            PageTransitionSwitcher(
                              duration: const Duration(milliseconds: 240),
                              transitionBuilder:
                                  (child, primary, secondary) =>
                                      SharedAxisTransition(
                                        animation: primary,
                                        secondaryAnimation: secondary,
                                        transitionType:
                                            SharedAxisTransitionType.horizontal,
                                        fillColor: Colors.transparent,
                                        child: child,
                                      ),
                              child: KeyedSubtree(
                                key: ValueKey(_view),
                                child: _buildCurrentView(isDark),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFDCE5F5),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _handleBrandLogoTap,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: BrandColors.primaryGradient,
                      borderRadius: BorderRadius.circular(13),
                      boxShadow: [
                        BoxShadow(
                          color: BrandColors.primary.withValues(alpha: 0.32),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.two_wheeler_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tagoloan Ride',
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.displayStyle(
                            fontSize: 18,
                            color: isDark ? Colors.white : BrandColors.navy,
                          ),
                        ),
                        Text(
                          PlatformGuard.platformLabel(widget.portalMode),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          if (widget.portalMode == AppPortalMode.admin)
            IconButton(
              tooltip: 'Connection Settings',
              onPressed: widget.onConfigureServer,
              icon: const Icon(Icons.dns_rounded),
            ),
          IconButton(
            tooltip: widget.darkMode ? 'Light theme' : 'Dark theme',
            onPressed: widget.onToggleDark,
            icon: Icon(
              widget.darkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShowcaseColumn(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: BrandColors.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: BrandColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt_rounded, size: 15, color: BrandColors.primary),
              SizedBox(width: 6),
              Flexible(
                child: Text(
                  'PA-RIDE · PA-SUGO · PA-DELIVER · TAGOLOAN',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: BrandColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 300.ms).slideX(begin: -0.08, end: 0),
        const SizedBox(height: 16),
        Text(
          'Move Across Tagoloan\nWith Motion & Speed.',
          style: AppTheme.displayStyle(
            fontSize: 36,
            color: isDark ? Colors.white : BrandColors.navy,
            letterSpacing: -1.0,
          ),
        ).animate().fadeIn(delay: 60.ms, duration: 360.ms),
        const SizedBox(height: 12),
        Text(
          'Book verified Motorelas, Bao-Baos, Express Motorcycles, and Pa-Sugo buy-and-deliver errands with transparent Philippine Peso fares and live GPS tracking across every barangay.',
          style: TextStyle(
            fontSize: 14.5,
            height: 1.55,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          ),
        ).animate().fadeIn(delay: 120.ms, duration: 360.ms),
        const SizedBox(height: 22),
        VehicleMotionStage(
          selectedSlug: _selectedVehicleSlug,
          autoCycle: _selectedVehicleSlug == null,
          height: 242,
        ).animate().fadeIn(delay: 180.ms, duration: 420.ms).slideY(
          begin: 0.08,
          end: 0,
        ),
        const SizedBox(height: 12),
        const RunningMotorsParadeStrip(
          label: 'TAGOLOAN RIDE · MOTORELA · BAO-BAO · XRM · RSX · BARAKO',
          height: 68,
        ).animate().fadeIn(delay: 220.ms, duration: 380.ms),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _highlightPill(Icons.gps_fixed_rounded, 'Live GPS Telemetry', isDark),
            _highlightPill(Icons.payments_rounded, 'Cash · Wallet · Online', isDark),
            _highlightPill(Icons.verified_user_rounded, 'Verified Fleet', isDark),
          ],
        ).animate().fadeIn(delay: 260.ms, duration: 380.ms),
      ],
    );
  }

  Widget _highlightPill(IconData icon, String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.09)
              : const Color(0xFFDCE5F5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: BrandColors.primary),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : BrandColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormColumn(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _banner(_error!, isError: true),
        if (_notice != null) _banner(_notice!, isError: false),
        if (_devOtpHint != null)
          _banner(
            'Verification Code: $_devOtpHint',
            isError: false,
            color: BrandColors.primary,
          ),
        GlassCard(
          padding: EdgeInsets.all(
            AppResponsive.isCompactPhone(context)
                ? 14
                : (MediaQuery.sizeOf(context).width >= 960 ? 24 : 18),
          ),
          borderRadius: 24,
          child: PageTransitionSwitcher(
            duration: const Duration(milliseconds: 340),
            transitionBuilder: (child, primary, secondary) =>
                SharedAxisTransition(
                  animation: primary,
                  secondaryAnimation: secondary,
                  transitionType: SharedAxisTransitionType.horizontal,
                  fillColor: Colors.transparent,
                  child: child,
                ),
            child: KeyedSubtree(
              key: ValueKey(_view),
              child: _buildCurrentView(isDark),
            ),
          ),
        ),
      ],
    );
  }

  Widget _banner(String text, {required bool isError, Color? color}) {
    final c = color ?? (isError ? BrandColors.rose : BrandColors.emerald);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.withValues(alpha: 0.34)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            color: c,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: c,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 240.ms).slideY(begin: -0.1, end: 0);
  }

  Widget _buildCurrentView(bool isDark) {
    switch (_view) {
      case _AuthView.login:
        return _buildUnifiedLogin(isDark);
      case _AuthView.register:
        return _buildUnifiedRegister(isDark);
      case _AuthView.otp:
        return _buildOtpView(isDark);
      case _AuthView.forgot:
        return _buildForgotView(isDark);
      case _AuthView.operatorInit:
        return _buildOperatorInitView(isDark);
    }
  }

  Widget _buildUnifiedLogin(bool isDark) {
    final isWide = MediaQuery.sizeOf(context).width >= 960;
    final isAdminPortal = widget.portalMode == AppPortalMode.admin;
    final hasExistingAdmin = _authStatus?.hasAdmin == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isAdminPortal ? 'Admin Command Center' : 'Welcome Back',
          style: AppTheme.displayStyle(
            fontSize: isWide ? 25 : 21,
            color: isDark ? Colors.white : BrandColors.navy,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          isAdminPortal
              ? 'Sign in with your saved Tagoloan Rides administrator account.'
              : 'Sign in with your Tagoloan Rides account to continue.',
          style: TextStyle(
            fontSize: isWide ? 13.5 : 12.5,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        if (isAdminPortal && hasExistingAdmin) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: BrandColors.emerald.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: BrandColors.emerald.withValues(alpha: 0.30),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  size: 16,
                  color: BrandColors.emerald,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Single Admin Account Saved · All platform data is preserved across sign-outs.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: BrandColors.emerald,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: isWide ? 22 : 14),
        TextField(
          controller: _loginIdCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email or Mobile Number',
            prefixIcon: Icon(Icons.alternate_email_rounded),
          ),
        ),
        SizedBox(height: isWide ? 14 : 10),
        TextField(
          controller: _loginPassCtrl,
          obscureText: _obscurePassword,
          onSubmitted: (_) => _handleLogin(),
          decoration: InputDecoration(
            labelText: 'Password',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            suffixIcon: IconButton(
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _switchAuthView(_AuthView.forgot),
            child: const Text('Forgot Password?'),
          ),
        ),
        SizedBox(height: isWide ? 14 : 10),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
          ),
          onPressed: _loading ? null : _handleLogin,
          child: _loading
              ? const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              : const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Sign In'),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
                ),
        ),
        if (!isAdminPortal) ...[
          SizedBox(height: isWide ? 18 : 12),
          Row(
            children: [
              Expanded(child: Divider(color: Theme.of(context).dividerColor)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'New to Tagoloan Rides?',
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: Divider(color: Theme.of(context).dividerColor)),
            ],
          ),
          SizedBox(height: isWide ? 14 : 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
            onPressed: () => _switchAuthView(_AuthView.register),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Create an Account'),
            ),
          ),
        ] else if (_authStatus != null && !_authStatus!.hasAdmin) ...[
          SizedBox(height: isWide ? 16 : 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: BrandColors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: BrandColors.amber.withValues(alpha: 0.35),
              ),
            ),
            child: const Text(
              'No Administrator account is saved on this server yet. Create the single official Admin account below once — it will be saved permanently.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
            onPressed: () => _switchAuthView(_AuthView.operatorInit),
            icon: const Icon(Icons.admin_panel_settings_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('First-Time Setup: Initialize Single Admin Account'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUnifiedRegister(bool isDark) {
    final isWide = MediaQuery.sizeOf(context).width >= 960;
    final gap = isWide ? 10.0 : 7.0;
    final fieldPad = isWide
        ? null
        : const EdgeInsets.symmetric(horizontal: 12, vertical: 10);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _switchAuthView(_AuthView.login),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                'Create Account',
                overflow: TextOverflow.ellipsis,
                style: AppTheme.displayStyle(
                  fontSize: isWide ? 22 : 19,
                  color: isDark ? Colors.white : BrandColors.navy,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: isWide ? 12 : 6),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: 'passenger',
              icon: Icon(Icons.person_rounded, size: 16),
              label: Text('Passenger'),
            ),
            ButtonSegment(
              value: 'rider',
              icon: Icon(Icons.two_wheeler_rounded, size: 16),
              label: Text('Rider'),
            ),
          ],
          selected: {_regRole},
          onSelectionChanged: (v) {
            setState(() => _regRole = v.first);
            if (_pageScrollCtrl.hasClients && _pageScrollCtrl.offset > 0) {
              _pageScrollCtrl.jumpTo(0);
            }
          },
        ),
        SizedBox(height: isWide ? 14 : 8),
        TextField(
          controller: _regNameCtrl,
          decoration: InputDecoration(
            labelText: 'Full Name',
            isDense: !isWide,
            contentPadding: fieldPad,
            prefixIcon: const Icon(Icons.badge_outlined, size: 19),
          ),
        ),
        SizedBox(height: gap),
        TextField(
          controller: _regEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Email Address',
            isDense: !isWide,
            contentPadding: fieldPad,
            prefixIcon: const Icon(Icons.mail_outline_rounded, size: 19),
          ),
        ),
        SizedBox(height: gap),
        TextField(
          controller: _regPhoneCtrl,
          keyboardType: TextInputType.number,
          maxLength: 11,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          decoration: InputDecoration(
            labelText: 'Mobile Number (11 digits, e.g. 09171234567)',
            counterText: '',
            isDense: !isWide,
            contentPadding: fieldPad,
            prefixIcon: const Icon(Icons.phone_outlined, size: 19),
          ),
        ),
        SizedBox(height: gap),
        TextField(
          controller: _regPassCtrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'Password (min 8 characters)',
            isDense: !isWide,
            contentPadding: fieldPad,
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
          ),
        ),
        if (_regRole == 'passenger') ...[
          SizedBox(height: gap),
          TextField(
            controller: _regReferralCtrl,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Referral Code (optional)',
              hintText: 'e.g. TAGO-1A2B',
              isDense: !isWide,
              contentPadding: fieldPad,
              prefixIcon: const Icon(Icons.card_giftcard_outlined, size: 19),
            ),
          ),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _regRole == 'rider'
              ? Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: BrandColors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: BrandColors.amber.withValues(alpha: 0.36),
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_clock_rounded,
                        size: 16,
                        color: BrandColors.amber,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Complete vehicle & compliance requirements inside the Rider Portal (approved within 4 days).',
                          style: TextStyle(
                            fontSize: 11.2,
                            fontWeight: FontWeight.w600,
                            height: 1.28,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Passenger accounts are activated immediately upon registration.',
                    style: TextStyle(
                      fontSize: 11.2,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
        ),
        SizedBox(height: isWide ? 16 : 10),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
          ),
          onPressed: _loading ? null : _handleRegister,
          child: Text(
            _regRole == 'rider' ? 'Create Rider Account' : 'Create Account',
          ),
        ),
      ],
    );
  }

  Widget _buildOtpView(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _switchAuthView(_AuthView.login),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                'One-Time Passcode',
                overflow: TextOverflow.ellipsis,
                style: AppTheme.displayStyle(
                  fontSize: 21,
                  color: isDark ? Colors.white : BrandColors.navy,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _otpIdCtrl,
          decoration: const InputDecoration(
            labelText: 'Registered Email or Mobile Number',
            prefixIcon: Icon(Icons.phonelink_lock_rounded),
          ),
        ),
        const SizedBox(height: 12),
        if (_otpRequested) ...[
          TextField(
            controller: _otpCodeCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '6-Digit Verification Code',
              prefixIcon: Icon(Icons.pin_rounded),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _loading ? null : _handleVerifyOtp,
            child: const Text('Verify & Continue'),
          ),
        ] else
          FilledButton(
            onPressed: _loading ? null : _handleRequestOtp,
            child: const Text('Send Verification Code'),
          ),
      ],
    );
  }

  Widget _buildForgotView(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _switchAuthView(_AuthView.login),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                'Recover Password',
                overflow: TextOverflow.ellipsis,
                style: AppTheme.displayStyle(
                  fontSize: 21,
                  color: isDark ? Colors.white : BrandColors.navy,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _resetIdCtrl,
          decoration: const InputDecoration(
            labelText: 'Registered Email or Mobile Number',
            prefixIcon: Icon(Icons.mail_outline_rounded),
          ),
        ),
        const SizedBox(height: 12),
        if (_resetCodeSent) ...[
          TextField(
            controller: _resetCodeCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '6-Digit Code'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _resetNewPassCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'New Password (min 8 chars)',
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _loading ? null : _handleConfirmReset,
            child: const Text('Update Password'),
          ),
        ] else
          FilledButton(
            onPressed: _loading ? null : _handleRequestReset,
            child: const Text('Send Recovery Code'),
          ),
      ],
    );
  }

  /// Hidden first-run initialization view — strictly single-Admin only.
  Widget _buildOperatorInitView(bool isDark) {
    if (_authStatus?.hasAdmin == true) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => _switchAuthView(_AuthView.login),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(
                  'Administrator Already Saved',
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(
                    fontSize: 20,
                    color: isDark ? Colors.white : BrandColors.navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BrandColors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: BrandColors.primary.withValues(alpha: 0.28),
              ),
            ),
            child: const Text(
              'Only 1 Administrator account is permitted on Tagoloan Rides so your platform data is never overwritten or duplicated. Please sign in with your existing Administrator account.',
              style: TextStyle(fontSize: 13, height: 1.45),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _switchAuthView(_AuthView.login),
            icon: const Icon(Icons.login_rounded, size: 18),
            label: const Text('Back to Admin Sign In'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _switchAuthView(_AuthView.login),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                'Workspace Initialization',
                overflow: TextOverflow.ellipsis,
                style: AppTheme.displayStyle(
                  fontSize: 20,
                  color: isDark ? Colors.white : BrandColors.navy,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _initNameCtrl,
          decoration: const InputDecoration(labelText: 'Full Name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _initEmailCtrl,
          decoration: const InputDecoration(labelText: 'Email Address'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _initPhoneCtrl,
          keyboardType: TextInputType.number,
          maxLength: 11,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(11),
          ],
          decoration: const InputDecoration(
            labelText: 'Mobile Number (11 digits)',
            counterText: '',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _initPassCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Password (min 8 characters)',
          ),
        ),
        if (_authStatus?.envPasscodeConfigured == true) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _initPasscodeCtrl,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Setup Passcode'),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _loading ? null : _handleOperatorInit,
          child: const Text('Initialize & Sign In'),
        ),
      ],
    );
  }
}

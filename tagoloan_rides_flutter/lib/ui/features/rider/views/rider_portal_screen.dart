import 'dart:async';

import 'package:animations/animations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/models/onboarding_models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/mobile_device_service.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../../domain/use_cases/map_tracker.dart';
import '../../../../domain/use_cases/pricing_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/app_walkthrough_guide.dart';
import '../../../core/widgets/cartoon_fleet_stage.dart';
import '../../../core/widgets/customer_service_feedback_sheet.dart';
import '../../../core/widgets/gamification_widgets.dart';
import '../../../core/widgets/help_learning_center.dart';
import '../../../core/widgets/interactive_guided_tour.dart';
import '../../../core/widgets/interactive_tagoloan_map.dart';
import '../../../core/widgets/mobile_permissions_card.dart';
import '../../../core/widgets/modern_ui.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/motion_transitions.dart';
import '../../../core/widgets/onboarding_practice_mode.dart';
import '../../../core/widgets/photo_upload_helper.dart';
import '../../../core/widgets/weather_live_banner.dart';
import '../../messenger/views/messenger_inbox_screen.dart';
import '../../rush/views/rush_rider_board.dart';
import '../widgets/rider_availability_modals.dart';
import 'pasugo_rider_panel.dart';

class RiderPortalScreen extends StatefulWidget {
  const RiderPortalScreen({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    required this.config,
    required this.darkMode,
    required this.onToggleDark,
    required this.onSessionUpdate,
    required this.onLogout,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final BootstrapConfig config;
  final bool darkMode;
  final VoidCallback onToggleDark;
  final ValueChanged<AuthSession> onSessionUpdate;
  final VoidCallback onLogout;

  @override
  State<RiderPortalScreen> createState() => _RiderPortalScreenState();
}

class _RiderPortalScreenState extends State<RiderPortalScreen> {
  int _tabIndex = 0; // 0=Dispatch, 1=Earnings, 2=Rewards, 3=History, 4=Profile
  String _dispatchMode = 'rush'; // 'rush' | 'ride' | 'pasugo'
  bool _loading = false;
  String? _claimingBookingId; // Atomic local UI lock preventing double-click races
  final Map<String, String> _claimedByRider = {}; // bookingId -> winning rider name
  bool _verificationBlocked = false;
  List<EnrichedBooking> _incomingRequests = const [];
  List<EnrichedBooking> _myBookings = const [];
  List<NotificationRecord> _notifications = const [];
  int _unreadChatCount = 0;
  RiderEarningsResponse? _earnings;
  GamificationDashboard? _gamification;
  LeaderboardResponse? _leaderboard;
  String _lbCategory = 'overall_performance';
  String? _lbMonth;
  bool _lbLoading = false;
  String? _busyVoucherId;
  String? _lastKnownTierSlug;
  LiveTransactionSnapshot? _liveTx;
  RiderComplianceSummary? _compliance;
  String _selectedDocType = 'profile_photo';
  final _docNumCtrl = TextEditingController();
  String? _pendingDocImageUrl;
  String? _uploadingPhotoKind;
  bool _walkthroughChecked = false;
  OnboardingMeResponse? _onboardingData;
  final GlobalKey _tourChatKey = GlobalKey();
  final GlobalKey _tourHelpKey = GlobalKey();
  final GlobalKey _tourSafetyKey = GlobalKey();
  final GlobalKey _tourCockpitKey = GlobalKey();
  final GlobalKey _tourDispatchTilesKey = GlobalKey();
  final GlobalKey _tourRushBoardKey = GlobalKey();
  final GlobalKey _tourPasugoKey = GlobalKey();
  final GlobalKey _tourBottomNavKey = GlobalKey();
  late String _vehicleCategoryId;
  final _vehicleModelCtrl = TextEditingController();
  final _vehiclePlateCtrl = TextEditingController();
  final _vehicleColorCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _govIdCtrl = TextEditingController();
  StreamSubscription<WsEvent>? _wsSub;
  StreamSubscription<dynamic>? _gpsStreamSub;
  Timer? _gpsHeartbeatTimer;
  DateTime? _lastGpsSentAt;
  bool _gpsAutoActive = false;
  bool _gpsPermissionDenied = false;
  Timer? _cooldownTimer;
  int _cooldownSeconds = 0;

  bool get _isLockedPendingApproval {
    final status = widget.session.riderProfile?.verificationStatus ?? 'pending';
    return _verificationBlocked || status != 'approved';
  }

  EnrichedBooking? get _activeTrip =>
      _myBookings.where((b) => b.isActive).firstOrNull;

  String get _riderVehicleSlug {
    final catId = widget.session.vehicle?.categoryId;
    return widget.config.categories
            .where((c) => c.id == catId)
            .map((c) => c.slug)
            .firstOrNull ??
        'motorcycle';
  }

  @override
  void initState() {
    super.initState();
    _compliance = widget.session.compliance;
    if (_compliance != null && _compliance!.missingDocTypes.isNotEmpty) {
      _selectedDocType = _compliance!.missingDocTypes.first;
    }
    _vehicleCategoryId =
        widget.session.vehicle?.categoryId ??
        (widget.config.categories.isNotEmpty
            ? widget.config.categories.first.id
            : 'cat_car');
    _syncOnboardingControllers(widget.session);
    _refreshAll();
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type == 'transaction:live_tick' &&
          ev.payload is Map<String, dynamic>) {
        if (!mounted) return;
        setState(() {
          _liveTx = LiveTransactionSnapshot.fromJson(
            ev.payload as Map<String, dynamic>,
          );
        });
      } else if (ev.type == 'booking:claimed' &&
          ev.payload is Map<String, dynamic>) {
        final p = ev.payload as Map<String, dynamic>;
        final bid = p['bookingId']?.toString() ?? '';
        final winnerId = p['riderId']?.toString() ?? '';
        final winnerName = p['riderName']?.toString() ?? 'another rider';
        if (bid.isNotEmpty && winnerId != widget.session.user.id && mounted) {
          setState(() {
            _claimedByRider[bid] = winnerName;
          });
        }
        _refreshAll();
      } else if (ev.type == 'booking:priority_request' &&
          ev.payload is Map<String, dynamic>) {
        _snack('Priority ride request for you! Tap Accept before other riders.');
        _refreshAll();
      } else if (ev.type == 'rider:availability' &&
          ev.payload is Map<String, dynamic>) {
        final p = ev.payload as Map<String, dynamic>;
        if (p['riderId']?.toString() == widget.session.user.id) {
          final currentProfile = widget.session.riderProfile;
          if (currentProfile != null) {
            final nextOnline = p['isOnline'] == true;
            final nextCooldown = p['cooldownUntil']?.toString();
            final updatedProfile = currentProfile.copyWith(
              isOnline: nextOnline,
              cooldownUntil: nextCooldown,
              clearCooldown: nextCooldown == null || nextCooldown.isEmpty,
            );
            widget.onSessionUpdate(
              widget.session.copyWith(riderProfile: updatedProfile),
            );
            _syncCooldownTicker(updatedProfile);
            if (!nextOnline &&
                p['cooldownReason']?.toString() == 'post_service_break') {
              _snack(
                'Service completed! Taking your automatic 1-minute cooldown break.',
              );
            }
          }
        }
      } else if (ev.type == 'booking:created' ||
          ev.type == 'booking:updated' ||
          ev.type == 'rider:verification_updated' ||
          ev.type == 'gamification:updated' ||
          ev.type.startsWith('messenger:')) {
        if (ev.type == 'booking:created' && !_isLockedPendingApproval) {
          _snack('New available ride request received!');
        }
        if (ev.type == 'rider:verification_updated') {
          unawaited(_startAutoLiveGps());
        }
        _refreshAll();
      }
    });
    _syncCooldownTicker(widget.session.riderProfile);
    unawaited(_startAutoLiveGps());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeTriggerNewAccountWalkthrough());
    });
  }

  Future<void> _maybeTriggerNewAccountWalkthrough() async {
    if (_walkthroughChecked || !mounted) return;
    _walkthroughChecked = true;
    try {
      final data = await widget.api.getMyOnboarding();
      if (!mounted) return;
      setState(() => _onboardingData = data);
      if (data.shouldAutoShow) {
        await Future<void>.delayed(const Duration(milliseconds: 420));
        if (!mounted) return;
        if (data.isUpdateOnly && data.unseenNewSteps.isNotEmpty) {
          await _openSyncedOnboarding(
            data: data,
            stepsOverride: data.unseenNewSteps,
            initialStep: 0,
          );
        } else {
          // Launch the live animated app-pointing Rider tour directly on the real portal
          await _launchRiderGuidedTour(
            syncAsOnboarding: true,
            initialStep: data.progress.currentStep,
            initialLanguage: data.progress.language,
          );
        }
        return;
      }
      return;
    } catch (_) {
      // Fallback to local check when offline
    }
    final shouldShow = await AppWalkthroughStorage.shouldAutoTrigger(
      userId: widget.session.user.id,
      role: 'rider',
      createdAtIso: widget.session.user.createdAt,
      hasExistingActivity:
          (widget.session.riderProfile?.completedTrips ?? 0) > 0,
    );
    if (!shouldShow || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 420));
    if (!mounted) return;
    await _launchRiderGuidedTour(syncAsOnboarding: true);
  }

  Future<void> _openSyncedOnboarding({
    required OnboardingMeResponse data,
    required List<OnboardingStepModel> stepsOverride,
    int initialStep = 0,
    bool persistToBackend = true,
  }) async {
    final outcome = await showSyncedRoleOnboardingModal(
      context,
      api: widget.api,
      role: 'rider',
      userId: widget.session.user.id,
      steps: stepsOverride,
      initialStep: initialStep,
      initialLanguage: data.progress.language,
      isUpdateOnly: data.isUpdateOnly && stepsOverride == data.unseenNewSteps,
      isRiderPendingVerification: _isLockedPendingApproval,
      persistToBackend: persistToBackend,
    );
    try {
      final refreshed = await widget.api.getMyOnboarding();
      if (mounted) setState(() => _onboardingData = refreshed);
    } catch (_) {}
    if (outcome == null || !mounted) return;
    if (outcome.targetTab != null) {
      setState(() => _tabIndex = outcome.targetTab!);
    }
    if (outcome.launchGuidedTour) {
      await _launchRiderGuidedTour();
    } else if (outcome.launchPracticeMode) {
      await _launchRiderPracticeMode();
    } else if (outcome.openHelpCenter) {
      await _openHelpLearningCenter();
    }
  }

  Future<void> _launchRiderGuidedTour({
    bool syncAsOnboarding = false,
    int initialStep = 0,
    String initialLanguage = 'en',
  }) async {
    if (!mounted) return;
    Future<void> goDispatchMode(String mode) async {
      if (!mounted) return;
      if (_tabIndex != 0 || _dispatchMode != mode) {
        setState(() {
          _tabIndex = 0;
          _dispatchMode = mode;
        });
      }
    }

    Future<void> goTab(int tab) async {
      if (!mounted) return;
      if (_tabIndex != tab) {
        setState(() => _tabIndex = tab);
      }
    }

    final stops = <GuidedTourStop>[
      GuidedTourStop(
        targetKey: _tourCockpitKey,
        stepId: 'rider_04_availability',
        stepBadge: 'DRIVER COCKPIT & GPS',
        stepBadgeCeb: 'DRIVER COCKPIT UG GPS',
        title: 'Go Online & Broadcast Your Live Location',
        titleCeb: 'Pag-Online ug Ipakita ang Imong GPS',
        description:
            'Welcome, Rider! Right here is your Driver Cockpit: toggle Online/Offline and ping your current GPS location. Note: your temporary live location is separate from official fixed habal-habal terminals, and stays locked until Admin approves your profile.',
        descriptionCeb:
            'Maayong pag-abot, Rider! Dinhi ka mo-switch ug Online/Offline ug mo-ping sa imong live GPS location (naka-lock hangtod ma-approve sa Admin ang imong profile).',
        pointerLabel: 'Online toggle & GPS',
        pointerLabelCeb: 'Online switch ug GPS',
        icon: LucideIcons.radar,
        accent: BrandColors.emerald,
        onBeforeShow: () => goDispatchMode('rush'),
      ),
      GuidedTourStop(
        targetKey: _tourDispatchTilesKey,
        stepId: 'rider_02_dashboard',
        stepBadge: '3 DISPATCH MODES',
        stepBadgeCeb: '3 KA DISPATCH MODES',
        title: 'Switch Between Rush Board, Pa-Ride & Pa-Sugo',
        titleCeb: 'Rush Board, Pa-Ride ug Pa-Sugo',
        description:
            'Use these 3 service tabs anytime: Rush Board (respond to Tagoloan customer posts), Pa-Ride (direct ride dispatches), and Pa-Sugo (buy & deliver store errands).',
        descriptionCeb:
            'Gamita kining 3 ka mode: Rush Board (tubag sa post sa customer), Pa-Ride (direkta nga biyahe), ug Pa-Sugo (pasa-buy ug hatod).',
        pointerLabel: 'Switch dispatch here',
        pointerLabelCeb: 'Ilis ug mode dinhi',
        icon: LucideIcons.sparkles,
        accent: BrandColors.amber,
        onBeforeShow: () => goDispatchMode('rush'),
      ),
      GuidedTourStop(
        targetKey: _tourRushBoardKey,
        stepId: 'rider_07_responding',
        stepBadge: 'TAGOLOAN RUSH REQUESTS',
        stepBadgeCeb: 'TAGOLOAN RUSH REQUESTS',
        title: 'Respond With Your Current Barangay & Confirm BOOKED',
        titleCeb: 'Tubag sa Imong Lokasyon ug Confirm BOOKED',
        description:
            'Here is the live Rush Board! Inspect Pasakay, Pasugo, Pasa-Buy, and Pick-Up requests, reply with your current barangay/landmark, and once the customer selects you, confirm BOOKED to lock the transaction.',
        descriptionCeb:
            'Dinhi makita ang live nga Rush Board! Tubag sa imong barangay/lokasyon ug kon pili-on ka sa customer, i-confirm ang BOOKED.',
        pointerLabel: 'Customer posts here',
        pointerLabelCeb: 'Posts sa customer dinhi',
        icon: LucideIcons.clipboardList,
        accent: BrandColors.primary,
        onBeforeShow: () => goDispatchMode('rush'),
      ),
      GuidedTourStop(
        targetKey: _tourPasugoKey,
        stepId: 'rider_10_transactions',
        stepBadge: 'PA-SUGO ERRANDS',
        stepBadgeCeb: 'PA-SUGO ERRANDS',
        title: 'Accept Buy & Deliver Errands & Upload Receipts',
        titleCeb: 'Dawata ang Pa-Sugo ug I-upload ang Resibo',
        description:
            'We just switched to Pa-Sugo! Follow the purchase checklist, ask customer approval before substituting unavailable items, upload the store receipt photo, and enter the actual receipt amount.',
        descriptionCeb:
            'Gibutang ka namo sa Pa-Sugo! Sunda ang checklist, pangayo ug approval sa substitute, ug i-upload ang litrato sa tinuod nga resibo.',
        pointerLabel: 'Pa-Sugo orders here',
        pointerLabelCeb: 'Pa-Sugo orders dinhi',
        icon: LucideIcons.shoppingBag,
        accent: BrandColors.emerald,
        onBeforeShow: () => goDispatchMode('pasugo'),
      ),
      GuidedTourStop(
        targetKey: _tourChatKey,
        stepId: 'rider_08_messenger',
        stepBadge: 'CUSTOMER MESSENGER',
        stepBadgeCeb: 'CUSTOMER MESSENGER',
        title: 'Chat With Customers & Share Photos',
        titleCeb: 'Makig-chat ug Magpadala ug Litrato',
        description:
            'Tap this chat icon to reply to customers, clarify pickup landmarks, or send store item photos. Remember: for anonymous posts, customers message you first to keep their identity private.',
        descriptionCeb:
            'Pindota kini aron makig-chat sa customer ug magpadala ug litrato sa item o lokasyon. Para sa anonymous post, ang customer ang mouna ug chat.',
        pointerLabel: 'Open chat inbox',
        pointerLabelCeb: 'Ablihi ang Chat dinhi',
        icon: LucideIcons.messageCircle,
        accent: BrandColors.violet,
        onBeforeShow: () => goDispatchMode('rush'),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourBottomNavKey,
        stepId: 'rider_11_earnings_history',
        stepBadge: 'EARNINGS & RIDER AWARDS',
        stepBadgeCeb: 'KITA UG RIDER AWARDS',
        title: 'Track Your Earnings, Rider Tier & Monthly Awards',
        titleCeb: 'Sunda ang Imong Kita ug Rider Awards',
        description:
            'We just switched to your Earnings tab! Monitor actual completed net earnings vs estimates, and check the Rewards tab for Bronze-to-Platinum Rider tiers and Rider of the Month.',
        descriptionCeb:
            'Mibalhin kita sa Earnings tab! Makita dinhi ang imong net nga kita ug sa Rewards tab ang imong Rider Tier ug monthly awards.',
        pointerLabel: 'Earnings & Rewards tabs',
        pointerLabelCeb: 'Earnings ug Rewards dinhi',
        icon: LucideIcons.chartColumn,
        accent: BrandColors.amber,
        onBeforeShow: () => goTab(1),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourBottomNavKey,
        stepId: 'rider_03_verification',
        stepBadge: 'VERIFICATION & PROFILE',
        stepBadgeCeb: 'VERIFICATION UG PROFILE',
        title: 'Complete Profile Photo, Valid ID & Documents',
        titleCeb: 'Kumpletoha ang Clear Photo ug Valid ID',
        description:
            'Now we switched to your Profile tab! Upload your clear rider portrait photo, valid ID, and vehicle documents here. Once Admin approves, your clear portrait becomes your official Rider profile picture and Dispatch unlocks!',
        descriptionCeb:
            'Mibalhin kita sa Profile tab! I-upload dinhi ang imong clear photo, valid ID, ug papeles sa motor aron ma-approve sa Admin ug ma-unlock ang Dispatch.',
        pointerLabel: 'Verify account here',
        pointerLabelCeb: 'Verify dinhi sa Profile',
        icon: LucideIcons.badgeCheck,
        accent: BrandColors.primary,
        onBeforeShow: () => goTab(4),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourSafetyKey,
        stepId: 'rider_13_safety_conduct',
        stepBadge: 'SAFETY SHIELD',
        stepBadgeCeb: 'KALUWASAN SA RIDER',
        title: 'Report Road or Customer Incidents Immediately',
        titleCeb: 'I-report Dayon ang Insidente',
        description:
            'Tap this red Safety Shield anytime to alert Tagoloan Ops about road emergencies, suspicious requests, or disputes.',
        descriptionCeb:
            'Pindota kining pula nga Safety Shield bisan kanus-a aron ipahibalo sa Tagoloan Ops ang emergency o kadudahan nga request.',
        pointerLabel: 'Safety Shield here',
        pointerLabelCeb: 'Safety Shield dinhi',
        icon: LucideIcons.shieldAlert,
        accent: BrandColors.rose,
        onBeforeShow: () => goDispatchMode('rush'),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourHelpKey,
        stepId: 'rider_14_complete',
        stepBadge: 'READY TO RIDE!',
        stepBadgeCeb: 'ANDAM NA MO-BYAHE!',
        title: 'Replay Tour, Practice Mode & Rider Guide Anytime',
        titleCeb: 'Balika ang Tour ug Praktis Bisan Kanus-a',
        description:
            'You are ready to ride with Tagoloan Rides! Tap this Help book icon anytime to replay this live tour, try zero-risk Rider Practice Mode, or review the 14-step Rider Guide & FAQs.',
        descriptionCeb:
            'Andam na ka sa Tagoloan Rides! Pindota kining Help icon bisan kanus-a aron balikon ang tour, mosulay sa Practice Mode, o mobasa sa 14-step Rider Guide.',
        pointerLabel: 'Help & Practice here',
        pointerLabelCeb: 'Help ug Praktis dinhi',
        icon: LucideIcons.bookOpen,
        accent: BrandColors.emerald,
        onBeforeShow: () => goDispatchMode('rush'),
        autoScroll: false,
      ),
    ];

    final safeInitial = initialStep.clamp(0, stops.length - 1);
    final result = await showLiveAppIntroductionTour(
      context,
      stops: stops,
      initialStep: safeInitial,
      initialLanguage: initialLanguage,
      onStepChanged: (idx, stepId, lang) async {
        if (!syncAsOnboarding) return;
        try {
          await widget.api.updateOnboardingProgress({
            'status': 'in_progress',
            'currentStep': idx,
            if (stepId != null) 'completedStepId': stepId,
            'language': lang,
          });
        } catch (_) {}
      },
      onSkipped: (idx, lang) async {
        if (!syncAsOnboarding) return;
        await AppWalkthroughStorage.markCompleted(
          widget.session.user.id,
          'rider',
        );
        try {
          await widget.api.updateOnboardingProgress({
            'status': 'skipped',
            'currentStep': idx,
            'language': lang,
          });
        } catch (_) {}
      },
      onOpenPractice: () => unawaited(_launchRiderPracticeMode()),
      onOpenFullGuide: () {
        final d = _onboardingData;
        if (d != null && d.steps.isNotEmpty) {
          unawaited(
            _openSyncedOnboarding(
              data: d,
              stepsOverride: d.steps,
              initialStep: 0,
              persistToBackend: false,
            ),
          );
        } else {
          unawaited(_openAppWalkthrough());
        }
      },
    );

    if (mounted) {
      if (_isLockedPendingApproval) {
        await goTab(4);
      } else {
        await goDispatchMode('rush');
      }
    }

    if (result.completed) {
      await AppWalkthroughStorage.markCompleted(
        widget.session.user.id,
        'rider',
      );
      try {
        await widget.api.updateOnboardingProgress({
          if (syncAsOnboarding) 'status': 'completed',
          if (syncAsOnboarding) 'currentStep': stops.length - 1,
          'guidedTourCompleted': true,
          'language': result.language,
        });
        final refreshed = await widget.api.getMyOnboarding();
        if (mounted) setState(() => _onboardingData = refreshed);
      } catch (_) {}
      if (!result.openPractice && !result.openFullGuide) {
        _snack('Interactive Rider tour completed! Welcome to Tagoloan Rides.');
      }
    }
  }

  Future<void> _launchRiderPracticeMode() async {
    final done = await showOnboardingPracticeMode(context, role: 'rider');
    if (done) {
      try {
        await widget.api.updateOnboardingProgress({'practiceCompleted': true});
      } catch (_) {}
      _snack('Rider Practice Mode completed! Zero real bookings were changed.');
    }
  }

  Future<void> _openHelpLearningCenter() async {
    OnboardingMeResponse? current = _onboardingData;
    try {
      current = await widget.api.getMyOnboarding();
      if (mounted) setState(() => _onboardingData = current);
    } catch (_) {}
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (pageCtx) => HelpLearningCenterScreen(
          api: widget.api,
          role: 'rider',
          initialData: current,
          onResumeOrReplayTutorial: () {
            final d = _onboardingData ?? current;
            unawaited(
              _launchRiderGuidedTour(
                syncAsOnboarding: true,
                initialStep: d != null && d.progress.status == 'in_progress'
                    ? d.progress.currentStep
                    : 0,
                initialLanguage: d?.progress.language ?? 'en',
              ),
            );
          },
          onRestartTutorial: () async {
            try {
              await widget.api.resetOnboardingProgress();
              final fresh = await widget.api.getMyOnboarding();
              if (!mounted) return;
              setState(() => _onboardingData = fresh);
              await _launchRiderGuidedTour(
                syncAsOnboarding: true,
                initialStep: 0,
                initialLanguage: fresh.progress.language,
              );
            } catch (_) {
              if (mounted) {
                await _launchRiderGuidedTour(syncAsOnboarding: true);
              }
            }
          },
          onLaunchGuidedTour: () => unawaited(_launchRiderGuidedTour()),
          onLaunchPracticeMode: () => unawaited(_launchRiderPracticeMode()),
          onOpenSingleStep: (step) {
            final d = _onboardingData ?? current;
            if (d != null) {
              unawaited(
                showSyncedRoleOnboardingModal(
                  pageCtx,
                  api: widget.api,
                  role: 'rider',
                  userId: widget.session.user.id,
                  steps: [step],
                  initialLanguage: d.progress.language,
                  isRiderPendingVerification: _isLockedPendingApproval,
                  persistToBackend: false,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _openAppWalkthrough() async {
    final targetTab = await showAppWalkthroughModal(
      context,
      role: 'rider',
      userName: widget.session.user.fullName,
      userId: widget.session.user.id,
      isRiderPendingVerification: _isLockedPendingApproval,
    );
    if (targetTab != null && mounted) {
      setState(() => _tabIndex = targetTab);
    }
  }

  void _syncOnboardingControllers(AuthSession s) {
    if (_vehicleModelCtrl.text.isEmpty && (s.vehicle?.makeModel.isNotEmpty ?? false)) {
      _vehicleModelCtrl.text = s.vehicle!.makeModel;
    }
    if (_vehiclePlateCtrl.text.isEmpty && (s.vehicle?.plateNumber.isNotEmpty ?? false)) {
      _vehiclePlateCtrl.text = s.vehicle!.plateNumber;
    }
    if (_vehicleColorCtrl.text.isEmpty) {
      _vehicleColorCtrl.text = s.vehicle?.color.isNotEmpty == true
          ? s.vehicle!.color
          : 'Midnight Blue';
    }
    if (_licenseCtrl.text.isEmpty && (s.riderProfile?.licenseNumber.isNotEmpty ?? false)) {
      _licenseCtrl.text = s.riderProfile!.licenseNumber;
    }
    if (_govIdCtrl.text.isEmpty && (s.riderProfile?.govIdNumber.isNotEmpty ?? false)) {
      _govIdCtrl.text = s.riderProfile!.govIdNumber;
    }
  }

  void _syncCooldownTicker(RiderProfile? profile) {
    final rem = profile?.remainingCooldownSeconds ?? 0;
    if (mounted) {
      setState(() => _cooldownSeconds = rem);
    }
    _cooldownTimer?.cancel();
    if (rem <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = widget.session.riderProfile?.remainingCooldownSeconds ?? 0;
      if (next <= 0) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
        _snack('1-minute break finished! You can now turn Available when ready.');
      } else {
        setState(() => _cooldownSeconds = next);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _gpsHeartbeatTimer?.cancel();
    _gpsStreamSub?.cancel();
    _wsSub?.cancel();
    _docNumCtrl.dispose();
    _vehicleModelCtrl.dispose();
    _vehiclePlateCtrl.dispose();
    _vehicleColorCtrl.dispose();
    _licenseCtrl.dispose();
    _govIdCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    showModernToast(
      context,
      msg,
      isError: isError,
      isSuccess: !isError,
    );
  }

  Future<void> _refreshAll() async {
    try {
      final results = await Future.wait([
        widget.api.getRiderRequests(),
        widget.api.getRiderEarnings(),
        widget.api.getNotifications(),
        widget.api.me(),
      ]);
      GamificationDashboard? gamDash;
      LeaderboardResponse? lb;
      int unreadChat = _unreadChatCount;
      try {
        gamDash = await widget.api.getMyGamification();
        lb = await widget.api.getLeaderboard(
          role: 'rider',
          category: _lbCategory,
          monthKey: _lbMonth,
        );
      } catch (_) {}
      try {
        final chat = await widget.api.getMessengerConversations();
        unreadChat = chat.totalUnread;
      } catch (_) {}
      if (!mounted) return;
      final reqs = results[0] as RiderRequestsResponse;
      final earnings = results[1] as RiderEarningsResponse;
      final notifs = results[2] as List<NotificationRecord>;
      final me = results[3] as AuthSession;

      final prevTier = _lastKnownTierSlug;
      final nextTier = gamDash?.account.currentTierSlug;
      if (prevTier != null && nextTier != null && prevTier != nextTier) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && gamDash != null) {
            showTierUpgradeCelebration(
              context,
              tierSlug: nextTier,
              tierName: gamDash.currentTier.name,
              role: 'rider',
            );
          }
        });
      }

      widget.onSessionUpdate(me);
      _syncOnboardingControllers(me);
      _syncCooldownTicker(me.riderProfile);
      setState(() {
        _verificationBlocked = reqs.verificationBlocked;
        _incomingRequests = reqs.incomingRequests;
        _myBookings = reqs.myBookings;
        _earnings = earnings;
        _notifications = notifs;
        _unreadChatCount = unreadChat;
        if (gamDash != null) {
          _gamification = gamDash;
          _lastKnownTierSlug = gamDash.account.currentTierSlug;
        }
        if (lb != null) _leaderboard = lb;
        _compliance = reqs.compliance ?? me.compliance;
        if (_compliance != null && _compliance!.missingDocTypes.isNotEmpty) {
          _selectedDocType = _compliance!.missingDocTypes.first;
        }
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _toggleOnline(bool online, {bool insistEarly = false}) async {
    bool rulesAccepted = false;
    bool overrideCooldown = false;

    if (online) {
      // 1. Always remind & require rider to confirm Availability Commitment Rules BEFORE turning Available
      final agreed = await showRiderAvailabilityRulesModal(context);
      if (!agreed || !mounted) return;
      rulesAccepted = true;

      // 2. If 1-minute post-service cooldown break is active, check if rider insists on overriding early
      final rem = widget.session.riderProfile?.remainingCooldownSeconds ?? _cooldownSeconds;
      if (rem > 0) {
        final confirmedOverride = await showRiderCooldownOverrideModal(
          context,
          remainingSeconds: rem,
        );
        if (!confirmedOverride || !mounted) return;
        overrideCooldown = true;
      } else if (insistEarly) {
        overrideCooldown = true;
      }
    }

    setState(() => _loading = true);
    try {
      final res = await widget.api.setRiderAvailability(
        online,
        rulesAccepted: online ? rulesAccepted : null,
        overrideCooldown: overrideCooldown,
      );
      widget.onSessionUpdate(
        widget.session.copyWith(riderProfile: res.riderProfile),
      );
      _syncCooldownTicker(res.riderProfile);
      _snack(
        online
            ? (res.cooldownOverridden
                  ? 'System complied — you are now AVAILABLE early (No-Reject mode active).'
                  : 'You are now AVAILABLE for live dispatch (No-Reject mode active).')
            : 'You are now OFFLINE.',
      );
      await _refreshAll();
    } on ApiException catch (e) {
      if (e.statusCode == 409 && e.code == 'COOLDOWN_ACTIVE' && mounted) {
        final rem = (e.data['remainingSeconds'] as num?)?.toInt() ?? 60;
        final confirmedOverride = await showRiderCooldownOverrideModal(
          context,
          remainingSeconds: rem,
        );
        if (confirmedOverride && mounted) {
          final res = await widget.api.setRiderAvailability(
            true,
            rulesAccepted: true,
            overrideCooldown: true,
          );
          widget.onSessionUpdate(
            widget.session.copyWith(riderProfile: res.riderProfile),
          );
          _syncCooldownTicker(res.riderProfile);
          _snack('System complied — you are now AVAILABLE!');
          await _refreshAll();
        }
      } else {
        _snack(e.message, isError: true);
      }
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Continuously streams the rider's real device GPS to the server automatically
  /// (both with AND without passengers) — zero manual "Ping GPS" tapping required.
  Future<void> _startAutoLiveGps() async {
    if (_isLockedPendingApproval) return;
    if (_gpsStreamSub != null) return;

    final stream = await MobileDeviceService.instance.watchLiveGpsStream();
    if (!mounted) return;
    if (stream == null) {
      setState(() {
        _gpsAutoActive = false;
        _gpsPermissionDenied = true;
      });
      return;
    }

    setState(() {
      _gpsAutoActive = true;
      _gpsPermissionDenied = false;
    });

    // Immediate real GPS sync on open
    unawaited(_syncCurrentGpsSilently(force: true));

    _gpsStreamSub = stream.listen(
      (pos) {
        if (!mounted || _isLockedPendingApproval) return;
        final now = DateTime.now();
        if (_lastGpsSentAt != null &&
            now.difference(_lastGpsSentAt!).inMilliseconds < 2200) {
          return;
        }
        unawaited(_pushRealGpsCoords(pos.latitude, pos.longitude));
      },
      onError: (_) {},
    );

    // 6-second real-GPS heartbeat keeps Admin map live even during brief pauses/stops
    _gpsHeartbeatTimer?.cancel();
    _gpsHeartbeatTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || _isLockedPendingApproval) return;
      final now = DateTime.now();
      if (_lastGpsSentAt == null ||
          now.difference(_lastGpsSentAt!).inSeconds >= 5) {
        unawaited(_syncCurrentGpsSilently(force: false));
      }
    });
  }

  Future<void> _syncCurrentGpsSilently({required bool force}) async {
    if (_isLockedPendingApproval) return;
    final liveGps = await MobileDeviceService.instance.getCurrentGpsPoint();
    if (!mounted || liveGps == null) return;
    if (!force &&
        _lastGpsSentAt != null &&
        DateTime.now().difference(_lastGpsSentAt!).inMilliseconds < 2000) {
      return;
    }
    await _pushRealGpsCoords(liveGps.lat, liveGps.lng);
  }

  Future<void> _pushRealGpsCoords(double lat, double lng) async {
    final profile = widget.session.riderProfile;
    if (profile == null || _isLockedPendingApproval) return;
    _lastGpsSentAt = DateTime.now();
    final projected = projectTagoloanLatLngToPercent(lat, lng);
    try {
      final loc = await widget.api.updateRiderLocation(
        lat: lat,
        lng: lng,
        mapX: projected.x,
        mapY: projected.y,
      );
      if (!mounted) return;
      widget.onSessionUpdate(
        widget.session.copyWith(
          riderProfile: profile.copyWith(currentLocation: loc),
        ),
      );
    } catch (_) {
      // Silent retry on next GPS tick
    }
  }

  Future<void> _acceptBooking(String id) async {
    // Immediate atomic UI guard: prevent double-tap or clicking while another claim is in flight
    if (_claimingBookingId != null || _claimedByRider.containsKey(id)) {
      return;
    }
    setState(() {
      _loading = true;
      _claimingBookingId = id;
    });
    try {
      final gps =
          MobileDeviceService.instance.cachedGpsPoint ??
          await MobileDeviceService.instance.getCurrentGpsPoint();
      await widget.api.acceptBooking(
        id,
        gpsLat: gps?.lat,
        gpsLng: gps?.lng,
      );
      await _refreshAll();
      _snack('Ride accepted! Dispatch location automatically pinned for security.');
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        final winner = e.data['claimedByRiderName']?.toString() ?? 'another rider';
        if (mounted) {
          setState(() => _claimedByRider[id] = winner);
        }
        await _refreshAll();
        _snack(
          'Too late! $winner already accepted this booking.',
          isError: true,
        );
      } else {
        _snack(e.toString(), isError: true);
      }
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_claimingBookingId == id) _claimingBookingId = null;
        });
      }
    }
  }

  Future<void> _advanceStatus(EnrichedBooking booking, String next) async {
    if (next == 'completed') {
      await _openCompleteTripDialog(booking);
      return;
    }
    setState(() => _loading = true);
    try {
      final gps =
          MobileDeviceService.instance.cachedGpsPoint ??
          await MobileDeviceService.instance.getCurrentGpsPoint();
      await widget.api.updateTripStatus(
        booking.id,
        status: next,
        gpsLat: gps?.lat,
        gpsLng: gps?.lng,
      );
      await _refreshAll();
      _snack('Trip status: ${next.toUpperCase()}.');
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCompleteTripDialog(EnrichedBooking booking) async {
    int waitingMin = 0;
    bool cashCollected = booking.paymentMethod == 'cash';
    await showModernWoltSheet(
      context,
      title: 'Confirm Trip Completion',
      subtitle: '${booking.pickup.name} → ${booking.destination.name}',
      child: StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BrandColors.emerald.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total Fare',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    formatPhp(booking.finalFare),
                    style: AppTheme.monoStyle(
                      fontSize: 18,
                      color: BrandColors.emerald,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Waiting Time',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: waitingMin > 0
                          ? () => setModalState(() => waitingMin--)
                          : null,
                      icon: const Icon(LucideIcons.circleMinus, size: 20),
                    ),
                    Text(
                      '$waitingMin min',
                      style: AppTheme.monoStyle(fontSize: 13),
                    ),
                    IconButton(
                      onPressed: () => setModalState(() => waitingMin++),
                      icon: const Icon(LucideIcons.circlePlus, size: 20),
                    ),
                  ],
                ),
              ],
            ),
            if (booking.paymentMethod == 'cash')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: cashCollected,
                onChanged: (v) =>
                    setModalState(() => cashCollected = v ?? false),
                title: const Text('Cash fare collected from passenger'),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: BrandColors.emerald,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () async {
                try {
                  final gps =
                      MobileDeviceService.instance.cachedGpsPoint ??
                      await MobileDeviceService.instance.getCurrentGpsPoint();
                  await widget.api.updateTripStatus(
                    booking.id,
                    status: 'completed',
                    confirmCompletion: true,
                    cashCollected: cashCollected,
                    waitingMinutes: waitingMin,
                    gpsLat: gps?.lat,
                    gpsLng: gps?.lng,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _refreshAll();
                  _snack('Trip completed! Drop-off GPS automatically pinned for security.');
                } catch (e) {
                  _snack(e.toString(), isError: true);
                }
              },
              icon: const Icon(LucideIcons.circleCheck, size: 18),
              label: const Text('Complete Trip & Credit Earnings'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openCancelDialog(EnrichedBooking booking) async {
    final ctrl = TextEditingController(text: 'Passenger unreachable');
    await showModernCrudModal<void>(
      context,
      title: 'Cancel Assigned Trip',
      subtitle: 'Provide a clear reason for cancelling this active dispatch',
      icon: LucideIcons.circleX,
      accentColor: BrandColors.rose,
      primaryLabel: 'Cancel Trip',
      primaryIcon: LucideIcons.circleX,
      primaryColor: BrandColors.rose,
      cancelLabel: 'Keep Trip',
      maxWidth: 440,
      bodyBuilder: (ctx, _) => TextField(
        controller: ctrl,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Cancellation reason',
          prefixIcon: Icon(LucideIcons.messageSquare, size: 18),
        ),
      ),
      onPrimary: (_) async {
        try {
          await widget.api.riderCancelBooking(
            booking.id,
            ctrl.text.trim(),
          );
          await _refreshAll();
          _snack('Trip cancelled.');
        } catch (e) {
          _snack(e.toString(), isError: true);
        }
      },
    );
    ctrl.dispose();
  }

  Future<void> _openIncidentDialog() async {
    final subjectCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    await showModernWoltSheet(
      context,
      title: 'Safety & Incident Report',
      subtitle: 'Flag emergencies or passenger issues directly to Tagoloan Ops',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: subjectCtrl,
            decoration: const InputDecoration(
              labelText: 'Subject',
              prefixIcon: Icon(LucideIcons.shieldAlert),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Incident details',
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: BrandColors.rose,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () async {
              try {
                await widget.api.createSupportTicket(
                  bookingId: _activeTrip?.id,
                  category: 'report_passenger',
                  subject: subjectCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                );
                if (mounted && Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
                _snack('Incident report submitted.');
              } catch (e) {
                _snack(e.toString(), isError: true);
              }
            },
            icon: const Icon(LucideIcons.send, size: 17),
            label: const Text('Submit Safety Report'),
          ),
        ],
      ),
    );
    subjectCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _submitOnboarding() async {
    if (_vehicleModelCtrl.text.trim().isEmpty ||
        _vehiclePlateCtrl.text.trim().isEmpty ||
        _licenseCtrl.text.trim().isEmpty ||
        _govIdCtrl.text.trim().isEmpty) {
      _snack(
        'Fill in Vehicle Make/Model, Plate #, License #, and Government ID #.',
        isError: true,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await widget.api.submitRiderOnboarding(
        categoryId: _vehicleCategoryId,
        vehicleMakeModel: _vehicleModelCtrl.text.trim(),
        plateNumber: _vehiclePlateCtrl.text.trim(),
        vehicleColor: _vehicleColorCtrl.text.trim(),
        licenseNumber: _licenseCtrl.text.trim(),
        govIdNumber: _govIdCtrl.text.trim(),
      );
      setState(() {
        _compliance = res.compliance ?? _compliance;
        if (_compliance != null && _compliance!.missingDocTypes.isNotEmpty) {
          _selectedDocType = _compliance!.missingDocTypes.first;
        }
      });
      await _refreshAll();
      _snack(
        'Vehicle & identity details saved! Complete any remaining requirements below.',
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _uploadRequiredIdentityPhoto(String docType) async {
    setState(() => _uploadingPhotoKind = docType);
    try {
      final url = await pickAndUploadClearPhoto(
        api: widget.api,
        purpose: docType == 'profile_photo' ? 'rider_face' : 'rider_valid_id',
      );
      if (url == null || url.isEmpty) return;
      final docNum = docType == 'profile_photo'
          ? 'CLEAR-FACE-PHOTO'
          : (_govIdCtrl.text.trim().isNotEmpty
              ? _govIdCtrl.text.trim()
              : 'VALID-GOV-ID');
      final res = await widget.api.submitRiderDocument(
        docType: docType,
        documentNumber: docNum,
        fileUrl: url,
      );
      setState(() {
        _compliance = res.compliance ?? _compliance;
        if (_compliance != null && _compliance!.missingDocTypes.isNotEmpty) {
          _selectedDocType = _compliance!.missingDocTypes.first;
        }
      });
      widget.onSessionUpdate(
        widget.session.copyWith(
          documents: res.documents,
          compliance: res.compliance,
        ),
      );
      await _refreshAll();
      _snack(
        docType == 'profile_photo'
            ? 'Clear face photo submitted! Once Admin validates it, it automatically becomes your official Rider profile picture.'
            : 'Clear Valid Government ID submitted for Admin validation!',
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _uploadingPhotoKind = null);
    }
  }

  Future<void> _submitDocument() async {
    if (_selectedDocType != 'profile_photo' && _docNumCtrl.text.trim().isEmpty) {
      _snack('Enter a valid document number.', isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await widget.api.submitRiderDocument(
        docType: _selectedDocType,
        documentNumber: _docNumCtrl.text.trim().isNotEmpty
            ? _docNumCtrl.text.trim()
            : 'CLEAR-FACE-PHOTO',
        fileUrl: _pendingDocImageUrl,
      );
      _docNumCtrl.clear();
      _pendingDocImageUrl = null;
      setState(() {
        _compliance = res.compliance ?? _compliance;
        if (_compliance != null && _compliance!.missingDocTypes.isNotEmpty) {
          _selectedDocType = _compliance!.missingDocTypes.first;
        }
      });
      widget.onSessionUpdate(
        widget.session.copyWith(
          documents: res.documents,
          compliance: res.compliance,
        ),
      );
      await _refreshAll();
      _snack(
        res.compliance?.allRequirementsMet == true
            ? 'All 5 requirements submitted! Awaiting Admin approval.'
            : 'Compliance document submitted. Complete remaining items before the 4-day deadline.',
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rider = widget.session.riderProfile;
    final unread = _notifications.where((n) => !n.read).length;
    final compactBar = MediaQuery.sizeOf(context).width < 400;
    final actionConstraints = BoxConstraints.tightFor(
      width: compactBar ? 34 : 40,
      height: 38,
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: compactBar ? 10 : 16,
        title: Row(
          children: [
            BrandImage(
              url: widget.session.user.avatarUrl,
              width: compactBar ? 34 : 38,
              height: compactBar ? 34 : 38,
              borderRadius: BorderRadius.circular(12),
              fallbackIcon: Icons.two_wheeler_rounded,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.session.user.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displayStyle(
                      fontSize: compactBar ? 14 : 15.5,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: rider?.isOnline == true
                              ? BrandColors.emerald
                              : Colors.grey,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _isLockedPendingApproval
                              ? 'LOCKED · VALIDATION'
                              : (rider?.isOnline == true
                                    ? 'ONLINE · LIVE'
                                    : 'OFFLINE'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.monoStyle(
                            fontSize: 10.5,
                            color: _isLockedPendingApproval
                                ? BrandColors.amber
                                : (rider?.isOnline == true
                                      ? BrandColors.emerald
                                      : Colors.grey),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Badge(
            isLabelVisible: _unreadChatCount > 0,
            label: Text('$_unreadChatCount'),
            child: IconButton(
              key: _tourChatKey,
              tooltip: 'Messages Inbox',
              padding: EdgeInsets.zero,
              constraints: actionConstraints,
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MessengerInboxScreen(
                      api: widget.api,
                      wsEvents: widget.wsEvents,
                      session: widget.session,
                    ),
                  ),
                );
                _refreshAll();
              },
              icon: Icon(
                Icons.chat_bubble_rounded,
                size: compactBar ? 19 : 21,
              ),
            ),
          ),
          IconButton(
            key: _tourHelpKey,
            tooltip: 'Help, Tutorials & Practice Mode',
            padding: EdgeInsets.zero,
            constraints: actionConstraints,
            visualDensity: VisualDensity.compact,
            onPressed: _openHelpLearningCenter,
            icon: Icon(LucideIcons.bookOpen, size: compactBar ? 18 : 20),
          ),
          IconButton(
            key: _tourSafetyKey,
            tooltip: 'Safety Report',
            padding: EdgeInsets.zero,
            constraints: actionConstraints,
            visualDensity: VisualDensity.compact,
            onPressed: _openIncidentDialog,
            icon: Icon(
              Icons.shield_outlined,
              color: BrandColors.rose,
              size: compactBar ? 19 : 21,
            ),
          ),
          Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            child: IconButton(
              tooltip: 'Notifications',
              padding: EdgeInsets.zero,
              constraints: actionConstraints,
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                await widget.api.markNotificationsRead();
                await _refreshAll();
                _snack('Notifications marked as read.');
              },
              icon: Icon(
                Icons.notifications_rounded,
                size: compactBar ? 19 : 21,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Theme',
            padding: EdgeInsets.zero,
            constraints: actionConstraints,
            visualDensity: VisualDensity.compact,
            onPressed: widget.onToggleDark,
            icon: Icon(
              widget.darkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
              size: compactBar ? 19 : 21,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ResponsivePortalBody(
        child: RefreshIndicator(
          onRefresh: _refreshAll,
          child: PageTransitionSwitcher(
            duration: const Duration(milliseconds: 280),
            transitionBuilder: (child, primary, secondary) =>
                FadeThroughTransition(
                  animation: primary,
                  secondaryAnimation: secondary,
                  child: child,
                ),
            child: KeyedSubtree(
              key: ValueKey(_tabIndex),
              child: _buildCurrentTab(),
            ),
          ),
        ),
      ),
      bottomNavigationBar: ModernFloatingNavBar(
        key: _tourBottomNavKey,
        selectedIndex: _tabIndex,
        onSelected: (i) => setState(() => _tabIndex = i),
        items: [
          FloatingNavItem(
            icon: LucideIcons.radar,
            label: 'Dispatch',
            badgeCount: _incomingRequests.length,
          ),
          const FloatingNavItem(
            icon: LucideIcons.chartColumn,
            label: 'Earnings',
          ),
          const FloatingNavItem(icon: LucideIcons.award, label: 'Rewards'),
          const FloatingNavItem(icon: LucideIcons.history, label: 'History'),
          const FloatingNavItem(
            icon: LucideIcons.badgeCheck,
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentTab() {
    switch (_tabIndex) {
      case 0:
        return _buildDispatchTab();
      case 1:
        return _buildEarningsTab();
      case 2:
        return _buildRewardsTab();
      case 3:
        return _buildHistoryTab();
      case 4:
        return _buildProfileTab();
      default:
        return _buildDispatchTab();
    }
  }

  Future<void> _reloadLeaderboard({String? category, String? monthKey}) async {
    final nextCat = category ?? _lbCategory;
    final nextMonth = monthKey ?? _lbMonth;
    setState(() {
      _lbCategory = nextCat;
      _lbMonth = nextMonth;
      _lbLoading = true;
    });
    try {
      final lb = await widget.api.getLeaderboard(
        role: 'rider',
        category: nextCat,
        monthKey: nextMonth,
      );
      if (mounted) setState(() => _leaderboard = lb);
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _lbLoading = false);
    }
  }

  Widget _buildRewardsTab() {
    final dash = _gamification;
    if (dash == null) {
      return const ModernDashboardSkeleton(cardCount: 4);
    }
    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        TierProgressCard(dashboard: dash),
        if (dash.riderPerformance != null) ...[
          const SizedBox(height: 14),
          RiderPerformanceScoreCard(metrics: dash.riderPerformance!),
        ],
        const SizedBox(height: 14),
        AchievementBadgeGrid(
          unlocked: dash.achievements,
          allDefs: dash.allAchievementDefs,
        ),
        const SizedBox(height: 14),
        ChallengesListSection(challenges: dash.challenges),
        const SizedBox(height: 14),
        RewardsWalletSection(
          dashboard: dash,
          busyVoucherId: _busyVoucherId,
          onRedeemVoucher: (v) async {
            setState(() => _busyVoucherId = v.id);
            try {
              final res = await widget.api.redeemVoucher(v.id);
              _snack('Claimed "${v.title}"! Code: ${res.redemption.code}');
              await _refreshAll();
            } catch (e) {
              _snack(e.toString(), isError: true);
            } finally {
              if (mounted) setState(() => _busyVoucherId = null);
            }
          },
          onUseVoucher: (r) async {
            try {
              await widget.api.useRedeemedVoucher(r.id);
              _snack('Incentive ${r.code} marked as claimed!');
              await _refreshAll();
            } catch (e) {
              _snack(e.toString(), isError: true);
            }
          },
        ),
        const SizedBox(height: 14),
        MonthlyLeaderboardView(
          role: 'rider',
          selectedCategory: _lbCategory,
          leaderboard: _leaderboard,
          monthlyAwards: dash.monthlyAwards,
          currentUserId: widget.session.user.id,
          loading: _lbLoading,
          onCategoryChanged: (cat) => _reloadLeaderboard(category: cat),
          onMonthChanged: (m) => _reloadLeaderboard(monthKey: m),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildDispatchTab() {
    final rider = widget.session.riderProfile;
    final active = _activeTrip;
    final comp = _compliance ?? widget.session.compliance;

    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        // All-Time Live Tagoloan Weather & Rain/Sunny/Midnight Rider Advisory
        WeatherLiveBanner(
          api: widget.api,
          wsEvents: widget.wsEvents,
          role: 'rider',
        ),
        RunningMotorsParadeStrip(
          label: rider?.isOnline == true
              ? 'LIVE ON TAGOLOAN HIGHWAY · ACCEPTING PA-RIDE & PA-SUGO'
              : 'GO ONLINE TO CRUISE TAGOLOAN · MOTORELA · BAO-BAO · XRM',
          height: 62,
        ),
        if (rider?.isOnline == true && active == null) ...[
          const SizedBox(height: 10),
          const ModernShadCallout(
            title: 'Live Dispatch Radar Active',
            badgeText: 'ONLINE',
            description:
                'Listening for incoming Tagoloan Pa-Ride & Pa-Sugo requests in real time.',
            icon: LucideIcons.radar,
            trailing: ModernLottieBadge(
              assetPath: 'assets/animations/radar_pulse.json',
              size: 38,
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (_isLockedPendingApproval)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: BrandColors.amber.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: BrandColors.amber.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.lock_clock_rounded,
                      color: BrandColors.amber,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Operations Locked Until Verified',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            comp?.remainingLabel ??
                                'Complete requirements within 4 days',
                            style: AppTheme.monoStyle(
                              fontSize: 11,
                              color: BrandColors.amber,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label:
                          '${comp?.submittedDocTypes.length ?? 0}/${comp?.requiredDocTypes.length ?? 6} Docs',
                      color: comp?.allRequirementsMet == true
                          ? BrandColors.emerald
                          : BrandColors.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  comp?.allRequirementsMet == true
                      ? 'All compliance requirements are submitted. Going online and accepting rides remain locked until Admin confirms your account.'
                      : 'You can browse your Rider Portal, but Go Online, GPS broadcast, and Ride Dispatch remain locked until you fill your vehicle & compliance requirements (including clear photo & valid ID) and Admin approves (auto-deleted after 4 days if incomplete).',
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => setState(() => _tabIndex = 4),
                    icon: const Icon(Icons.assignment_turned_in_rounded, size: 18),
                    label: const Text(
                      'Complete Vehicle & Compliance',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Driver Cockpit status card (Operations locked when unverified)
        Container(
          key: _tourCockpitKey,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: BrandColors.heroGradient,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _isLockedPendingApproval
                                ? BrandColors.amber
                                : (rider?.isOnline == true
                                      ? BrandColors.emerald
                                      : Colors.white38),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _isLockedPendingApproval
                                ? 'Operations Locked · Pending Approval'
                                : (rider?.isOnline == true
                                      ? 'Driver Cockpit · Active'
                                      : 'Driver Cockpit · Standby'),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.session.vehicle?.makeModel.isNotEmpty == true
                          ? '${widget.session.vehicle!.makeModel} · ${widget.session.vehicle!.plateNumber}'
                          : 'Vehicle not registered yet — set up in Profile',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_isLockedPendingApproval)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  size: 14,
                                  color: Colors.white70,
                                ),
                                SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'GPS Locked',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (_gpsPermissionDenied)
                          FilledButton.tonalIcon(
                            onPressed: _startAutoLiveGps,
                            icon: const Icon(
                              Icons.location_off_rounded,
                              size: 16,
                            ),
                            label: const Text('Enable Live GPS'),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: BrandColors.emerald.withValues(
                                alpha: 0.22,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: BrandColors.emerald.withValues(
                                  alpha: 0.65,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.gps_fixed_rounded,
                                  size: 14,
                                  color: BrandColors.emerald,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    (rider?.currentLocation.speedKmh ?? 0) > 0.5
                                        ? 'LIVE GPS · ${(rider!.currentLocation.speedKmh).round()} km/h'
                                        : (_gpsAutoActive
                                              ? 'LIVE GPS · AUTO'
                                              : 'GPS SYNCING...'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Switch(
                value: _isLockedPendingApproval
                    ? false
                    : (rider?.isOnline ?? false),
                activeThumbColor: BrandColors.emerald,
                onChanged: (_loading || _isLockedPendingApproval)
                    ? null
                    : _toggleOnline,
              ),
            ],
          ),
        ).animate().fadeIn(duration: 300.ms),
        // Animated 1-minute post-service cooldown break banner (with voluntary early override)
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: (!_isLockedPendingApproval &&
                  rider?.isOnline != true &&
                  _cooldownSeconds > 0)
              ? RiderCooldownBreakBanner(
                  remainingSeconds: _cooldownSeconds,
                  busy: _loading,
                  onInsistGoOnline: () =>
                      _toggleOnline(true, insistEarly: true),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: 12),

        // Glanceable Rider Live Shift KPI Strip (Earnings · Trips · Rating)
        MobileQuickStatStrip(
          stats: [
            (
              label: 'Net Pay',
              value: formatPhp(_earnings?.totalNet ?? 0),
              icon: LucideIcons.wallet,
              accent: BrandColors.emerald,
            ),
            (
              label: 'Trips',
              value: '${_earnings?.completedTripCount ?? rider?.completedTrips ?? 0}',
              icon: LucideIcons.bike,
              accent: BrandColors.primary,
            ),
            (
              label: 'Rating',
              value: '★ ${(rider?.rating ?? 5.0).toStringAsFixed(2)}',
              icon: LucideIcons.star,
              accent: BrandColors.amber,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Tactile 3-Mode Rider Dispatch Dock: Rush Board | Pa-Ride | Pa-Sugo
        MobileServiceQuickTiles(
          key: _tourDispatchTilesKey,
          selectedValue: _dispatchMode,
          onSelected: (v) => setState(() => _dispatchMode = v),
          options: [
            const MobileServiceOption(
              value: 'rush',
              label: 'Rush Board',
              subtitle: 'Reply to posts',
              icon: LucideIcons.sparkles,
              accent: BrandColors.amber,
              badge: 'RUSH',
            ),
            MobileServiceOption(
              value: 'ride',
              label: 'Pa-Ride',
              subtitle: 'Direct rides',
              icon: LucideIcons.bike,
              accent: BrandColors.primary,
              badge: _incomingRequests.isNotEmpty
                  ? '${_incomingRequests.length} NEW'
                  : 'LIVE',
            ),
            const MobileServiceOption(
              value: 'pasugo',
              label: 'Pa-Sugo',
              subtitle: 'Buy & deliver',
              icon: LucideIcons.shoppingBag,
              accent: BrandColors.emerald,
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (_dispatchMode == 'rush')
          KeyedSubtree(
            key: _tourRushBoardKey,
            child: RushRiderBoard(
              api: widget.api,
              wsEvents: widget.wsEvents,
              session: widget.session,
              isLockedPendingApproval: _isLockedPendingApproval,
              onSnack: _snack,
            ),
          )
        else if (_dispatchMode == 'pasugo')
          KeyedSubtree(
            key: _tourPasugoKey,
            child: PasugoRiderPanel(
              api: widget.api,
              wsEvents: widget.wsEvents,
              session: widget.session,
              isLockedPendingApproval: _isLockedPendingApproval,
              onSnack: _snack,
            ),
          )
        else ...[
        InteractiveTagoloanMap(
          pickup: active?.pickup,
          destination: active?.destination,
          presets: widget.config.locations,
          trackingStatus: active?.status,
          routeDistanceKm: active?.distanceKm,
          routeEtaMin: active?.estimatedMinutes,
          liveTransaction: active != null && _liveTx?.bookingId == active.id
              ? _liveTx
              : null,
          riders: [
            if (rider != null)
              MapMarkerRider(
                id: rider.userId,
                label: widget.session.user.fullName,
                mapX: rider.currentLocation.mapX,
                mapY: rider.currentLocation.mapY,
                lat: rider.currentLocation.lat,
                lng: rider.currentLocation.lng,
                isOnline: rider.isOnline,
                isAssigned: true,
                vehicleSlug: _riderVehicleSlug,
              ),
          ],
          height: 235,
          title: 'Rider Live Navigation',
        ),
        const SizedBox(height: 14),

        if (active != null) ...[
          _buildActiveTripControls(active),
          const SizedBox(height: 16),
        ],

        ModernSectionHeader(
          title: 'Incoming Dispatches',
          subtitle: _isLockedPendingApproval
              ? 'Locked until account verification is approved'
              : '${_incomingRequests.length} waiting in queue',
        ),
        const SizedBox(height: 10),
        if (_isLockedPendingApproval)
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.lock_rounded, color: BrandColors.amber),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Ride dispatch and trip acceptance are locked until your vehicle & 5 compliance requirements are approved by Admin.',
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _tabIndex = 4),
                  child: const Text('Setup'),
                ),
              ],
            ),
          )
        else if (_incomingRequests.isEmpty)
          const GlassCard(
            child: Text(
              'No incoming requests right now. Stay online to receive live dispatches.',
            ),
          )
        else
          for (int i = 0; i < _incomingRequests.length; i++)
            Builder(
              builder: (context) {
                final req = _incomingRequests[i];
                final claimedBy = _claimedByRider[req.id];
                final isClaimingThis = _claimingBookingId == req.id;
                final isDirectForMe =
                    req.preferredRiderId == widget.session.user.id;
                final schedLabel = req.scheduledFor.length >= 16
                    ? req.scheduledFor.substring(0, 16).replaceFirst('T', ' ')
                    : 'Now';
                final disabled =
                    _loading || _claimingBookingId != null || claimedBy != null;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    padding: const EdgeInsets.all(16),
                    borderColor: isDirectForMe
                        ? BrandColors.amber.withValues(alpha: 0.65)
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    req.passenger?.fullName ?? 'Passenger',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  if (isDirectForMe)
                                    const StatusBadge(
                                      label: '★ REQUESTED YOU',
                                      color: BrandColors.amber,
                                    ),
                                  if (claimedBy != null)
                                    StatusBadge(
                                      label: 'TAKEN BY $claimedBy',
                                      color: BrandColors.rose,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatPhp(req.fareBreakdown.riderNetEarnings),
                              style: AppTheme.monoStyle(
                                fontSize: 17,
                                color: BrandColors.emerald,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${req.pickup.name} → ${req.destination.name}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${req.distanceKm} km · Fare ${formatPhp(req.finalFare)} · ${req.paymentMethod.toUpperCase()} · Time: $schedLabel',
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        // Available Rider Commitment: ZERO Reject/Decline button while Available
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.shieldCheck,
                              size: 14,
                              color: BrandColors.emerald,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isDirectForMe
                                    ? 'Passenger selected you · Committed Available Assignment (no rejection)'
                                    : 'Available Mode active · Accept to serve immediately',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: BrandColors.emerald,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SystematicPressScale(
                          enabled: !disabled,
                          onTap: disabled ? null : () => _acceptBooking(req.id),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: disabled
                                  ? null
                                  : () => _acceptBooking(req.id),
                              icon: isClaimingThis
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      LucideIcons.checkCircle2,
                                      size: 17,
                                    ),
                              label: Text(
                                isClaimingThis
                                    ? 'Confirming...'
                                    : (claimedBy != null
                                          ? 'Already Taken'
                                          : (isDirectForMe
                                                ? 'Confirm & Serve Passenger'
                                                : 'Accept & Serve Ride')),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            )
                .animate(delay: Duration(milliseconds: 50 * i))
                .fadeIn(duration: 280.ms)
                .slideY(begin: 0.08, end: 0),
        ],
      ],
    );
  }

  Widget _buildActiveTripControls(EnrichedBooking trip) {
    final String? nextStatus;
    final String nextLabel;
    switch (trip.status) {
      case 'assigned':
        nextStatus = 'arriving';
        nextLabel = 'Start Driving to Pickup';
        break;
      case 'arriving':
        nextStatus = 'arrived';
        nextLabel = 'Mark Arrived at Pickup';
        break;
      case 'arrived':
        nextStatus = 'started';
        nextLabel = 'Start Trip';
        break;
      case 'started':
        nextStatus = 'completed';
        nextLabel = 'Complete Trip';
        break;
      default:
        nextStatus = null;
        nextLabel = '';
    }

    const stages = ['assigned', 'arriving', 'arrived', 'started', 'completed'];
    final currentIdx = stages.indexOf(trip.status);

    return GlassCard(
      padding: const EdgeInsets.all(16),
      borderColor: BrandColors.primary.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Active Trip Execution',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(fontSize: 16.5),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: trip.status),
            ],
          ),
          const SizedBox(height: 12),
          // Progress bar across trip stages
          Row(
            children: List.generate(stages.length, (i) {
              final reached = i <= currentIdx;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 5,
                  margin: EdgeInsets.only(right: i < stages.length - 1 ? 5 : 0),
                  decoration: BoxDecoration(
                    color: reached
                        ? BrandColors.primary
                        : BrandColors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          Text(
            'Passenger: ${trip.passenger?.fullName ?? trip.passengerId}'
            '${(trip.passenger?.phone ?? '').isNotEmpty ? ' (${trip.passenger!.phone})' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 4),
          Text(
            '${trip.pickup.name} → ${trip.destination.name}',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            'Fare ${formatPhp(trip.finalFare)} · Net ${formatPhp(trip.fareBreakdown.riderNetEarnings)} · ${trip.paymentMethod.toUpperCase()}',
            style: AppTheme.monoStyle(fontSize: 11.8),
          ),
          const SizedBox(height: 12),
          if (nextStatus != null)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: _loading
                  ? null
                  : () => _advanceStatus(trip, nextStatus!),
              icon: const Icon(LucideIcons.arrowRightCircle, size: 17),
              label: Text(
                nextLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(40),
                  ),
                  onPressed: () => openContextMessenger(
                    context,
                    api: widget.api,
                    wsEvents: widget.wsEvents,
                    session: widget.session,
                    contextType: 'ride',
                    contextId: trip.id,
                    onSnack: _snack,
                  ),
                  icon: const Icon(Icons.chat_rounded, size: 16),
                  label: const Text('Chat'),
                ),
              ),
              if (trip.status != 'started') ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                    ),
                    onPressed: _loading ? null : () => _openCancelDialog(trip),
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('Cancel'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsTab() {
    final e = _earnings;
    final daily = e?.dailyEarnings ?? 0;
    final weekly = e?.weeklyEarnings ?? 0;
    final monthly = e?.monthlyEarnings ?? 0;
    final maxY = ([daily, weekly, monthly, 50.0].reduce((a, b) => a > b ? a : b)) * 1.25;

    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: BrandColors.heroGradient,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Total Net Rider Earnings',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatPhp(e?.totalNet ?? 0),
                  style: AppTheme.monoStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Gross ${formatPhp(e?.totalGross ?? 0)} · Commission ${formatPhp(e?.totalCommission ?? 0)} · ${e?.completedTripCount ?? 0} Trips',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Earnings Breakdown (₱)',
                style: AppTheme.displayStyle(fontSize: 15.5),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 170,
                child: BarChart(
                  BarChartData(
                    maxY: maxY,
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (v, _) {
                            const labels = ['Daily', 'Weekly', 'Monthly'];
                            final idx = v.toInt();
                            if (idx < 0 || idx >= labels.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                labels[idx],
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      _bar(0, daily, BrandColors.sky),
                      _bar(1, weekly, BrandColors.primary),
                      _bar(2, monthly, BrandColors.emerald),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const ModernSectionHeader(
          title: 'Payout & Deduction Ledger',
          subtitle: 'Completed trip settlements',
        ),
        const SizedBox(height: 8),
        if (e == null || e.payoutRecords.isEmpty)
          const GlassCard(child: Text('No payouts recorded yet.'))
        else
          for (final rec in e.payoutRecords)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MobileLedgerRow(
                isCredit: rec.direction == 'credit',
                title: rec.description,
                subtitle: rec.category.replaceAll('_', ' ').toUpperCase(),
                timestamp: rec.createdAt.length >= 16
                    ? rec.createdAt.substring(0, 16).replaceFirst('T', ' ')
                    : null,
                amountText:
                    '${rec.direction == 'credit' ? '+' : '-'}${formatPhp(rec.amount)}',
              ),
            ),
      ],
    );
  }

  BarChartGroupData _bar(int x, double y, Color color) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y,
          color: color,
          width: 34,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    final history = _myBookings.where((b) => !b.isActive).toList();
    if (history.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
        children: const [
          GlassCard(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No completed or cancelled trips yet.'),
              ),
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      itemCount: history.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final b = history[i];
        return MobileTransactionCard(
          icon: LucideIcons.bike,
          accent: b.status == 'completed'
              ? BrandColors.emerald
              : BrandColors.rose,
          title: b.passenger?.fullName ?? 'Passenger Trip',
          statusLabel: b.status,
          routeOrDetail: '${b.pickup.name} → ${b.destination.name}',
          metaLine:
              '${b.distanceKm.toStringAsFixed(1)} km · ${b.paymentMethod.toUpperCase()}'
              '${b.passengerRating != null ? ' · ★ ${b.passengerRating!.stars}/5' : ''}',
          amountLabel: formatPhp(b.fareBreakdown.riderNetEarnings),
          amountSublabel: 'Net Pay · Fare ${formatPhp(b.finalFare)}',
          amountColor: BrandColors.emerald,
        );
      },
    );
  }

  Widget _buildProfileTab() {
    final rider = widget.session.riderProfile;
    final vehicle = widget.session.vehicle;
    final docs = widget.session.documents;
    final comp = _compliance ?? widget.session.compliance;
    final requiredDocs =
        comp?.requiredDocTypes ??
        const [
          'drivers_license',
          'government_id',
          'vehicle_registration',
          'vehicle_photo',
          'franchise_permit',
        ];
    final submitted = comp?.submittedDocTypes.toSet() ?? <String>{};

    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        VehicleMotionStage(
          selectedSlug: _riderVehicleSlug,
          autoCycle: false,
          height: 166,
          compact: true,
        ),
        const SizedBox(height: 14),

        // 0. Mandatory Rider Clear Profile Photo & Clear Valid Government ID
        Builder(
          builder: (context) {
            final photoDoc = docs
                .where((d) => d.docType == 'profile_photo')
                .firstOrNull;
            final govDoc = docs
                .where((d) => d.docType == 'government_id')
                .firstOrNull;
            return GlassCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ModernSectionHeader(
                    title: 'Required Identity Photos',
                    subtitle:
                        'Submit a clear face photo and valid Government ID for Admin validation',
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: BrandColors.primary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: BrandColors.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: () => showImageInspectionDialog(
                                context,
                                title: 'Rider Clear Profile Picture',
                                subtitle: photoDoc == null
                                    ? 'Current official avatar'
                                    : 'Submitted photo (${photoDoc.status.toUpperCase()})',
                                imageUrl:
                                    photoDoc?.fileUrl ??
                                    widget.session.user.avatarUrl,
                              ),
                              child: BrandImage(
                                url:
                                    photoDoc?.fileUrl ??
                                    widget.session.user.avatarUrl,
                                width: 56,
                                height: 56,
                                borderRadius: BorderRadius.circular(14),
                                fallbackIcon:
                                    Icons.face_retouching_natural_rounded,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      const Text(
                                        'Clear Profile Picture *',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      StatusBadge(
                                        label: photoDoc == null
                                            ? 'REQUIRED'
                                            : photoDoc.status,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Once validated by Admin, this photo is automatically set as your official Rider profile picture.',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(40),
                          ),
                          onPressed: _uploadingPhotoKind != null
                              ? null
                              : () => _uploadRequiredIdentityPhoto(
                                  'profile_photo',
                                ),
                          icon: _uploadingPhotoKind == 'profile_photo'
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.add_a_photo_rounded, size: 16),
                          label: Text(
                            photoDoc == null
                                ? 'Upload Clear Face Photo'
                                : 'Re-upload Clear Face Photo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: BrandColors.amber.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: BrandColors.amber.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: govDoc == null
                                  ? null
                                  : () => showImageInspectionDialog(
                                      context,
                                      title: 'Rider Clear Valid Government ID',
                                      subtitle:
                                          'Ref: ${govDoc.documentNumber} (${govDoc.status.toUpperCase()})',
                                      imageUrl: govDoc.fileUrl,
                                    ),
                              child: BrandImage(
                                url: govDoc?.fileUrl ?? '',
                                width: 56,
                                height: 56,
                                borderRadius: BorderRadius.circular(14),
                                fallbackIcon: Icons.credit_card_rounded,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      const Text(
                                        'Clear Valid Government ID *',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      StatusBadge(
                                        label: govDoc == null
                                            ? 'REQUIRED'
                                            : govDoc.status,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Upload a crisp, readable photo of your valid government-issued ID.',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(40),
                          ),
                          onPressed: _uploadingPhotoKind != null
                              ? null
                              : () => _uploadRequiredIdentityPhoto(
                                  'government_id',
                                ),
                          icon: _uploadingPhotoKind == 'government_id'
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.badge_rounded, size: 16),
                          label: Text(
                            govDoc == null
                                ? 'Upload Clear Valid ID Photo'
                                : 'Replace Valid ID Photo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),

        // 1. In-Portal Vehicle & Driver Identity Form
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Vehicle & Identity Details',
                      style: AppTheme.displayStyle(fontSize: 16.5),
                    ),
                  ),
                  StatusBadge(label: rider?.verificationStatus ?? 'pending'),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                vehicle?.makeModel.isNotEmpty == true
                    ? '${vehicle!.makeModel} · ${vehicle.plateNumber} · ${vehicle.color}'
                    : 'Fill in your vehicle & license details below to start validation',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue:
                    widget.config.categories.any(
                      (c) => c.id == _vehicleCategoryId,
                    )
                    ? _vehicleCategoryId
                    : (widget.config.categories.isNotEmpty
                          ? widget.config.categories.first.id
                          : null),
                decoration: const InputDecoration(
                  labelText: 'Vehicle Class',
                  prefixIcon: Icon(Icons.directions_car_rounded),
                ),
                items: widget.config.categories
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _vehicleCategoryId = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _vehicleModelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Vehicle Make & Model *',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _vehiclePlateCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Plate Number *',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _vehicleColorCtrl,
                      decoration: const InputDecoration(labelText: 'Color'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _licenseCtrl,
                decoration: const InputDecoration(
                  labelText: "Driver's License Number *",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _govIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Government ID Number *',
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _loading ? null : _submitOnboarding,
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('Save Vehicle & Identity Details'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. 5-Requirement Compliance Checklist & Upload inside Rider Portal
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ModernSectionHeader(
                title:
                    'Compliance Requirements (${submitted.length}/${requiredDocs.length})',
                subtitle: comp?.remainingLabel ?? 'Complete within 4 days',
              ),
              const SizedBox(height: 12),
              for (final docType in requiredDocs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        submitted.contains(docType)
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 19,
                        color: submitted.contains(docType)
                            ? BrandColors.emerald
                            : BrandColors.amber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          RiderComplianceSummary.labelForDocType(docType),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          submitted.contains(docType)
                              ? (docs
                                        .where((d) => d.docType == docType)
                                        .map((d) => d.documentNumber)
                                        .firstOrNull ??
                                    'Submitted')
                              : 'Missing',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: AppTheme.monoStyle(
                            fontSize: 11.2,
                            color: submitted.contains(docType)
                                ? BrandColors.emerald
                                : BrandColors.amber,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 22),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: requiredDocs.contains(_selectedDocType)
                    ? _selectedDocType
                    : requiredDocs.first,
                decoration: const InputDecoration(labelText: 'Requirement Type'),
                items: requiredDocs
                    .map(
                      (dt) => DropdownMenuItem(
                        value: dt,
                        child: Text(
                          RiderComplianceSummary.labelForDocType(dt),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedDocType = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _docNumCtrl,
                decoration: const InputDecoration(
                  labelText: 'Document / Permit / Inspection Reference #',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _uploadingPhotoKind != null
                    ? null
                    : () async {
                        setState(() => _uploadingPhotoKind = 'other_doc');
                        try {
                          final url = await pickAndUploadClearPhoto(
                            api: widget.api,
                            purpose: 'rider_doc',
                          );
                          if (url != null && url.isNotEmpty) {
                            setState(() => _pendingDocImageUrl = url);
                            _snack('Clear document photo attached!');
                          }
                        } catch (e) {
                          _snack(e.toString(), isError: true);
                        } finally {
                          if (mounted) {
                            setState(() => _uploadingPhotoKind = null);
                          }
                        }
                      },
                icon: const Icon(Icons.photo_camera_outlined, size: 17),
                label: Text(
                  _pendingDocImageUrl == null
                      ? 'Attach Clear Document Photo (Recommended)'
                      : 'Photo Attached ✓ (Tap to Change)',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _loading ? null : _submitDocument,
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Submit Compliance Document'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        CustomerServicePromptCard(
          api: widget.api,
          role: 'rider',
        ),
        const SizedBox(height: 14),
        AppWalkthroughReplayCard(
          role: 'rider',
          onLaunch: _openHelpLearningCenter,
        ),
        const SizedBox(height: 14),
        AccountEmailSecurityCard(
          api: widget.api,
          session: widget.session,
          onSessionUpdate: widget.onSessionUpdate,
          onSnack: _snack,
        ),
        const SizedBox(height: 14),
        MobilePermissionsCard(onSnack: _snack),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: widget.onLogout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Sign Out'),
        ),
      ],
    );
  }
}

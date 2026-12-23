import 'dart:async';

import 'package:animations/animations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/models/onboarding_models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/mobile_device_service.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../../domain/use_cases/pricing_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/app_walkthrough_guide.dart';
import '../../../core/widgets/cartoon_fleet_stage.dart';
import '../../../core/widgets/customer_service_feedback_sheet.dart';
import '../../../core/widgets/gamification_widgets.dart';
import '../../../core/widgets/gcash_topup_sheet.dart';
import '../../../core/widgets/help_learning_center.dart';
import '../../../core/widgets/interactive_guided_tour.dart';
import '../../../core/widgets/interactive_tagoloan_map.dart';
import '../../../core/widgets/mobile_permissions_card.dart';
import '../../../core/widgets/modern_ui.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/onboarding_practice_mode.dart';
import '../../../core/widgets/photo_upload_helper.dart';
import '../../../core/widgets/weather_live_banner.dart';
import '../../messenger/views/messenger_inbox_screen.dart';
import '../../rush/views/rush_customer_board.dart';
import 'pasugo_passenger_panel.dart';

class PassengerPortalScreen extends StatefulWidget {
  const PassengerPortalScreen({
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
  State<PassengerPortalScreen> createState() => _PassengerPortalScreenState();
}

class _PassengerPortalScreenState extends State<PassengerPortalScreen> {
  int _tabIndex = 0; // 0=Home, 1=Trips, 2=Rewards, 3=Wallet, 4=Profile
  String _serviceMode = 'rush'; // 'rush' | 'ride' | 'pasugo' | 'deliver'
  String _bookingStep = 'form'; // 'form' | 'drivers' | 'active'

  late String _selectedCategoryId;
  String _rideMode = 'single';
  int _passengerCount = 1;
  String _paymentMethod = 'ewallet';
  late GeoPoint _pickup;
  late GeoPoint _destination;
  String _selectingFor = 'destination';

  bool _loading = false;
  bool _loadingDrivers = false;
  bool _driversFallbackUsed = false;
  DateTime? _scheduledTime; // null = immediate pickup ("Book Now")
  List<NearbyDriverOption> _nearbyDrivers = const [];
  List<EnrichedBooking> _bookings = const [];
  List<PaymentRecord> _payments = const [];
  List<TransactionRecord> _transactions = const [];
  List<NotificationRecord> _notifications = const [];
  List<SupportTicket> _tickets = const [];
  int _unreadChatCount = 0;
  GamificationDashboard? _gamification;
  LeaderboardResponse? _leaderboard;
  String _lbCategory = 'points_earned';
  String? _lbMonth;
  bool _lbLoading = false;
  String? _busyVoucherId;
  String? _lastKnownTierSlug;
  final _profileNameCtrl = TextEditingController();
  final _profilePhoneCtrl = TextEditingController();
  final _profileValidIdCtrl = TextEditingController();
  bool _uploadingAvatar = false;
  bool _uploadingValidId = false;
  bool _savingProfile = false;
  bool _walkthroughChecked = false;
  OnboardingMeResponse? _onboardingData;
  final GlobalKey _tourChatKey = GlobalKey();
  final GlobalKey _tourHelpKey = GlobalKey();
  final GlobalKey _tourSosKey = GlobalKey();
  final GlobalKey _tourWeatherKey = GlobalKey();
  final GlobalKey _tourServicesKey = GlobalKey();
  final GlobalKey _tourRushBoardKey = GlobalKey();
  final GlobalKey _tourMapKey = GlobalKey();
  final GlobalKey _tourPasugoKey = GlobalKey();
  final GlobalKey _tourBottomNavKey = GlobalKey();
  LiveTransactionSnapshot? _liveTx;
  final List<({double lat, double lng, double mapX, double mapY})> _liveTrail =
      [];

  StreamSubscription<WsEvent>? _wsSub;

  EnrichedBooking? get _activeBooking =>
      _bookings.where((b) => b.isActive).firstOrNull;

  RideCategory get _selectedCategory =>
      widget.config.categories
          .where((c) => c.id == _selectedCategoryId)
          .firstOrNull ??
      widget.config.categories.first;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.config.categories.isNotEmpty
        ? widget.config.categories.first.id
        : 'cat_car';
    final locs = widget.config.locations;
    _pickup = locs.isNotEmpty
        ? locs.first
        : const GeoPoint(
            name: 'Tagoloan Municipal Hall',
            district: 'Poblacion, Tagoloan',
            address: 'National Highway, Brgy. Poblacion',
            lat: 8.5394,
            lng: 124.7538,
            mapX: 24.69,
            mapY: 43.93,
          );
    _destination = locs.length > 2
        ? locs[2]
        : (locs.length > 1 ? locs[1] : _pickup);

    _profileNameCtrl.text = widget.session.user.fullName;
    _profilePhoneCtrl.text = widget.session.user.phone;
    _profileValidIdCtrl.text =
        widget.session.passengerProfile?.validIdNumber ?? '';

    _refreshAll();
    _wsSub = widget.wsEvents.listen(_onWsEvent);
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
          // Launch the live animated app-pointing tour directly on the real portal
          // so new users watch the app transition across tabs & point to each feature!
          await _launchPassengerGuidedTour(
            syncAsOnboarding: true,
            initialStep: data.progress.currentStep,
            initialLanguage: data.progress.language,
          );
        }
        return;
      }
      return;
    } catch (_) {
      // Fall back to local storage check if server is unreachable
    }
    final shouldShow = await AppWalkthroughStorage.shouldAutoTrigger(
      userId: widget.session.user.id,
      role: 'passenger',
      createdAtIso: widget.session.user.createdAt,
      hasExistingActivity:
          (widget.session.passengerProfile?.totalTrips ?? 0) > 0,
    );
    if (!shouldShow || !mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 420));
    if (!mounted) return;
    await _launchPassengerGuidedTour(syncAsOnboarding: true);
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
      role: 'passenger',
      userId: widget.session.user.id,
      steps: stepsOverride,
      initialStep: initialStep,
      initialLanguage: data.progress.language,
      isUpdateOnly: data.isUpdateOnly && stepsOverride == data.unseenNewSteps,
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
      await _launchPassengerGuidedTour();
    } else if (outcome.launchPracticeMode) {
      await _launchPassengerPracticeMode();
    } else if (outcome.openHelpCenter) {
      await _openHelpLearningCenter();
    }
  }

  Future<void> _launchPassengerGuidedTour({
    bool syncAsOnboarding = false,
    int initialStep = 0,
    String initialLanguage = 'en',
  }) async {
    if (!mounted) return;
    Future<void> goHomeMode(String mode) async {
      if (!mounted) return;
      if (_tabIndex != 0 || _serviceMode != mode) {
        setState(() {
          _tabIndex = 0;
          _serviceMode = mode;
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
        targetKey: _tourWeatherKey,
        stepId: 'pax_01_welcome',
        stepBadge: 'WELCOME TO TAGOLOAN RIDES',
        stepBadgeCeb: 'MAAYONG PAG-ABOT SA TAGOLOAN RIDES',
        title: 'Live Tagoloan Weather & Local Updates',
        titleCeb: 'Live nga Panahon ug Pahibalo sa Tagoloan',
        description:
            'Welcome! As we move through the app, this spotlight will glide and point to each real feature. First, right here is your real-time Tagoloan rain, sunny, and midnight travel advisory.',
        descriptionCeb:
            'Maayong pag-abot! Kini nga giya molihok ug motudlo sa matag tinuod nga button sa app. Dinhi sa ibabaw makita ang live nga panahon sa Tagoloan.',
        pointerLabel: 'Live weather here',
        pointerLabelCeb: 'Live panahon dinhi',
        icon: LucideIcons.cloudSun,
        accent: BrandColors.sky,
        onBeforeShow: () => goHomeMode('rush'),
      ),
      GuidedTourStop(
        targetKey: _tourServicesKey,
        stepId: 'pax_03_services',
        stepBadge: 'CHOOSE YOUR SERVICE',
        stepBadgeCeb: 'PILI UG SERBISYO',
        title: 'Rush Board, Pa-Ride & Pa-Sugo in One App',
        titleCeb: 'Rush Board, Pa-Ride ug Pa-Sugo sa Usa ka App',
        description:
            'Tap any of these 3 cards anytime: Rush Board (community customer-choice Pasakay, Pasugo, Pasa-Buy & Pick-Up), Pa-Ride (direct map booking), or Pa-Sugo (buy & deliver errands).',
        descriptionCeb:
            'Pindota bisan asa niining 3 ka serbisyo: Rush Board (ikaw mopili sa rider), Pa-Ride (direkta sa mapa), o Pa-Sugo (pasa-buy ug hatod).',
        pointerLabel: 'Switch services here',
        pointerLabelCeb: 'Ilis ug serbisyo dinhi',
        icon: LucideIcons.sparkles,
        accent: BrandColors.primary,
        onBeforeShow: () => goHomeMode('rush'),
      ),
      GuidedTourStop(
        targetKey: _tourRushBoardKey,
        stepId: 'pax_05_rider_responses',
        stepBadge: 'TAGOLOAN RUSH BOARD',
        stepBadgeCeb: 'TAGOLOAN RUSH BOARD',
        title: 'Post a Request & Choose Your Own Rider',
        titleCeb: 'Pag-post ug Request ug Pilia ang Rider',
        description:
            'Right here on Rush Board, post Pasakay, Pasugo, Pasa-Buy, or Pick-Up (public or anonymous). Available riders reply with their current barangay—you compare and confirm BOOKED with the rider you trust!',
        descriptionCeb:
            'Dinhi sa Rush Board, mag-post ka ug request (pwede anonymous). Motubag ang mga rider sa ilang lokasyon ug IKAW ang mopili ug mo-confirm ug BOOKED.',
        pointerLabel: 'Post & pick rider here',
        pointerLabelCeb: 'Post ug pilia rider dinhi',
        icon: LucideIcons.users,
        accent: BrandColors.primary,
        onBeforeShow: () => goHomeMode('rush'),
      ),
      GuidedTourStop(
        targetKey: _tourMapKey,
        stepId: 'pax_04_create_request',
        stepBadge: 'LIVE TAGOLOAN MAP',
        stepBadgeCeb: 'LIVE MAPA SA TAGOLOAN',
        title: 'Pin Pickup & Drop-off on the Tagoloan Map',
        titleCeb: 'Itudlo ang Pickup ug Drop-off sa Mapa',
        description:
            'We just switched you to Pa-Ride! Tap any barangay or use Locate Me on this interactive Tagoloan map (all 10 barangays including Rosario) to see verified riders and terminals.',
        descriptionCeb:
            'Gibutang ka namo sa Pa-Ride! Pindota ang mapa sa Tagoloan aron itudlo ang imong pickup ug drop-off ug makita ang mga duol nga rider.',
        pointerLabel: 'Interactive map here',
        pointerLabelCeb: 'Live nga mapa dinhi',
        icon: LucideIcons.mapPin,
        accent: BrandColors.sky,
        onBeforeShow: () => goHomeMode('ride'),
      ),
      GuidedTourStop(
        targetKey: _tourPasugoKey,
        stepId: 'pax_03_services',
        stepBadge: 'PA-SUGO BUY & DELIVER',
        stepBadgeCeb: 'PA-SUGO PASA-BUY UG HATOD',
        title: 'Order Food, Groceries & Errands',
        titleCeb: 'Magpapalit ug Pagkaon o Groceries',
        description:
            'Now you are viewing Pa-Sugo! List items from Jollibee, Public Market, or pharmacies, set your budget and substitution preference, and review the store receipt photo before paying.',
        descriptionCeb:
            'Karon anaa ka sa Pa-Sugo! Ilista ang paliton, ibutang ang budget, ug tan-awa ang litrato sa resibo sa tindahan sa dili pa mobayad.',
        pointerLabel: 'Pa-Sugo form here',
        pointerLabelCeb: 'Pa-Sugo form dinhi',
        icon: LucideIcons.shoppingBag,
        accent: BrandColors.emerald,
        onBeforeShow: () => goHomeMode('pasugo'),
      ),
      GuidedTourStop(
        targetKey: _tourChatKey,
        stepId: 'pax_07_messenger',
        stepBadge: 'PRIVATE MESSENGER',
        stepBadgeCeb: 'PRIBADONG MESSENGER',
        title: 'Chat Privately with Text, Emojis & Photos',
        titleCeb: 'Makig-chat Gamit Text, Emoji ug Litrato',
        description:
            'Tap this chat bubble to message your chosen rider privately—share landmark photos or item instructions. For anonymous requests, your identity stays hidden until you message your chosen rider.',
        descriptionCeb:
            'Pindota kini nga chat button aron makig-estorya sa imong napili nga rider gamit ang text, emoji, o litrato sa lokasyon.',
        pointerLabel: 'Open Messenger here',
        pointerLabelCeb: 'Ablihi ang Chat dinhi',
        icon: LucideIcons.messageCircle,
        accent: BrandColors.violet,
        onBeforeShow: () => goHomeMode('rush'),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourBottomNavKey,
        stepId: 'pax_09_tracking',
        stepBadge: 'TRIPS & STATUS TRACKING',
        stepBadgeCeb: 'MGA BIYAHE UG STATUS',
        title: 'Track Active Trips & Digital Receipts',
        titleCeb: 'Sunda ang Biyahe ug mga Resibo',
        description:
            'We just switched to your Trips tab! Check live status updates, view completed bookings, rate riders, and open digital receipts anytime from this bottom bar.',
        descriptionCeb:
            'Mibalhin kita sa Trips tab! Makita dinhi ang status sa imong biyahe, mga nahuman nga booking, ug digital nga resibo.',
        pointerLabel: 'Trips tab active',
        pointerLabelCeb: 'Trips tab dinhi',
        icon: LucideIcons.route,
        accent: BrandColors.primary,
        onBeforeShow: () => goTab(1),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourBottomNavKey,
        stepId: 'pax_10_notifications_history',
        stepBadge: 'REWARDS & TIERS',
        stepBadgeCeb: 'REWARDS UG TIERS',
        title: 'Earn Points, Vouchers & Membership Tiers',
        titleCeb: 'Pagtigom ug Points ug Vouchers',
        description:
            'Now we switched to your Rewards tab! Every completed trip earns points from Bronze up to Platinum Passenger, plus weekly challenges, vouchers, and monthly leaderboards.',
        descriptionCeb:
            'Mibalhin kita sa Rewards tab! Kada human nga biyahe makadawat ka ug points gikan sa Bronze hangtod Platinum ug mga discount voucher.',
        pointerLabel: 'Rewards & Wallet tabs',
        pointerLabelCeb: 'Rewards ug Wallet dinhi',
        icon: LucideIcons.trophy,
        accent: BrandColors.amber,
        onBeforeShow: () => goTab(2),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourSosKey,
        stepId: 'pax_12_safety',
        stepBadge: 'SAFETY FIRST',
        stepBadgeCeb: 'KALUWASAN UNA',
        title: 'Emergency SOS & Safety Support',
        titleCeb: 'Emergency SOS ug Suporta',
        description:
            'Only book officially verified riders and never share OTP codes. Tap this red SOS icon anytime if you need priority Tagoloan safety support or want to report a concern.',
        descriptionCeb:
            'Pilia lang ang verified nga rider ug ayaw ihatag ang OTP. Pindota kining pula nga SOS button kon kinahanglan ug tabang.',
        pointerLabel: 'SOS button here',
        pointerLabelCeb: 'SOS button dinhi',
        icon: LucideIcons.shieldAlert,
        accent: BrandColors.rose,
        onBeforeShow: () => goHomeMode('rush'),
        autoScroll: false,
      ),
      GuidedTourStop(
        targetKey: _tourHelpKey,
        stepId: 'pax_13_complete',
        stepBadge: 'YOU ARE READY!',
        stepBadgeCeb: 'ANDAM NA KA!',
        title: 'Replay Tour, Practice Mode & FAQs Anytime',
        titleCeb: 'Balika ang Tour, Praktis ug FAQs Bisan Kanus-a',
        description:
            'You are all set for Tagoloan Rides! Tap this Help book icon anytime to replay this live tour, test bookings safely in Practice Mode, or read the full 13-step guide & FAQs.',
        descriptionCeb:
            'Andam na ka sa Tagoloan Rides! Pindota kining Help icon bisan kanus-a aron balikon ang tour, mosulay sa Practice Mode, o mobasa sa FAQs.',
        pointerLabel: 'Help & Practice here',
        pointerLabelCeb: 'Help ug Praktis dinhi',
        icon: LucideIcons.bookOpen,
        accent: BrandColors.emerald,
        onBeforeShow: () => goHomeMode('rush'),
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
          'passenger',
        );
        try {
          await widget.api.updateOnboardingProgress({
            'status': 'skipped',
            'currentStep': idx,
            'language': lang,
          });
        } catch (_) {}
      },
      onOpenPractice: () => unawaited(_launchPassengerPracticeMode()),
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
      await goHomeMode('rush');
    }

    if (result.completed) {
      await AppWalkthroughStorage.markCompleted(
        widget.session.user.id,
        'passenger',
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
        _snack('Interactive app tour completed! Welcome to Tagoloan Rides.');
      }
    }
  }

  Future<void> _launchPassengerPracticeMode() async {
    final done = await showOnboardingPracticeMode(context, role: 'passenger');
    if (done) {
      try {
        await widget.api.updateOnboardingProgress({'practiceCompleted': true});
      } catch (_) {}
      _snack('Practice Mode completed! Ready for your first real request.');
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
          role: 'passenger',
          initialData: current,
          onResumeOrReplayTutorial: () {
            final d = _onboardingData ?? current;
            unawaited(
              _launchPassengerGuidedTour(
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
              await _launchPassengerGuidedTour(
                syncAsOnboarding: true,
                initialStep: 0,
                initialLanguage: fresh.progress.language,
              );
            } catch (_) {
              if (mounted) {
                await _launchPassengerGuidedTour(syncAsOnboarding: true);
              }
            }
          },
          onLaunchGuidedTour: () => unawaited(_launchPassengerGuidedTour()),
          onLaunchPracticeMode: () => unawaited(_launchPassengerPracticeMode()),
          onOpenSingleStep: (step) {
            final d = _onboardingData ?? current;
            if (d != null) {
              unawaited(
                showSyncedRoleOnboardingModal(
                  pageCtx,
                  api: widget.api,
                  role: 'passenger',
                  userId: widget.session.user.id,
                  steps: [step],
                  initialLanguage: d.progress.language,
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
      role: 'passenger',
      userName: widget.session.user.fullName,
      userId: widget.session.user.id,
    );
    if (targetTab != null && mounted) {
      setState(() => _tabIndex = targetTab);
    }
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _profileNameCtrl.dispose();
    _profilePhoneCtrl.dispose();
    _profileValidIdCtrl.dispose();
    super.dispose();
  }

  void _onWsEvent(WsEvent ev) {
    if (ev.type == 'transaction:live_tick' &&
        ev.payload is Map<String, dynamic>) {
      if (!mounted) return;
      setState(() {
        _liveTx = LiveTransactionSnapshot.fromJson(
          ev.payload as Map<String, dynamic>,
        );
      });
    } else if (ev.type == 'wallet:updated') {
      final p = ev.payload is Map<String, dynamic>
          ? ev.payload as Map<String, dynamic>
          : const <String, dynamic>{};
      final decision = p['decision']?.toString() ?? '';
      final creditedAmt = (p['creditedAmount'] as num?)?.toDouble();
      final nextBal = (p['walletBalance'] as num?)?.toDouble();
      if (nextBal != null && widget.session.passengerProfile != null) {
        widget.onSessionUpdate(
          widget.session.copyWith(
            passengerProfile: widget.session.passengerProfile!.copyWith(
              walletBalance: nextBal,
            ),
          ),
        );
      }
      if (decision == 'approved') {
        _snack(
          'GCash Top-Up Confirmed! ${creditedAmt != null ? formatPhp(creditedAmt) : 'Your top-up'} has been verified and added to your wallet.',
        );
      } else if (decision == 'rejected') {
        final reason =
            p['rejectionReason']?.toString() ??
            'Real transfer could not be verified.';
        _snack('GCash Top-Up Not Confirmed: $reason', isError: true);
      }
      _refreshAll();
    } else if (ev.type == 'booking:updated' ||
        ev.type == 'rider:availability' ||
        ev.type == 'gamification:updated' ||
        ev.type.startsWith('messenger:')) {
      _refreshAll();
    } else if (ev.type == 'rider:location' &&
        ev.payload is Map<String, dynamic>) {
      final p = ev.payload as Map<String, dynamic>;
      final active = _activeBooking;
      if (active != null && active.riderId == p['riderId']) {
        final loc = p['currentLocation'];
        if (loc is Map<String, dynamic>) {
          setState(() {
            _liveTrail.add((
              lat: (loc['lat'] as num).toDouble(),
              lng: (loc['lng'] as num).toDouble(),
              mapX: (loc['mapX'] as num).toDouble(),
              mapY: (loc['mapY'] as num).toDouble(),
            ));
            if (_liveTrail.length > 40) _liveTrail.removeAt(0);
          });
        }
        _refreshBookingsAndSession();
      }
    }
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

  Future<void> _refreshBookingsAndSession() async {
    try {
      final results = await Future.wait([
        widget.api.getMyBookings(),
        widget.api.me(),
      ]);
      if (!mounted) return;
      final bookings = results[0] as List<EnrichedBooking>;
      final me = results[1] as AuthSession;
      widget.onSessionUpdate(me);
      setState(() {
        _bookings = bookings;
        if (bookings.any((b) => b.isActive)) {
          _bookingStep = 'active';
        } else if (_bookingStep == 'active') {
          _bookingStep = 'form';
          _liveTrail.clear();
        }
      });
    } catch (_) {}
  }

  Future<void> _refreshAll() async {
    try {
      final results = await Future.wait([
        widget.api.getMyBookings(),
        widget.api.getMyPayments(),
        widget.api.getNotifications(),
        widget.api.getMyTickets(),
        widget.api.me(),
      ]);
      GamificationDashboard? gamDash;
      LeaderboardResponse? lb;
      int unreadChat = _unreadChatCount;
      try {
        gamDash = await widget.api.getMyGamification();
        lb = await widget.api.getLeaderboard(
          role: 'passenger',
          category: _lbCategory,
          monthKey: _lbMonth,
        );
      } catch (_) {}
      try {
        final chat = await widget.api.getMessengerConversations();
        unreadChat = chat.totalUnread;
      } catch (_) {}
      if (!mounted) return;
      final bookings = results[0] as List<EnrichedBooking>;
      final payData =
          results[1]
              as ({
                List<PaymentRecord> payments,
                List<TransactionRecord> transactions,
              });
      final notifications = results[2] as List<NotificationRecord>;
      final tickets = results[3] as List<SupportTicket>;
      final me = results[4] as AuthSession;

      final prevTier = _lastKnownTierSlug;
      final nextTier = gamDash?.account.currentTierSlug;
      if (prevTier != null && nextTier != null && prevTier != nextTier) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && gamDash != null) {
            showTierUpgradeCelebration(
              context,
              tierSlug: nextTier,
              tierName: gamDash.currentTier.name,
              role: 'passenger',
            );
          }
        });
      }

      widget.onSessionUpdate(me);
      setState(() {
        _bookings = bookings;
        _payments = payData.payments;
        _transactions = payData.transactions;
        _notifications = notifications;
        _tickets = tickets;
        _unreadChatCount = unreadChat;
        if (gamDash != null) {
          _gamification = gamDash;
          _lastKnownTierSlug = gamDash.account.currentTierSlug;
        }
        if (lb != null) _leaderboard = lb;
        if (bookings.any((b) => b.isActive)) {
          _bookingStep = 'active';
        } else if (_bookingStep == 'active') {
          _bookingStep = 'form';
        }
      });
      await _loadRecommendedDrivers();
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _loadRecommendedDrivers({bool showErrors = false}) async {
    if (_pickup.name == _destination.name) return;
    if (mounted) setState(() => _loadingDrivers = true);
    try {
      final res = await widget.api.getNearbyDrivers(
        categoryId: _selectedCategoryId,
        pickupLat: _pickup.lat,
        pickupLng: _pickup.lng,
        destLat: _destination.lat,
        destLng: _destination.lng,
        rideMode: _rideMode,
        includeFallback: true,
      );
      if (!mounted) return;
      setState(() {
        _nearbyDrivers = res.options;
        _driversFallbackUsed = res.fallbackUsed;
      });
    } catch (e) {
      if (showErrors) _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingDrivers = false);
    }
  }

  Future<void> _pickCustomScheduleTime() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _scheduledTime ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 7)),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _scheduledTime ?? now.add(const Duration(minutes: 20)),
      ),
    );
    if (pickedTime == null || !mounted) return;
    final dt = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    setState(() => _scheduledTime = dt);
  }

  String _formatScheduleLabel(DateTime? dt) {
    if (dt == null) return 'Now (Immediate Pickup)';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final isToday =
        dt.year == DateTime.now().year &&
        dt.month == DateTime.now().month &&
        dt.day == DateTime.now().day;
    return isToday
        ? 'Today at $h:$m'
        : '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} $h:$m';
  }

  Future<void> _searchDrivers() async {
    if (_pickup.name == _destination.name) {
      _snack(
        'Choose a different destination from your pickup point.',
        isError: true,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await _loadRecommendedDrivers(showErrors: true);
      if (!mounted) return;
      setState(() => _bookingStep = 'drivers');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createBooking(NearbyDriverOption? driver) async {
    if (_pickup.name == _destination.name) {
      _snack(
        'Choose a different destination from your pickup point.',
        isError: true,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final scheduleIso =
          (_scheduledTime ?? DateTime.now()).toIso8601String();
      await widget.api.createBooking({
        'pickup': _pickup.toJson(),
        'destination': _destination.toJson(),
        'categoryId': driver?.category.id ?? _selectedCategoryId,
        'rideMode': _rideMode,
        'passengerCount': _passengerCount,
        'scheduledFor': scheduleIso,
        'paymentMethod': _paymentMethod,
        if (driver != null) 'preferredRiderId': driver.riderId,
      });
      await _refreshAll();
      _snack(
        driver != null
            ? 'Request sent to ${driver.fullName} & nearby available riders! Waiting for acceptance.'
            : 'Ride request broadcast to all available riders! Waiting for acceptance.',
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _payBooking(EnrichedBooking booking, String method) async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.payBooking(booking.id, method);
      if (!mounted) return;
      if (res.requiresGatewayConfirmation && res.payment != null) {
        await _openGatewayModal(res.payment!);
      } else {
        _snack('Payment updated (${method.toUpperCase()}).');
      }
      await _refreshAll();
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _topupWallet(double amount) async {
    final submitted = await showGcashTopupSheet(
      context,
      api: widget.api,
      merchant: widget.config.settings.gcashMerchant,
      defaultSenderName: widget.session.user.fullName,
      defaultSenderNumber: widget.session.user.phone,
      initialAmount: amount,
    );
    if (submitted == true && mounted) {
      await _refreshAll();
    }
  }

  Future<void> _openGatewayModal(PaymentRecord payment) async {
    final refCtrl = TextEditingController();
    final authCtrl = TextEditingController();
    await showModernCrudModal<void>(
      context,
      title: 'Online Payment Verification',
      subtitle: 'Receipt #${payment.receiptNumber}',
      icon: LucideIcons.creditCard,
      accentColor: BrandColors.primary,
      primaryLabel: 'Submit Payment Reference',
      primaryIcon: LucideIcons.shieldCheck,
      cancelLabel: 'Close',
      bodyBuilder: (ctx, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: BrandColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: BrandColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'AMOUNT DUE',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: BrandColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatPhp(payment.amount),
                  style: AppTheme.displayStyle(
                    fontSize: 26,
                    color: BrandColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: refCtrl,
            decoration: const InputDecoration(
              labelText: 'Real GCash / Bank Reference #',
              hintText: 'Enter actual transaction reference',
              prefixIcon: Icon(LucideIcons.hash, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: authCtrl,
            decoration: const InputDecoration(
              labelText: 'Verification / Approval Code',
              hintText: 'Enter payment confirmation code',
              prefixIcon: Icon(LucideIcons.keyRound, size: 18),
            ),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await widget.api.confirmGatewayPayment(
            payment.id,
            gatewayReference: refCtrl.text.trim(),
            authorizationCode: authCtrl.text.trim(),
          );
          await _refreshAll();
          _snack('Online payment verified!');
        } catch (e) {
          _snack(e.toString(), isError: true);
        }
      },
    );
    refCtrl.dispose();
    authCtrl.dispose();
  }

  Future<void> _openCancelDialog(EnrichedBooking booking) async {
    final reasonCtrl = TextEditingController(text: 'Change of plans');
    await showModernCrudModal<void>(
      context,
      title: 'Cancel Ride',
      subtitle: 'Let your rider know why you are cancelling this booking',
      icon: LucideIcons.circleX,
      accentColor: BrandColors.rose,
      primaryLabel: 'Cancel Booking',
      primaryIcon: LucideIcons.circleX,
      primaryColor: BrandColors.rose,
      cancelLabel: 'Keep Ride',
      maxWidth: 440,
      bodyBuilder: (ctx, _) => TextField(
        controller: reasonCtrl,
        maxLines: 2,
        decoration: const InputDecoration(
          labelText: 'Cancellation reason',
          prefixIcon: Icon(LucideIcons.messageSquare, size: 18),
        ),
      ),
      onPrimary: (_) async {
        try {
          await widget.api.cancelBooking(
            booking.id,
            reasonCtrl.text.trim(),
          );
          await _refreshAll();
          _snack('Booking cancelled.');
        } catch (e) {
          _snack(e.toString(), isError: true);
        }
      },
    );
    reasonCtrl.dispose();
  }

  Future<void> _openRateDialog(EnrichedBooking booking) async {
    int stars = 5;
    final commentCtrl = TextEditingController();
    await showModernWoltSheet(
      context,
      title: 'Rate Your Rider',
      subtitle: 'Help reward Tagoloan\'s top-performing local riders',
      child: StatefulBuilder(
        builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final idx = i + 1;
                  return IconButton(
                    onPressed: () => setModalState(() => stars = idx),
                    icon: Icon(
                      idx <= stars
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: BrandColors.amber,
                      size: 38,
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: commentCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Share a quick compliment or note (optional)',
                prefixIcon: Icon(LucideIcons.messageSquare),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Later'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () async {
                      try {
                        await widget.api.rateBooking(
                          booking.id,
                          stars: stars,
                          comment: commentCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        await _refreshAll();
                        _snack('Thank you for rating your rider $stars★!');
                      } catch (e) {
                        _snack(e.toString(), isError: true);
                      }
                    },
                    icon: const Icon(LucideIcons.star, size: 16),
                    label: const Text('Submit Rating'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    commentCtrl.dispose();
  }

  Future<void> _openSupportDialog({
    String? bookingId,
    String initialCategory = 'sos',
  }) async {
    String category = initialCategory;
    final subjectCtrl = TextEditingController(
      text: initialCategory == 'sos' ? 'Emergency SOS Assistance' : '',
    );
    final descCtrl = TextEditingController();
    final isSos = initialCategory == 'sos';
    await showModernCrudModal<void>(
      context,
      title: 'Safety & Support Center',
      subtitle: isSos
          ? 'Priority dispatch alert to Tagoloan Safety Ops'
          : 'Submit a support ticket or safety report',
      icon: isSos ? LucideIcons.shieldAlert : LucideIcons.lifeBuoy,
      accentColor: isSos ? BrandColors.rose : BrandColors.primary,
      primaryLabel: 'Submit Ticket',
      primaryIcon: LucideIcons.send,
      primaryColor: isSos ? BrandColors.rose : BrandColors.primary,
      bodyBuilder: (ctx, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: category,
            decoration: const InputDecoration(
              labelText: 'Category',
              prefixIcon: Icon(LucideIcons.tag, size: 18),
            ),
            items: const [
              DropdownMenuItem(value: 'sos', child: Text('Emergency SOS')),
              DropdownMenuItem(
                value: 'report_rider',
                child: Text('Report Rider'),
              ),
              DropdownMenuItem(
                value: 'lost_item',
                child: Text('Lost Item'),
              ),
              DropdownMenuItem(
                value: 'payment_issue',
                child: Text('Payment Issue'),
              ),
              DropdownMenuItem(value: 'general', child: Text('General')),
            ],
            onChanged: (v) {
              if (v != null) setModalState(() => category = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: subjectCtrl,
            decoration: const InputDecoration(
              labelText: 'Subject',
              prefixIcon: Icon(LucideIcons.fileText, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Details',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
      onPrimary: (_) async {
        try {
          await widget.api.createSupportTicket(
            bookingId: bookingId,
            category: category,
            subject: subjectCtrl.text.trim(),
            description: descCtrl.text.trim(),
          );
          await _refreshAll();
          _snack('Support request submitted.');
        } catch (e) {
          _snack(e.toString(), isError: true);
        }
      },
    );
    subjectCtrl.dispose();
    descCtrl.dispose();
  }

  void _openNotificationsSheet() {
    showModernWoltSheet(
      context,
      title: 'Notifications',
      subtitle: 'Live ride, Pa-Sugo, rewards & Tagoloan weather updates',
      trailingAction: TextButton(
        onPressed: () async {
          final nav = Navigator.of(context);
          await widget.api.markNotificationsRead();
          await _refreshAll();
          if (mounted && nav.canPop()) nav.pop();
        },
        child: const Text('Mark all read'),
      ),
      child: _notifications.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Icon(LucideIcons.bellCheck, size: 36, color: BrandColors.primary),
                  SizedBox(height: 10),
                  Text('You are all caught up!'),
                ],
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < _notifications.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor:
                          (_notifications[i].read
                                  ? Colors.grey
                                  : BrandColors.primary)
                              .withValues(alpha: 0.14),
                      child: Icon(
                        _notifications[i].read
                            ? LucideIcons.bell
                            : LucideIcons.bellRing,
                        color: _notifications[i].read
                            ? Colors.grey
                            : BrandColors.primary,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      _notifications[i].title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: Text(
                      _notifications[i].message,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  void _showReceiptDialog(EnrichedBooking b) {
    showModernWoltSheet(
      context,
      title: 'Digital Trip Receipt',
      subtitle: 'Booking ${b.id}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BrandColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: BrandColors.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.route, color: BrandColors.primary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${b.pickup.name} → ${b.destination.name}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _kv('Base Fare', formatPhp(b.fareBreakdown.baseFare)),
          _kv(
            'Distance (${b.distanceKm} km)',
            formatPhp(b.fareBreakdown.distanceFare),
          ),
          _kv(
            'Time (${b.estimatedMinutes} min)',
            formatPhp(b.fareBreakdown.timeFare),
          ),
          if (b.fareBreakdown.waitingFare > 0)
            _kv('Waiting', formatPhp(b.fareBreakdown.waitingFare)),
          const Divider(height: 20),
          _kv('Total Fare', formatPhp(b.finalFare), bold: true),
          _kv(
            'Payment',
            '${b.paymentMethod.toUpperCase()} (${b.paymentStatus})',
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              k,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Text(
              v,
              textAlign: TextAlign.end,
              style: AppTheme.monoStyle(
                fontSize: bold ? 14 : 12.2,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: bold ? BrandColors.primary : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications.where((n) => !n.read).length;
    final walletBalance = widget.session.passengerProfile?.walletBalance ?? 0.0;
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
              fallbackIcon: Icons.person_rounded,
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
                  Text(
                    _gamification != null
                        ? '${formatPhp(walletBalance)} · ${_gamification!.account.availablePoints} pts'
                        : 'Wallet ${formatPhp(walletBalance)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(
                      fontSize: 10.5,
                      color: BrandColors.primary,
                    ),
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
            key: _tourSosKey,
            tooltip: 'SOS / Support',
            padding: EdgeInsets.zero,
            constraints: actionConstraints,
            visualDensity: VisualDensity.compact,
            onPressed: () => _openSupportDialog(bookingId: _activeBooking?.id),
            icon: Icon(
              Icons.sos_rounded,
              color: BrandColors.rose,
              size: compactBar ? 20 : 22,
            ),
          ),
          Badge(
            isLabelVisible: unreadCount > 0,
            label: Text('$unreadCount'),
            child: IconButton(
              tooltip: 'Notifications',
              padding: EdgeInsets.zero,
              constraints: actionConstraints,
              visualDensity: VisualDensity.compact,
              onPressed: _openNotificationsSheet,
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
              child: _buildCurrentTab(walletBalance),
            ),
          ),
        ),
      ),
      bottomNavigationBar: ModernFloatingNavBar(
        key: _tourBottomNavKey,
        selectedIndex: _tabIndex,
        onSelected: (i) {
          setState(() => _tabIndex = i);
          if (i == 3) _refreshAll();
        },
        items: const [
          FloatingNavItem(icon: LucideIcons.mapPin, label: 'Ride'),
          FloatingNavItem(icon: LucideIcons.route, label: 'Trips'),
          FloatingNavItem(icon: LucideIcons.trophy, label: 'Rewards'),
          FloatingNavItem(icon: LucideIcons.wallet, label: 'Wallet'),
          FloatingNavItem(icon: LucideIcons.user, label: 'Profile'),
        ],
      ),
    );
  }

  Widget _buildCurrentTab(double walletBalance) {
    switch (_tabIndex) {
      case 0:
        return _buildHomeTab();
      case 1:
        return _buildTripsTab();
      case 2:
        return _buildRewardsTab();
      case 3:
        return _buildWalletTab(walletBalance);
      case 4:
        return _buildProfileTab();
      default:
        return _buildHomeTab();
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
        role: 'passenger',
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
        TierProgressCard(
          dashboard: dash,
          onCopyReferral: () => _snack('Referral code copied! Share it with friends.'),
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
              _snack('Redeemed "${v.title}"! Code: ${res.redemption.code}');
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
              _snack('Voucher ${r.code} applied!');
              await _refreshAll();
            } catch (e) {
              _snack(e.toString(), isError: true);
            }
          },
        ),
        const SizedBox(height: 14),
        AchievementBadgeGrid(
          unlocked: dash.achievements,
          allDefs: dash.allAchievementDefs,
        ),
        const SizedBox(height: 14),
        MonthlyLeaderboardView(
          role: 'passenger',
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

  void _handleCartoonAdAction(String actionKey) {
    if (actionKey == 'pasugo') {
      setState(() => _serviceMode = 'pasugo');
      return;
    }
    if (actionKey == 'rewards') {
      setState(() => _tabIndex = 2);
      return;
    }
    final targetSlug = actionKey.startsWith('ride_')
        ? actionKey.substring('ride_'.length)
        : 'motorcycle';
    final activeCategories =
        widget.config.categories.where((c) => c.active).toList();
    final match = activeCategories.where((c) => c.slug == targetSlug).firstOrNull ??
        activeCategories.firstOrNull;
    if (match != null) {
      setState(() {
        _serviceMode = 'ride';
        _bookingStep = 'form';
        _selectedCategoryId = match.id;
      });
      _loadRecommendedDrivers();
      _snack('Selected ${match.name} — ready to book in Tagoloan!');
    }
  }

  Widget _buildHomeTab() {
    final active = _activeBooking;
    final pickup = active?.pickup ?? _pickup;
    final dest = active?.destination ?? _destination;
    final distKm =
        active?.distanceKm ??
        haversineDistanceKm(
          lat1: pickup.lat,
          lng1: pickup.lng,
          lat2: dest.lat,
          lng2: dest.lng,
        );
    final estMin =
        active?.estimatedMinutes ??
        estimateTravelMinutes(distKm, _selectedCategory.slug);
    final estimate = calculateFareBreakdown(
      distanceKm: distKm,
      durationMinutes: estMin,
      baseFareMultiplier: _selectedCategory.baseFareMultiplier,
      perKmMultiplier: _selectedCategory.perKmMultiplier,
      fareRule: widget.config.fareRule,
      rideMode: _rideMode,
    );

    final mapRiders = <MapMarkerRider>[
      if (active?.rider != null)
        MapMarkerRider(
          id: active!.rider!.id,
          label: active.rider!.fullName,
          mapX: active.rider!.currentLocation.mapX,
          mapY: active.rider!.currentLocation.mapY,
          lat: active.rider!.currentLocation.lat,
          lng: active.rider!.currentLocation.lng,
          isOnline: true,
          isAssigned: true,
          vehicleSlug: active.category?.slug,
        )
      else
        for (final d in _nearbyDrivers)
          MapMarkerRider(
            id: d.riderId,
            label: d.fullName,
            mapX: d.currentLocation.mapX,
            mapY: d.currentLocation.mapY,
            lat: d.currentLocation.lat,
            lng: d.currentLocation.lng,
            isOnline: true,
            vehicleSlug: d.category.slug,
          ),
    ];

    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        // All-Time Live Tagoloan Weather & Rain/Sunny/Midnight Advisory
        KeyedSubtree(
          key: _tourWeatherKey,
          child: WeatherLiveBanner(
            api: widget.api,
            wsEvents: widget.wsEvents,
            role: 'passenger',
          ),
        ),
        // Tactile 3-Service Platform Dock: Rush Board (Primary Customer-Choice) | Pa-Ride | Pa-Sugo
        Padding(
          key: _tourServicesKey,
          padding: const EdgeInsets.only(bottom: 12),
          child: MobileServiceQuickTiles(
            selectedValue: _serviceMode,
            onSelected: (v) => setState(() => _serviceMode = v),
            options: const [
              MobileServiceOption(
                value: 'rush',
                label: 'Rush Board',
                subtitle: 'Choose rider',
                icon: LucideIcons.sparkles,
                accent: BrandColors.primary,
                badge: 'RUSH',
              ),
              MobileServiceOption(
                value: 'ride',
                label: 'Pa-Ride',
                subtitle: 'Map booking',
                icon: LucideIcons.bike,
                accent: BrandColors.sky,
                badge: 'MAP',
              ),
              MobileServiceOption(
                value: 'pasugo',
                label: 'Pa-Sugo',
                subtitle: 'Buy & deliver',
                icon: LucideIcons.shoppingBag,
                accent: BrandColors.emerald,
              ),
            ],
          ),
        ),
        if (active == null && _serviceMode == 'ride') ...[
          MobileQuickStatStrip(
            stats: [
              (
                label: 'Wallet',
                value: formatPhp(
                  widget.session.passengerProfile?.walletBalance ?? 0,
                ),
                icon: LucideIcons.wallet,
                accent: BrandColors.emerald,
              ),
              (
                label: 'Points',
                value: '${_gamification?.account.availablePoints ?? 0} pts',
                icon: LucideIcons.sparkles,
                accent: BrandColors.primary,
              ),
              (
                label: 'Tier',
                value: (_gamification?.account.currentTierSlug ?? 'bronze')
                    .toUpperCase(),
                icon: LucideIcons.trophy,
                accent: BrandColors.amber,
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_serviceMode == 'rush')
          KeyedSubtree(
            key: _tourRushBoardKey,
            child: RushCustomerBoard(
              api: widget.api,
              wsEvents: widget.wsEvents,
              session: widget.session,
              onSnack: _snack,
            ),
          )
        else if (_serviceMode == 'pasugo')
          KeyedSubtree(
            key: _tourPasugoKey,
            child: PasugoPassengerPanel(
              api: widget.api,
              wsEvents: widget.wsEvents,
              session: widget.session,
              locations: widget.config.locations,
              onSnack: _snack,
            ),
          )
        else if (_serviceMode == 'deliver')
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: BrandColors.violet.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.local_shipping_rounded,
                        color: BrandColors.violet,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pa-Deliver · Parcel & Document Send',
                            style: AppTheme.displayStyle(fontSize: 16),
                          ),
                          const Text(
                            'Need a rider to buy & deliver items right now? Use Pa-Sugo or book an express Pa-Ride courier.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const RunningMotorsParadeStrip(
                  label: 'TAGOLOAN COURIER FLEET · WAVE RSX · XRM 125 · BARAKO II',
                  height: 60,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => setState(() => _serviceMode = 'pasugo'),
                      icon: const Icon(Icons.shopping_bag_rounded, size: 17),
                      label: const Text('Open Pa-Sugo (Buy & Deliver)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _serviceMode = 'ride'),
                      icon: const Icon(Icons.two_wheeler_rounded, size: 17),
                      label: const Text('Back to Pa-Ride'),
                    ),
                  ],
                ),
              ],
            ),
          )
        else ...[
        if (active == null) ...[
          CartoonAdBannerCarousel(
            onActionTap: _handleCartoonAdAction,
          ).animate().fadeIn(duration: 340.ms),
          const SizedBox(height: 14),
        ] else if (active.status == 'searching') ...[
          const ModernShadCallout(
            title: 'Scanning Nearby Tagoloan Riders',
            badgeText: 'LIVE RADAR',
            description:
                'Notifying the closest available Motorela, Bao-Bao, and motorcycle riders right now.',
            icon: LucideIcons.radar,
            trailing: ModernLottieBadge(
              assetPath: 'assets/animations/radar_pulse.json',
              size: 40,
            ),
          ),
          const SizedBox(height: 10),
          const RunningMotorsParadeStrip(
            label: 'MATCHING NEARBY TAGOLOAN RIDERS · MOTORELA · BAO-BAO · XRM',
            height: 64,
          ),
          const SizedBox(height: 12),
        ],
        InteractiveTagoloanMap(
          key: _tourMapKey,
          pickup: pickup,
          destination: dest,
          riders: mapRiders,
          presets: widget.config.locations,
          routeDistanceKm: distKm,
          routeEtaMin: estMin,
          trackingStatus: active?.status ?? 'preview',
          assignedRiderLabel: active?.rider?.fullName,
          liveTrailPoints: _liveTrail,
          liveTransaction: active != null && _liveTx?.bookingId == active.id
              ? _liveTx
              : null,
          height: AppResponsive.adaptiveMapHeight(context),
          onLocateMe: active != null
              ? null
              : () async {
                  final gps = await MobileDeviceService.instance
                      .getCurrentGpsPoint();
                  if (!mounted) return;
                  if (gps == null) {
                    _snack(
                      'Enable Location permission in Profile to share your live GPS.',
                      isError: true,
                    );
                    return;
                  }
                  setState(() => _pickup = gps);
                  _snack('Pinned your live GPS location as Pickup!');
                  await _loadRecommendedDrivers();
                },
          onSelectLocation: active != null
              ? null
              : (loc) {
                  setState(() {
                    if (_selectingFor == 'pickup') {
                      _pickup = loc;
                    } else {
                      _destination = loc;
                    }
                  });
                  _snack(
                    'Set ${_selectingFor == 'pickup' ? 'Pickup' : 'Drop-off'}: ${loc.name}',
                  );
                },
        ).animate().fadeIn(duration: 340.ms),
        const SizedBox(height: 16),
        PageTransitionSwitcher(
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
            key: ValueKey(_bookingStep),
            child: (_bookingStep == 'active' && active != null)
                ? _buildActiveTripCard(active)
                : _bookingStep == 'drivers'
                ? _buildDriversSelectionCard()
                : _buildBookingFormCard(distKm, estMin, estimate),
          ),
        ),
        const SizedBox(height: 16),
        CustomerServicePromptCard(
          api: widget.api,
          role: 'passenger',
          compact: true,
        ),
        ],
      ],
    );
  }

  Widget _buildBookingFormCard(
    double distKm,
    int estMin,
    FareBreakdown estimate,
  ) {
    final saved = widget.session.passengerProfile?.savedLocations ?? const [];
    final activeCategories = widget.config.categories
        .where((c) => c.active)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Interactive animated car/motorcycle showcase synced to selected ride category!
        VehicleMotionStage(
          selectedSlug: _selectedCategory.slug,
          autoCycle: false,
          height: AppResponsive.adaptiveShowcaseHeight(
            context,
            minHeight: 150,
            maxHeight: 184,
          ),
          compact: true,
          onSelectSlug: (slug) {
            final match = activeCategories
                .where((c) => c.slug == slug)
                .firstOrNull;
            if (match != null) {
              setState(() => _selectedCategoryId = match.id);
            }
          },
        ),
        const SizedBox(height: 14),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    'Plan Your Ride',
                    style: AppTheme.displayStyle(fontSize: 18),
                  ),
                  ActionChip(
                    avatar: Icon(
                      _selectingFor == 'pickup'
                          ? Icons.my_location_rounded
                          : Icons.flag_rounded,
                      size: 15,
                      color: BrandColors.primary,
                    ),
                    label: Text(
                      _selectingFor == 'pickup'
                          ? 'Map Tap: Pickup'
                          : 'Map Tap: Drop-off',
                    ),
                    onPressed: () => setState(() {
                      _selectingFor = _selectingFor == 'pickup'
                          ? 'destination'
                          : 'pickup';
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _pickup.name,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Pickup Hub',
                  prefixIcon: Icon(
                    Icons.my_location_rounded,
                    color: BrandColors.primary,
                  ),
                ),
                items: widget.config.locations
                    .map(
                      (l) => DropdownMenuItem(
                        value: l.name,
                        child: Text(l.name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (name) {
                  final found = widget.config.locations
                      .where((l) => l.name == name)
                      .firstOrNull;
                  if (found != null) {
                    setState(() => _pickup = found);
                    _loadRecommendedDrivers();
                  }
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _destination.name,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Destination Hub',
                  prefixIcon: Icon(
                    Icons.location_on_rounded,
                    color: BrandColors.emerald,
                  ),
                ),
                items: widget.config.locations
                    .map(
                      (l) => DropdownMenuItem(
                        value: l.name,
                        child: Text(l.name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (name) {
                  final found = widget.config.locations
                      .where((l) => l.name == name)
                      .firstOrNull;
                  if (found != null) {
                    setState(() => _destination = found);
                    _loadRecommendedDrivers();
                  }
                },
              ),
              if (saved.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: saved
                      .map(
                        (s) => ActionChip(
                          avatar: const Icon(Icons.bookmark_rounded, size: 15),
                          label: Text('${s.label}: ${s.name}'),
                          onPressed: () => setState(() => _destination = s),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Select Vehicle Class',
                style: AppTheme.displayStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 124,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: activeCategories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, idx) {
                    final cat = activeCategories[idx];
                    final selected = cat.id == _selectedCategoryId;
                    final catFare = calculateFareBreakdown(
                      distanceKm: distKm,
                      durationMinutes: estimateTravelMinutes(distKm, cat.slug),
                      baseFareMultiplier: cat.baseFareMultiplier,
                      perKmMultiplier: cat.perKmMultiplier,
                      fareRule: widget.config.fareRule,
                      rideMode: _rideMode,
                    );
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedCategoryId = cat.id;
                          if (_passengerCount > cat.maxPassengers) {
                            _passengerCount = cat.maxPassengers;
                          }
                        });
                        _loadRecommendedDrivers();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        width: 164,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          gradient: selected
                              ? LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    BrandColors.primary.withValues(alpha: 0.16),
                                    BrandColors.sky.withValues(alpha: 0.08),
                                  ],
                                )
                              : null,
                          border: Border.all(
                            color: selected
                                ? BrandColors.primary
                                : Theme.of(context).dividerColor,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AnimatedScale(
                                  scale: selected ? 1.08 : 1.0,
                                  duration: const Duration(milliseconds: 260),
                                  child: BrandImage(
                                    url: cat.defaultImageUrl,
                                    width: 44,
                                    height: 30,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      formatPhp(catFare.totalFare),
                                      maxLines: 1,
                                      style: AppTheme.monoStyle(
                                        fontSize: 13.5,
                                        color: BrandColors.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              cat.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                            Text(
                              'Up to ${cat.maxPassengers} pax',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, c) {
                  final seg = SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'single', label: Text('Single')),
                      ButtonSegment(
                        value: 'group',
                        label: Text('Group -12%'),
                      ),
                    ],
                    selected: {_rideMode},
                    onSelectionChanged: (v) {
                      setState(() => _rideMode = v.first);
                      _loadRecommendedDrivers();
                    },
                  );
                  final payDrop = DropdownButton<String>(
                    value: _paymentMethod,
                    items: const [
                      DropdownMenuItem(
                        value: 'ewallet',
                        child: Text('E-Wallet'),
                      ),
                      DropdownMenuItem(value: 'cash', child: Text('Cash')),
                      DropdownMenuItem(value: 'gateway', child: Text('Online')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _paymentMethod = v);
                    },
                  );
                  if (c.maxWidth >= 340) {
                    return Row(
                      children: [
                        Expanded(child: seg),
                        const SizedBox(width: 10),
                        payDrop,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      seg,
                      const SizedBox(height: 8),
                      Align(alignment: Alignment.centerRight, child: payDrop),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              // Booking Time Selector (Immediate or Scheduled)
              Text(
                'Booking Time',
                style: AppTheme.displayStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.bolt_rounded, size: 15),
                    label: const Text('Book Now'),
                    selected: _scheduledTime == null,
                    onSelected: (_) => setState(() => _scheduledTime = null),
                  ),
                  ChoiceChip(
                    label: const Text('+15 min'),
                    selected: false,
                    onSelected: (_) => setState(
                      () => _scheduledTime = DateTime.now().add(
                        const Duration(minutes: 15),
                      ),
                    ),
                  ),
                  ChoiceChip(
                    label: const Text('+30 min'),
                    selected: false,
                    onSelected: (_) => setState(
                      () => _scheduledTime = DateTime.now().add(
                        const Duration(minutes: 30),
                      ),
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.schedule_rounded, size: 15),
                    label: Text(
                      _scheduledTime == null
                          ? 'Pick Date & Time'
                          : _formatScheduleLabel(_scheduledTime),
                    ),
                    onPressed: _pickCustomScheduleTime,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      BrandColors.primary.withValues(alpha: 0.1),
                      BrandColors.sky.withValues(alpha: 0.06),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: BrandColors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Estimated Fare',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${distKm.toStringAsFixed(1)} km · ~$estMin min · ${_formatScheduleLabel(_scheduledTime)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: estimate.totalFare),
                      duration: const Duration(milliseconds: 350),
                      builder: (_, val, _) => Text(
                        formatPhp(val),
                        style: AppTheme.monoStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: BrandColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, c) {
                  final primaryBtn = FilledButton.icon(
                    onPressed: _loading ? null : () => _createBooking(null),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text(
                      'Book Any Available Rider',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  final allBtn = OutlinedButton.icon(
                    onPressed: _loading ? null : _searchDrivers,
                    icon: const Icon(Icons.radar_rounded, size: 18),
                    label: const Text('All Riders'),
                  );
                  if (c.maxWidth >= 360) {
                    return Row(
                      children: [
                        Expanded(child: primaryBtn),
                        const SizedBox(width: 8),
                        allBtn,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [primaryBtn, const SizedBox(height: 8), allBtn],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Auto-Recommended Nearest Riders (or Automatic Available Riders Fallback)
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    _driversFallbackUsed
                        ? Icons.two_wheeler_rounded
                        : Icons.near_me_rounded,
                    color: _driversFallbackUsed
                        ? BrandColors.amber
                        : BrandColors.emerald,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _driversFallbackUsed
                              ? 'Available Riders Across Tagoloan'
                              : 'Recommended Nearest Riders',
                          style: AppTheme.displayStyle(fontSize: 16),
                        ),
                        Text(
                          _driversFallbackUsed
                              ? 'No riders right next door in this class — showing all online available riders'
                              : 'Automatically matched by closest pickup distance & ETA',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh Riders',
                    onPressed: _loadingDrivers
                        ? null
                        : () => _loadRecommendedDrivers(showErrors: true),
                    icon: _loadingDrivers
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_nearbyDrivers.isEmpty && !_loadingDrivers)
                Text(
                  'No online riders detected right now. Tap "Book Any Available Rider" to notify riders as soon as they go online.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final d in _nearbyDrivers.take(5))
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: d.recommendedNearest
                            ? BrandColors.emerald.withValues(alpha: 0.45)
                            : Theme.of(context).dividerColor,
                      ),
                      color: d.recommendedNearest
                          ? BrandColors.emerald.withValues(alpha: 0.05)
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BrandImage(
                              url: d.avatarUrl,
                              width: 44,
                              height: 44,
                              borderRadius: BorderRadius.circular(13),
                              fallbackIcon: Icons.two_wheeler_rounded,
                            ),
                            const SizedBox(width: 10),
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
                                      Text(
                                        d.fullName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: (d.recommendedNearest
                                                  ? BrandColors.emerald
                                                  : BrandColors.primary)
                                              .withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          d.recommendedNearest
                                              ? 'NEAREST'
                                              : 'AVAILABLE',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: d.recommendedNearest
                                                ? BrandColors.emerald
                                                : BrandColors.primary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${d.vehicle.makeModel} (${d.vehicle.plateNumber}) · ★ ${d.rating.toStringAsFixed(2)}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${d.distanceToPickupKm.toStringAsFixed(1)} km away · ~${d.etaMinutes} min ETA',
                                    style: AppTheme.monoStyle(
                                      fontSize: 11,
                                      color: BrandColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatPhp(d.estimatedFare),
                              style: AppTheme.monoStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: BrandColors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(40),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          onPressed: _loading ? null : () => _createBooking(d),
                          icon: const Icon(Icons.send_rounded, size: 15),
                          label: const Text('Request This Rider'),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDriversSelectionCard() {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _bookingStep = 'form'),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Expanded(
                child: Text(
                  'Available Drivers',
                  style: AppTheme.displayStyle(fontSize: 18),
                ),
              ),
              StatusBadge(
                label: '${_nearbyDrivers.length} online',
                color: BrandColors.emerald,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_nearbyDrivers.isEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No riders are currently online in this class. Dispatch a general ride request to notify the next available driver.',
              ),
            ),
            FilledButton(
              onPressed: _loading ? null : () => _createBooking(null),
              child: const Text('Dispatch General Request'),
            ),
          ] else
            for (int i = 0; i < _nearbyDrivers.length; i++)
              _driverCard(_nearbyDrivers[i], i),
        ],
      ),
    );
  }

  Widget _driverCard(NearbyDriverOption d, int index) {
    return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BrandImage(
                    url: d.avatarUrl,
                    width: 46,
                    height: 46,
                    borderRadius: BorderRadius.circular(14),
                    fallbackIcon: Icons.person_rounded,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.fullName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${d.vehicle.makeModel} · ${d.vehicle.plateNumber}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          '★ ${d.rating.toStringAsFixed(2)} · ETA ${d.etaMinutes} min · ${d.distanceToPickupKm} km',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatPhp(d.estimatedFare),
                    style: AppTheme.monoStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: BrandColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(40),
                ),
                onPressed: _loading ? null : () => _createBooking(d),
                icon: const Icon(Icons.two_wheeler_rounded, size: 16),
                label: const Text('Book Rider'),
              ),
            ],
          ),
        )
        .animate(delay: Duration(milliseconds: 55 * index))
        .fadeIn(duration: 280.ms)
        .slideX(begin: 0.08, end: 0);
  }

  Widget _buildActiveTripCard(EnrichedBooking b) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Live Trip',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(fontSize: 17.5),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: b.status),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${b.pickup.name} → ${b.destination.name}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 4),
          Text(
            'Fare ${formatPhp(b.finalFare)} · ${b.paymentMethod.toUpperCase()} (${b.paymentStatus})',
            style: AppTheme.monoStyle(fontSize: 12),
          ),
          if (b.rider != null) ...[
            const Divider(height: 22),
            Row(
              children: [
                BrandImage(
                  url: b.rider!.avatarUrl,
                  width: 46,
                  height: 46,
                  borderRadius: BorderRadius.circular(14),
                  fallbackIcon: Icons.person_rounded,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.rider!.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${b.rider!.vehicle?.makeModel ?? 'Assigned Vehicle'} · ${b.rider!.vehicle?.plateNumber ?? ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        '★ ${b.rider!.rating.toStringAsFixed(2)} · Smooth Score ${b.rider!.smoothRideScore}%',
                        style: const TextStyle(fontSize: 11.5),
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
              onPressed: () => openContextMessenger(
                context,
                api: widget.api,
                wsEvents: widget.wsEvents,
                session: widget.session,
                contextType: 'ride',
                contextId: b.id,
                onSnack: _snack,
              ),
              icon: const Icon(Icons.chat_rounded, size: 16),
              label: const Text('Chat with Rider'),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (b.paymentStatus != 'paid') ...[
                FilledButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _payBooking(b, 'ewallet'),
                  icon: const Icon(Icons.account_balance_wallet_rounded, size: 17),
                  label: const Text('Pay E-Wallet'),
                ),
                OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () => _payBooking(b, 'gateway'),
                  icon: const Icon(Icons.credit_card_rounded, size: 17),
                  label: const Text('Pay Online'),
                ),
              ],
              if (b.status != 'started')
                OutlinedButton.icon(
                  onPressed: _loading ? null : () => _openCancelDialog(b),
                  icon: const Icon(Icons.cancel_outlined, size: 17),
                  label: const Text('Cancel'),
                ),
              OutlinedButton.icon(
                onPressed: () =>
                    _openSupportDialog(bookingId: b.id, initialCategory: 'sos'),
                icon: const Icon(Icons.sos_rounded, color: BrandColors.rose, size: 17),
                label: const Text('SOS'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTripsTab() {
    if (_bookings.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
        children: const [
          GlassCard(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No rides booked yet.'),
              ),
            ),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      itemCount: _bookings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final b = _bookings[i];
        return MobileTransactionCard(
              icon: LucideIcons.bike,
              accent: BrandColors.primary,
              title: b.category?.name ?? 'Tagoloan Ride',
              statusLabel: b.status,
              routeOrDetail: '${b.pickup.name} → ${b.destination.name}',
              metaLine:
                  '${b.distanceKm.toStringAsFixed(1)} km · ${b.paymentMethod.toUpperCase()} (${b.paymentStatus})',
              amountLabel: formatPhp(b.finalFare),
              amountSublabel: 'Total Fare',
              onTap: () => _showReceiptDialog(b),
              actions: [
                OutlinedButton.icon(
                  onPressed: () => _showReceiptDialog(b),
                  icon: const Icon(LucideIcons.receiptText, size: 15),
                  label: const Text('Receipt'),
                ),
                if (b.status == 'completed' && b.passengerRating == null)
                  FilledButton.icon(
                    onPressed: () => _openRateDialog(b),
                    icon: const Icon(LucideIcons.star, size: 15),
                    label: const Text('Rate Rider'),
                  ),
                if (b.passengerRating != null)
                  Chip(
                    avatar: const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: BrandColors.amber,
                    ),
                    label: Text('${b.passengerRating!.stars}/5 Rated'),
                  ),
              ],
            )
            .animate(delay: Duration(milliseconds: 45 * i))
            .fadeIn(duration: 260.ms)
            .slideY(begin: 0.08, end: 0);
      },
    );
  }

  Widget _buildWalletTab(double balance) {
    final gcashTopups = _payments
        .where((p) => p.type == 'wallet_topup')
        .toList();
    final pendingTopups = gcashTopups
        .where(
          (p) =>
              p.status == 'pending_verification' ||
              p.status == 'pending_gateway',
        )
        .toList();
    final pendingSum = pendingTopups.fold<double>(0, (s, p) => s + p.amount);
    final merchant = widget.config.settings.gcashMerchant;
    const gcashBlue = Color(0xFF007DFE);

    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        // 1. Centered, full-width Tagoloan E-Wallet Hero Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: BrandColors.heroGradient,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: BrandColors.primary.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: BrandColors.sky,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tagoloan E-Wallet',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: BrandColors.emerald.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: BrandColors.emerald.withValues(alpha: 0.5),
                      ),
                    ),
                    child: const Text(
                      'VERIFIED FUNDS',
                      style: TextStyle(
                        color: Color(0xFF6EE7B7),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatPhp(balance),
                    style: AppTheme.monoStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (pendingSum > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: BrandColors.amber.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: BrandColors.amber.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    'Pending GCash Verification: ${formatPhp(pendingSum)} (${pendingTopups.length} request${pendingTopups.length == 1 ? '' : 's'}) · Updates automatically when confirmed',
                    style: const TextStyle(
                      color: Color(0xFFFDE68A),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final amt in const [50.0, 100.0, 250.0, 500.0])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            minimumSize: const Size(0, 40),
                          ),
                          onPressed: _loading ? null : () => _topupWallet(amt),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('+₱${amt.toInt()}'),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: gcashBlue,
                  foregroundColor: Colors.white,
                ),
                onPressed: _loading ? null : () => _topupWallet(100),
                icon: const Icon(LucideIcons.qrCode, size: 18),
                label: const Text(
                  'Top Up via GCash (Real Transfer)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 320.ms).slideY(begin: 0.06, end: 0),
        const SizedBox(height: 16),

        // 2. Official GCash Receiving Details Card (full-width & aligned)
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: gcashBlue.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      LucideIcons.smartphone,
                      color: gcashBlue,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Official GCash Top-Up Account',
                          style: AppTheme.displayStyle(fontSize: 14.5),
                        ),
                        Text(
                          '0% fee · Real-time verified wallet credit',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (merchant != null && merchant.isConfigured) ...[
                if (merchant.qrImageUrl.trim().isNotEmpty) ...[
                  Center(
                    child: GestureDetector(
                      onTap: () => showImageInspectionDialog(
                        context,
                        title: 'Official Tagoloan Rides GCash QR',
                        subtitle:
                            '${merchant.accountName} · ${merchant.mobileNumber}',
                        imageUrl: merchant.qrImageUrl,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: BrandImage(
                          url: merchant.qrImageUrl,
                          width: 160,
                          height: 160,
                          borderRadius: BorderRadius.circular(14),
                          fallbackIcon: Icons.qr_code_2_rounded,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            merchant.accountName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          if (merchant.mobileNumber.isNotEmpty)
                            Text(
                              merchant.mobileNumber,
                              style: AppTheme.monoStyle(
                                fontSize: 13,
                                color: gcashBlue,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (merchant.mobileNumber.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: merchant.mobileNumber),
                          );
                          _snack(
                            'Copied GCash number ${merchant.mobileNumber}',
                          );
                        },
                        icon: const Icon(LucideIcons.copy, size: 15),
                        label: const Text('Copy #'),
                      ),
                  ],
                ),
              ] else
                Text(
                  'Send real GCash funds to the official Tagoloan Rides GCash account, then upload your GCash receipt screenshot — the system scans and credits verified transfers automatically in real time.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),

        // 3. GCash Top-Up Verification Requests Status List
        if (gcashTopups.isNotEmpty) ...[
          const SizedBox(height: 18),
          const ModernSectionHeader(
            title: 'GCash Top-Up Verifications',
            subtitle:
                'Automatically scanned in real time — balance updates instantly when verified',
          ),
          const SizedBox(height: 8),
          for (final p in gcashTopups.take(10))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (p.proofImageUrl != null &&
                            p.proofImageUrl!.isNotEmpty) ...[
                          GestureDetector(
                            onTap: () => showImageInspectionDialog(
                              context,
                              title: 'GCash Receipt (${p.receiptNumber})',
                              subtitle:
                                  'Ref #${p.gcashReferenceNumber ?? 'N/A'} · ${formatPhp(p.amount)}',
                              imageUrl: p.proofImageUrl!,
                            ),
                            child: BrandImage(
                              url: p.proofImageUrl!,
                              width: 44,
                              height: 44,
                              borderRadius: BorderRadius.circular(10),
                              fallbackIcon: Icons.receipt_long_rounded,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${formatPhp(p.amount)} · Ref #${p.gcashReferenceNumber ?? p.receiptNumber}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.2,
                                ),
                              ),
                              Text(
                                p.status == 'paid'
                                    ? 'Verified & credited to your wallet'
                                    : (p.status == 'rejected'
                                          ? (p.rejectionReason ??
                                                'Not confirmed')
                                          : 'Awaiting real-time GCash verification'),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(label: p.status),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],

        const SizedBox(height: 18),
        const ModernSectionHeader(
          title: 'Verified Ledger & Receipts',
          subtitle: 'Confirmed GCash top-ups, fares, and refunds',
        ),
        const SizedBox(height: 10),
        if (_transactions.isEmpty)
          const SizedBox(
            width: double.infinity,
            child: GlassCard(
              padding: EdgeInsets.all(16),
              child: Text(
                'No verified transactions recorded yet. Only real confirmed payments and verified GCash top-ups appear here.',
              ),
            ),
          )
        else
          for (int i = 0; i < _transactions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: MobileLedgerRow(
                isCredit: _transactions[i].direction == 'credit',
                title: _transactions[i].description,
                subtitle: _transactions[i].category
                    .replaceAll('_', ' ')
                    .toUpperCase(),
                timestamp: _transactions[i].createdAt.length >= 16
                    ? _transactions[i].createdAt
                          .substring(0, 16)
                          .replaceFirst('T', ' ')
                    : null,
                amountText:
                    '${_transactions[i].direction == 'credit' ? '+' : '-'}${formatPhp(_transactions[i].amount)}',
              ),
            ),
      ],
    );
  }

  Widget _buildProfileTab() {
    final profile = widget.session.passengerProfile;
    final saved = profile?.savedLocations ?? const [];
    final validIdUrl = profile?.validIdImageUrl ?? '';
    final validIdStatus = profile?.validIdStatus ?? 'none';

    return ListView(
      padding: EdgeInsets.all(AppResponsive.pagePadding(context)),
      children: [
        // 1. Account Overview & Clear Profile Picture (Optional)
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => showImageInspectionDialog(
                      context,
                      title: widget.session.user.fullName,
                      subtitle: 'Passenger Profile Picture',
                      imageUrl: widget.session.user.avatarUrl,
                    ),
                    child: Stack(
                      children: [
                        BrandImage(
                          url: widget.session.user.avatarUrl,
                          width: 62,
                          height: 62,
                          borderRadius: BorderRadius.circular(18),
                          fallbackIcon: Icons.person_rounded,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: BrandColors.primary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              widget.session.user.fullName,
                              style: AppTheme.displayStyle(fontSize: 16.5),
                            ),
                            StatusBadge(label: widget.session.user.status),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.session.user.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.2),
                        ),
                        Text(
                          widget.session.user.phone,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: _uploadingAvatar
                    ? null
                    : () async {
                        setState(() => _uploadingAvatar = true);
                        try {
                          final url = await pickAndUploadClearPhoto(
                            api: widget.api,
                            purpose: 'passenger_avatar',
                          );
                          if (url != null && url.isNotEmpty) {
                            final updated = await widget.api.updateProfile({
                              'avatarUrl': url,
                            });
                            widget.onSessionUpdate(updated);
                            _snack('Clear profile picture updated!');
                          }
                        } catch (e) {
                          _snack(e.toString(), isError: true);
                        } finally {
                          if (mounted) {
                            setState(() => _uploadingAvatar = false);
                          }
                        }
                      },
                icon: _uploadingAvatar
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_a_photo_rounded, size: 18),
                label: const Text('Upload Clear Profile Picture (Optional)'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Customize Passenger Account Details
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ModernSectionHeader(
                title: 'Customize Account',
                subtitle: 'Update your display name and mobile contact anytime',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _profileNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.badge_outlined, size: 18),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _profilePhoneCtrl,
                keyboardType: TextInputType.number,
                maxLength: 11,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(11),
                ],
                decoration: const InputDecoration(
                  labelText: 'Mobile Number (11 digits)',
                  counterText: '',
                  prefixIcon: Icon(Icons.phone_outlined, size: 18),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _savingProfile
                    ? null
                    : () async {
                        final phone = _profilePhoneCtrl.text.trim();
                        if (!RegExp(r'^\d{11}$').hasMatch(phone)) {
                          _snack(
                            'Mobile number must be exactly 11 digits (e.g. 09171234567).',
                            isError: true,
                          );
                          return;
                        }
                        setState(() => _savingProfile = true);
                        try {
                          final updated = await widget.api.updateProfile({
                            'fullName': _profileNameCtrl.text.trim(),
                            'phone': _profilePhoneCtrl.text.trim(),
                            if (_profileValidIdCtrl.text.trim().isNotEmpty)
                              'validIdNumber': _profileValidIdCtrl.text.trim(),
                          });
                          widget.onSessionUpdate(updated);
                          _snack('Account details saved!');
                        } catch (e) {
                          _snack(e.toString(), isError: true);
                        } finally {
                          if (mounted) setState(() => _savingProfile = false);
                        }
                      },
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text('Save Account Changes'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Optional Clear Valid Government ID
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Clear Valid Government ID',
                          style: AppTheme.displayStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Optional for passengers — helps verify your identity faster for safety & support.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge(
                    label: validIdStatus == 'none' ? 'OPTIONAL' : validIdStatus,
                    color: validIdStatus == 'verified'
                        ? BrandColors.emerald
                        : (validIdStatus == 'submitted'
                            ? BrandColors.primary
                            : Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _profileValidIdCtrl,
                decoration: const InputDecoration(
                  labelText: 'Valid ID Number (Optional)',
                  hintText: 'e.g. National ID, Passport, or Driver License #',
                  prefixIcon: Icon(Icons.credit_card_rounded, size: 18),
                ),
              ),
              if (validIdUrl.isNotEmpty) ...[
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => showImageInspectionDialog(
                    context,
                    title: 'Your Uploaded Valid ID',
                    subtitle: _profileValidIdCtrl.text.trim().isNotEmpty
                        ? 'ID #: ${_profileValidIdCtrl.text.trim()}'
                        : null,
                    imageUrl: validIdUrl,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: BrandImage(
                      url: validIdUrl,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      fallbackIcon: Icons.credit_card_rounded,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _uploadingValidId
                    ? null
                    : () async {
                        setState(() => _uploadingValidId = true);
                        try {
                          final url = await pickAndUploadClearPhoto(
                            api: widget.api,
                            purpose: 'passenger_valid_id',
                          );
                          if (url != null && url.isNotEmpty) {
                            final updated = await widget.api.updateProfile({
                              'validIdImageUrl': url,
                              if (_profileValidIdCtrl.text.trim().isNotEmpty)
                                'validIdNumber':
                                    _profileValidIdCtrl.text.trim(),
                            });
                            widget.onSessionUpdate(updated);
                            _snack('Clear Valid ID uploaded!');
                          }
                        } catch (e) {
                          _snack(e.toString(), isError: true);
                        } finally {
                          if (mounted) {
                            setState(() => _uploadingValidId = false);
                          }
                        }
                      },
                icon: _uploadingValidId
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_rounded, size: 18),
                label: Text(
                  validIdUrl.isEmpty
                      ? 'Upload Clear Valid ID (Optional)'
                      : 'Replace Valid ID Photo',
                ),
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
              Text('Saved Places', style: AppTheme.displayStyle(fontSize: 16)),
              const SizedBox(height: 8),
              for (final loc in saved)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.bookmark_rounded,
                    color: BrandColors.primary,
                  ),
                  title: Text('${loc.label} · ${loc.name}'),
                  subtitle: Text(loc.district),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      final next = saved
                          .where((s) => s.id != loc.id)
                          .map((s) => s.toJson())
                          .toList();
                      final updated = await widget.api.updateProfile({
                        'savedLocations': next,
                      });
                      widget.onSessionUpdate(updated);
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Safety & Support',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.displayStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () =>
                        _openSupportDialog(initialCategory: 'general'),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New Ticket'),
                  ),
                ],
              ),
              if (_tickets.isEmpty)
                const Text('No support tickets filed.')
              else
                for (final t in _tickets)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(t.subject),
                    subtitle: Text(t.description, maxLines: 2),
                    trailing: StatusBadge(label: t.status),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        CustomerServicePromptCard(
          api: widget.api,
          role: 'passenger',
        ),
        const SizedBox(height: 14),
        AppWalkthroughReplayCard(
          role: 'passenger',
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

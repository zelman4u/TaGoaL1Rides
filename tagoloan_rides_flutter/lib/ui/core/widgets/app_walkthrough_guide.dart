import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/models/onboarding_models.dart';
import '../../../data/services/api_client.dart';
import '../theme/app_theme.dart';
import 'modern_ux_kit.dart';

/// Persists per-account walkthrough completion so every newly created Passenger
/// or Rider account automatically gets the full guided app introduction once,
/// and can replay it anytime from the top bar or Profile tab.
class AppWalkthroughStorage {
  static const String _prefix = 'tagoloan_walkthrough_v1_';
  static final Set<String> _pendingNewUserIds = <String>{};

  static String _key(String userId, String role) => '$_prefix${role}_$userId';

  /// Marks a userId as freshly registered so the walkthrough always triggers
  /// immediately after signup / OTP verification.
  static void markNewlyRegistered(String userId) {
    if (userId.isNotEmpty) {
      _pendingNewUserIds.add(userId);
    }
  }

  static Future<bool> hasCompleted(String userId, String role) async {
    if (userId.isEmpty) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key(userId, role)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markCompleted(String userId, String role) async {
    _pendingNewUserIds.remove(userId);
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(userId, role), true);
    } catch (_) {
      // Ignore storage failures in isolated test environments.
    }
  }

  /// Determines whether the new-account guided walkthrough should auto-open.
  /// Triggers for:
  /// 1. Any account that just finished registration in this session, OR
  /// 2. Any new account (created recently or with zero completed trips) that
  ///    has not yet completed the walkthrough on this device.
  static Future<bool> shouldAutoTrigger({
    required String userId,
    required String role,
    required String createdAtIso,
    bool hasExistingActivity = false,
  }) async {
    if (userId.isEmpty || (role != 'passenger' && role != 'rider')) {
      return false;
    }
    if (_pendingNewUserIds.contains(userId)) {
      return true;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool(_key(userId, role)) ?? false;
      if (seen) return false;

      if (!hasExistingActivity) return true;

      final created = DateTime.tryParse(createdAtIso);
      if (created != null &&
          DateTime.now().toUtc().difference(created.toUtc()).inDays <= 7) {
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }
}

class _WalkthroughSlide {
  const _WalkthroughSlide({
    required this.stepTag,
    required this.title,
    required this.description,
    required this.whereToGo,
    required this.targetTabIndex,
    required this.icon,
    required this.accent,
    required this.howToSteps,
    this.heroAsset,
    this.isFinal = false,
  });

  final String stepTag;
  final String title;
  final String description;
  final String whereToGo;
  final int targetTabIndex;
  final IconData icon;
  final Color accent;
  final List<String> howToSteps;
  final String? heroAsset;
  final bool isFinal;
}

/// Launches the interactive, swipeable full-app walkthrough modal tailored to
/// either `passenger` or `rider` accounts.
///
/// Returns the target tab index the user wants to jump to (if any) when they
/// finish or tap a quick-jump CTA, or `null` if they simply dismissed it.
Future<int?> showAppWalkthroughModal(
  BuildContext context, {
  required String role,
  required String userName,
  required String userId,
  bool isRiderPendingVerification = false,
}) async {
  final firstName = userName.trim().isEmpty
      ? (role == 'rider' ? 'Rider' : 'Ka-Tagoloan')
      : userName.trim().split(RegExp(r'\s+')).first;

  final slides = role == 'rider'
      ? _buildRiderSlides(
          firstName: firstName,
          pendingVerification: isRiderPendingVerification,
        )
      : _buildPassengerSlides(firstName: firstName);

  final targetTab = await showGeneralDialog<int>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tagoloan Ride Walkthrough',
    barrierColor: Colors.black.withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (dialogCtx, _, _) => _AppWalkthroughDialog(
      role: role,
      slides: slides,
      isRiderPendingVerification: isRiderPendingVerification,
    ),
    transitionBuilder: (ctx, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.05),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );

  await AppWalkthroughStorage.markCompleted(userId, role);
  return targetTab;
}

List<_WalkthroughSlide> _buildPassengerSlides({required String firstName}) {
  return [
    _WalkthroughSlide(
      stepTag: 'START HERE · WELCOME',
      title: 'Welcome to Tagoloan Ride, $firstName!',
      description:
          'Your all-in-one Tagoloan super-app for local Motorcycle, Motorela & Bao-Bao rides, Buy & Deliver errands (Pa-Sugo), and parcel delivery.',
      whereToGo: 'Home Tab (Ride)',
      targetTabIndex: 0,
      icon: LucideIcons.sparkles,
      accent: BrandColors.primary,
      heroAsset: 'assets/images/cartoon_fleet/tagoloan_promo.jpg',
      howToSteps: const [
        'Use the floating bottom bar to switch between Ride, Trips, Rewards, Wallet, and Profile.',
        'Check the live Tagoloan Weather Banner at the top before heading out.',
        'Pick Pa-Ride, Pa-Sugo, or Pa-Deliver right from the Home quick tiles.',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 2 · BOOK A RIDE',
      title: 'Book Nearest Riders in Seconds',
      description:
          'Pin your Pickup and Drop-off points anywhere in Tagoloan. The system automatically recommends the nearest available riders for you.',
      whereToGo: 'Ride Tab → Pa-Ride',
      targetTabIndex: 0,
      icon: LucideIcons.mapPin,
      accent: BrandColors.sky,
      heroAsset: 'assets/images/cartoon_fleet/motorela_blue.jpg',
      howToSteps: [
        'Choose your vehicle type (Motorcycle, Motorela, Bao-Bao, or Car).',
        'Set Pickup & Drop-off on the map, then choose Book Now or Schedule Later.',
        'Select a preferred nearest rider (or broadcast to all online riders) and track them live!',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 3 · PA-SUGO & PA-DELIVER',
      title: 'Order Food, Groceries & Errands',
      description:
          'Need Jollibee, pharmacy items, or market groceries? Let a verified local rider buy and deliver them straight to your doorstep.',
      whereToGo: 'Ride Tab → Pa-Sugo / Pa-Deliver',
      targetTabIndex: 0,
      icon: LucideIcons.shoppingBag,
      accent: BrandColors.emerald,
      heroAsset: 'assets/images/cartoon_fleet/baobao_yellow.jpg',
      howToSteps: [
        'Tap Pa-Sugo on the Home service tiles and choose a local store or pin any shop.',
        'Add your shopping list items, quantity, and maximum purchase budget.',
        'Review any substitution requests and check the uploaded store receipt before confirming.',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 4 · MESSENGER & SAFETY',
      title: 'Chat Live & Stay Protected',
      description:
          'Once a rider accepts your trip or Pa-Sugo request, a private conversation opens automatically for text, emojis, and landmark photos.',
      whereToGo: 'Top Bar → Chat & SOS Icons',
      targetTabIndex: 0,
      icon: LucideIcons.messageCircle,
      accent: BrandColors.violet,
      howToSteps: [
        'Tap the Chat icon in the top bar or inside your active trip to send messages or photos.',
        'Rate your rider after every completed ride to keep Tagoloan service top-notch.',
        'Tap the red SOS icon anytime for priority safety assistance or support tickets.',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 5 · REWARDS & WALLET',
      title: 'Earn Points, Tiers & Vouchers',
      description:
          'Every completed ride earns reward points toward Silver, Gold, and Platinum Passenger status—plus monthly leaderboard prizes and ride vouchers!',
      whereToGo: 'Rewards & Wallet Tabs',
      targetTabIndex: 2,
      icon: LucideIcons.trophy,
      accent: BrandColors.amber,
      howToSteps: [
        'Open the Rewards tab to track your Tier progress, Challenges, and Monthly Leaderboard.',
        'Redeem earned points for instant ride discount vouchers in your Rewards Wallet.',
        'Manage your E-Wallet balance, payment receipts, and GCash/Cash payments in Wallet.',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'ALL SET · READY TO RIDE',
      title: 'Customize Your Profile & Go!',
      description:
          'You are ready to explore Tagoloan Ride. Personalize your profile photo, save favorite Tagoloan places, or book your first trip right now!',
      whereToGo: 'Profile Tab or Ride Tab',
      targetTabIndex: 4,
      icon: LucideIcons.rocket,
      accent: BrandColors.primary,
      heroAsset: 'assets/images/cartoon_fleet/xrm_red.jpg',
      isFinal: true,
      howToSteps: [
        'Open Profile anytime to upload your avatar, save Home/Work pins, or add an optional Valid ID.',
        'Allow Location & Notifications so you get instant rider arrival and weather updates.',
        'You can replay this guide anytime from the Help (?) button or your Profile screen.',
      ],
    ),
  ];
}

List<_WalkthroughSlide> _buildRiderSlides({
  required String firstName,
  required bool pendingVerification,
}) {
  return [
    _WalkthroughSlide(
      stepTag: 'START HERE · STEP 1 FOR RIDERS',
      title: 'Welcome to the Fleet, $firstName!',
      description: pendingVerification
          ? 'Your Rider account is created! Your first step is completing account verification in the Profile tab so Admin can unlock live Dispatch for you.'
          : 'Welcome aboard Tagoloan Ride! Your verified Rider cockpit lets you accept Pa-Ride bookings, Pa-Sugo errands, and track real-time earnings.',
      whereToGo: pendingVerification
          ? 'Profile Tab (Required First Step)'
          : 'Dispatch Tab',
      targetTabIndex: pendingVerification ? 4 : 0,
      icon: LucideIcons.shieldCheck,
      accent: pendingVerification ? BrandColors.amber : BrandColors.emerald,
      heroAsset: 'assets/images/cartoon_fleet/barako_black.jpg',
      howToSteps: const [
        'Open the Profile tab to upload a clear portrait photo and Valid Government ID.',
        'Enter your Driver\'s License, Motorcycle/Vehicle details, Plate #, and OR/CR.',
        'Once Admin verifies your clear portrait, it automatically becomes your official Rider profile photo!',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 2 · LIVE DISPATCH',
      title: 'Go Online & Accept Ride Requests',
      description:
          'Switch your availability to Online on the Dispatch tab to appear on passengers\' nearby rider list and receive real-time booking alerts.',
      whereToGo: 'Dispatch Tab → Pa-Ride',
      targetTabIndex: 0,
      icon: LucideIcons.radio,
      accent: BrandColors.primary,
      heroAsset: 'assets/images/cartoon_fleet/rsx_red.jpg',
      howToSteps: [
        'Toggle your Online status on the Dispatch tab when you are ready to drive.',
        'Review pickup/drop-off distance and fare, then tap Accept quickly (race-protected so first rider wins).',
        'Update live trip milestones: Heading to Pickup → Arrived → On Trip → Complete Trip.',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 3 · PA-SUGO ERRANDS',
      title: 'Boost Income with Pa-Sugo Delivery',
      description:
          'Switch Dispatch to Pa-Sugo mode to accept local food, grocery, and pharmacy buy-and-deliver errands between passenger rides.',
      whereToGo: 'Dispatch Tab → Pa-Sugo',
      targetTabIndex: 0,
      icon: LucideIcons.shoppingBag,
      accent: BrandColors.emerald,
      heroAsset: 'assets/images/cartoon_fleet/motorela_blue.jpg',
      howToSteps: [
        'Accept an errand, navigate to the store, and check off items as you purchase them.',
        'If an item is out of stock, tap Unavailable to propose a substitute for customer approval.',
        'Upload a clear photo of the actual store receipt, enter the exact total, and deliver!',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 4 · PASSENGER MESSENGER',
      title: 'Coordinate Smoothly via Chat',
      description:
          'Use the built-in Messenger to confirm exact pickup landmarks or send item photos—strictly fast text, emojis, and photos with read receipts.',
      whereToGo: 'Top Bar → Messages Inbox',
      targetTabIndex: 0,
      icon: LucideIcons.messageCircle,
      accent: BrandColors.violet,
      howToSteps: [
        'Tap Messages in the top bar or inside any active booking/Pa-Sugo order.',
        'Send clear landmark or store-item photos directly from your camera or gallery.',
        'Use the red Safety Report button in the top bar if you encounter any road or passenger incident.',
      ],
    ),
    const _WalkthroughSlide(
      stepTag: 'STEP 5 · EARNINGS & ACHIEVEMENTS',
      title: 'Track Payouts & Win Rider Awards',
      description:
          'Watch your daily earnings grow in real time and climb from Bronze to Platinum Rider with high ratings, reliability, and safe driving!',
      whereToGo: 'Earnings & Rewards Tabs',
      targetTabIndex: 1,
      icon: LucideIcons.trophy,
      accent: BrandColors.amber,
      howToSteps: [
        'Check the Earnings tab for completed trip totals, commission breakdowns, and cash collected.',
        'Open Rewards to view your Rider Tier, Monthly Leaderboard rank, and Challenges.',
        'Unlock badges like Rider of the Month, Passenger Favorite, and Safety Champion!',
      ],
    ),
    _WalkthroughSlide(
      stepTag: 'READY TO ROLL · NEXT STEP',
      title: pendingVerification
          ? 'Start with Verification in Profile!'
          : 'You Are Ready to Hit the Road!',
      description: pendingVerification
          ? 'Submit your 5 clear requirements within 4 days so Tagoloan Admin can approve your account and activate live ride & Pa-Sugo dispatch.'
          : 'Enable Always-On Location & Notifications in Profile so you never miss nearby passenger bookings or weather advisories.',
      whereToGo: pendingVerification
          ? 'Profile Tab → Verification'
          : 'Dispatch Tab → Go Online',
      targetTabIndex: pendingVerification ? 4 : 0,
      icon: LucideIcons.rocket,
      accent: pendingVerification ? BrandColors.amber : BrandColors.emerald,
      heroAsset: 'assets/images/cartoon_fleet/tagoloan_promo.jpg',
      isFinal: true,
      howToSteps: [
        if (pendingVerification)
          'Tap "Go to Verification" below to upload your Clear Portrait Photo, Valid ID & License now.'
        else
          'Tap "Go to Dispatch" below and switch Online to receive your first ride request.',
        'Keep Notifications, Location & Gallery permissions enabled for seamless background updates.',
        'Replay this guide anytime by tapping the Help (?) button in the top bar or in Profile.',
      ],
    ),
  ];
}

class _AppWalkthroughDialog extends StatefulWidget {
  const _AppWalkthroughDialog({
    required this.role,
    required this.slides,
    required this.isRiderPendingVerification,
  });

  final String role;
  final List<_WalkthroughSlide> slides;
  final bool isRiderPendingVerification;

  @override
  State<_AppWalkthroughDialog> createState() => _AppWalkthroughDialogState();
}

class _AppWalkthroughDialogState extends State<_AppWalkthroughDialog> {
  final PageController _pageCtrl = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    final clamped = index.clamp(0, widget.slides.length - 1);
    _pageCtrl.animateToPage(
      clamped,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 380;
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    final slide = widget.slides[_page];
    final isLast = _page == widget.slides.length - 1;
    final total = widget.slides.length;

    final primaryFinishLabel = widget.role == 'rider'
        ? (widget.isRiderPendingVerification
              ? 'Go to Verification'
              : 'Go to Dispatch')
        : 'Start Using App';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 18,
          vertical: compact ? 12 : 20,
        ),
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 540,
                maxHeight: (screen.height * 0.90).clamp(440.0, 740.0),
              ),
              child: ConfettiBurstOverlay(
                autoPlay: isLast,
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? BrandColors.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.55 : 0.22,
                        ),
                        blurRadius: 36,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top Header Bar with Step Progress & Skip
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        padding: EdgeInsets.fromLTRB(
                          compact ? 14 : 20,
                          14,
                          compact ? 10 : 14,
                          12,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              slide.accent.withValues(
                                alpha: isDark ? 0.26 : 0.13,
                              ),
                              isDark
                                  ? BrandColors.darkElevated
                                  : const Color(0xFFF8FAFC),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border(
                            bottom: BorderSide(color: borderColor),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: slide.accent.withValues(
                                          alpha: isDark ? 0.25 : 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            widget.role == 'rider'
                                                ? LucideIcons.bike
                                                : LucideIcons.compass,
                                            size: 13,
                                            color: slide.accent,
                                          ),
                                          const SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              widget.role == 'rider'
                                                  ? 'RIDER QUICK START'
                                                  : 'PASSENGER QUICK START',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.4,
                                                color: slide.accent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_page + 1}/$total',
                                  style: AppTheme.monoStyle(
                                    fontSize: 11.5,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(context).pop<int>(null),
                                  child: const Text(
                                    'Skip',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            // Segmented Progress Bar (tap any segment to jump)
                            Row(
                              children: List.generate(total, (i) {
                                final active = i == _page;
                                final passed = i < _page;
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () => _goToPage(i),
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      height: 5,
                                      margin: EdgeInsets.only(
                                        right: i == total - 1 ? 0 : 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: active
                                            ? slide.accent
                                            : (passed
                                                  ? slide.accent.withValues(
                                                      alpha: 0.45,
                                                    )
                                                  : (isDark
                                                        ? Colors.white12
                                                        : const Color(
                                                            0xFFCBD5E1,
                                                          ))),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ),

                      // Swipeable Walkthrough Pages
                      Expanded(
                        child: PageView.builder(
                          controller: _pageCtrl,
                          itemCount: total,
                          onPageChanged: (i) => setState(() => _page = i),
                          itemBuilder: (ctx, i) => _WalkthroughSlideView(
                            slide: widget.slides[i],
                            isDark: isDark,
                            compact: compact,
                          ),
                        ),
                      ),

                      // Unified Bottom Controls Footer
                      Container(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 14 : 20,
                          12,
                          compact ? 14 : 20,
                          14,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? BrandColors.darkElevated
                              : const Color(0xFFF8FAFC),
                          border: Border(top: BorderSide(color: borderColor)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: _page > 0
                                  ? OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: compact ? 10 : 14,
                                          vertical: 11,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                      ),
                                      onPressed: () => _goToPage(_page - 1),
                                      icon: const Icon(
                                        LucideIcons.chevronLeft,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Back',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  : TextButton.icon(
                                      style: TextButton.styleFrom(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: compact ? 6 : 10,
                                          vertical: 8,
                                        ),
                                      ),
                                      onPressed: () =>
                                          Navigator.of(context).pop<int>(
                                            slide.targetTabIndex,
                                          ),
                                      icon: Icon(
                                        LucideIcons.navigation,
                                        size: 14,
                                        color: slide.accent,
                                      ),
                                      label: Text(
                                        compact ? 'Explore' : 'Jump In Now',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: slide.accent,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: slide.accent,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: compact ? 12 : 20,
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                ),
                                onPressed: () {
                                  if (isLast) {
                                    Navigator.of(context).pop<int>(
                                      slide.targetTabIndex,
                                    );
                                  } else {
                                    _goToPage(_page + 1);
                                  }
                                },
                                icon: Icon(
                                  isLast
                                      ? LucideIcons.rocket
                                      : LucideIcons.arrowRight,
                                  size: 16,
                                ),
                                label: Text(
                                  isLast ? primaryFinishLabel : 'Next Step',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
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

class _WalkthroughSlideView extends StatelessWidget {
  const _WalkthroughSlideView({
    required this.slide,
    required this.isDark,
    required this.compact,
  });

  final _WalkthroughSlide slide;
  final bool isDark;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Visual Hero Card (3D Cartoon Fleet Artwork or Crisp Icon Showcase)
          Container(
            height: compact ? 132 : 162,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                colors: [
                  slide.accent.withValues(alpha: isDark ? 0.30 : 0.14),
                  slide.accent.withValues(alpha: isDark ? 0.12 : 0.04),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: slide.accent.withValues(alpha: isDark ? 0.40 : 0.24),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (slide.heroAsset != null)
                  Image.asset(
                    slide.heroAsset!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Center(
                      child: Icon(slide.icon, size: 54, color: slide.accent),
                    ),
                  )
                else
                  Center(
                    child: Container(
                      width: 82,
                      height: 82,
                      decoration: BoxDecoration(
                        color: slide.accent.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: slide.accent.withValues(alpha: 0.45),
                          width: 2,
                        ),
                      ),
                      child: Icon(slide.icon, size: 38, color: slide.accent),
                    ),
                  ),
                if (slide.heroAsset != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.08),
                          Colors.black.withValues(alpha: 0.56),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 12,
                  bottom: 10,
                  right: 12,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: slide.heroAsset != null
                              ? Colors.black.withValues(alpha: 0.65)
                              : slide.accent.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          slide.stepTag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: slide.heroAsset != null
                                ? Colors.white
                                : slide.accent,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: slide.heroAsset != null
                              ? slide.accent
                              : (isDark
                                    ? BrandColors.darkSurface
                                    : Colors.white),
                          borderRadius: BorderRadius.circular(999),
                          border: slide.heroAsset != null
                              ? null
                              : Border.all(color: borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.mapPin,
                              size: 11,
                              color: slide.heroAsset != null
                                  ? Colors.white
                                  : slide.accent,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                slide.whereToGo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: slide.heroAsset != null
                                      ? Colors.white
                                      : (isDark
                                            ? Colors.white
                                            : BrandColors.navy),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Title & Plain-Language Overview
          Text(
            slide.title,
            style: AppTheme.displayStyle(
              fontSize: compact ? 18 : 20,
              color: isDark ? Colors.white : BrandColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            slide.description,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 14),

          // Numbered "How to Use" Checklist Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? BrandColors.darkElevated
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      LucideIcons.listChecks,
                      size: 15,
                      color: slide.accent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'HOW IT WORKS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: slide.accent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (int idx = 0; idx < slide.howToSteps.length; idx++) ...[
                  if (idx > 0) const SizedBox(height: 9),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: slide.accent.withValues(
                            alpha: isDark ? 0.25 : 0.14,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${idx + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: slide.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          slide.howToSteps[idx],
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.38,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.9)
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable Profile-tab card allowing any Passenger or Rider to relaunch the
/// full interactive App Walkthrough & Quick Start Guide at any time.
class AppWalkthroughReplayCard extends StatelessWidget {
  const AppWalkthroughReplayCard({
    super.key,
    required this.role,
    required this.onLaunch,
  });

  final String role;
  final VoidCallback onLaunch;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = role == 'rider' ? BrandColors.emerald : BrandColors.primary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: isDark ? 0.20 : 0.10),
            isDark ? BrandColors.darkSurface : Colors.white,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.35 : 0.22),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.26 : 0.15),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(LucideIcons.compass, color: accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  role == 'rider'
                      ? 'Rider Quick Start & App Guide'
                      : 'Passenger Quick Start & App Guide',
                  style: AppTheme.displayStyle(
                    fontSize: 14.5,
                    color: isDark ? Colors.white : BrandColors.navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Replay the interactive step-by-step introduction anytime.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: onLaunch,
            icon: const Icon(LucideIcons.play, size: 14),
            label: const Text('Start'),
          ),
        ],
      ),
    );
  }
}

/// Outcome returned when a user closes, finishes, or acts on the backend-synced
/// role-specific 13/14-step Onboarding Tutorial.
class OnboardingOutcome {
  const OnboardingOutcome({
    this.completed = false,
    this.skipped = false,
    this.targetTab,
    this.launchGuidedTour = false,
    this.launchPracticeMode = false,
    this.openHelpCenter = false,
  });

  final bool completed;
  final bool skipped;
  final int? targetTab;
  final bool launchGuidedTour;
  final bool launchPracticeMode;
  final bool openHelpCenter;
}

/// Backend-synchronized, role-specific 13-step Passenger / 14-step Rider
/// Onboarding Modal featuring:
/// - Live English / Cebuano (Bisaya) language toggle
/// - Automatic resume at `currentStep` & real-time progress sync via `PATCH /api/onboarding/progress`
/// - Update-only mode (shows only newly added lessons when `configVersion > completedVersion`)
/// - Single-lesson preview mode from Help Center
/// - Direct completion launches for Interactive UI Tour, Practice Sandbox, and Help Center
Future<OnboardingOutcome?> showSyncedRoleOnboardingModal(
  BuildContext context, {
  required ApiClient api,
  required String role,
  required String userId,
  required List<OnboardingStepModel> steps,
  int initialStep = 0,
  String initialLanguage = 'en',
  bool isUpdateOnly = false,
  bool isRiderPendingVerification = false,
  bool persistToBackend = true,
}) async {
  if (steps.isEmpty) return null;
  final safeInitial = initialStep.clamp(0, steps.length - 1);

  final outcome = await showGeneralDialog<OnboardingOutcome>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tagoloan Rides Interactive Onboarding',
    barrierColor: Colors.black.withValues(alpha: 0.64),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => _SyncedOnboardingDialog(
      api: api,
      role: role,
      steps: steps,
      initialStep: safeInitial,
      initialLanguage: initialLanguage,
      isUpdateOnly: isUpdateOnly,
      isRiderPendingVerification: isRiderPendingVerification,
      persistToBackend: persistToBackend,
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );

  if (outcome != null && (outcome.completed || outcome.skipped)) {
    await AppWalkthroughStorage.markCompleted(userId, role);
  }
  return outcome;
}

class _SyncedOnboardingDialog extends StatefulWidget {
  const _SyncedOnboardingDialog({
    required this.api,
    required this.role,
    required this.steps,
    required this.initialStep,
    required this.initialLanguage,
    required this.isUpdateOnly,
    required this.isRiderPendingVerification,
    required this.persistToBackend,
  });

  final ApiClient api;
  final String role;
  final List<OnboardingStepModel> steps;
  final int initialStep;
  final String initialLanguage;
  final bool isUpdateOnly;
  final bool isRiderPendingVerification;
  final bool persistToBackend;

  @override
  State<_SyncedOnboardingDialog> createState() =>
      _SyncedOnboardingDialogState();
}

class _SyncedOnboardingDialogState extends State<_SyncedOnboardingDialog> {
  late final PageController _pageCtrl;
  late int _page;
  late String _lang;
  final Set<String> _viewedIds = <String>{};

  @override
  void initState() {
    super.initState();
    _page = widget.initialStep;
    _lang = widget.initialLanguage;
    _pageCtrl = PageController(initialPage: _page);
    _viewedIds.add(widget.steps[_page].id);
    if (widget.persistToBackend) {
      unawaited(_syncProgress(status: 'in_progress'));
    }
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _syncProgress({required String status}) async {
    if (!widget.persistToBackend) return;
    try {
      await widget.api.updateOnboardingProgress({
        'status': status,
        'currentStep': _page,
        'completedStepIds': _viewedIds.toList(),
        'language': _lang,
      });
    } catch (_) {
      // Non-blocking background sync
    }
  }

  void _goToPage(int idx) {
    final clamped = idx.clamp(0, widget.steps.length - 1);
    _pageCtrl.animateToPage(
      clamped,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _handleSkip() async {
    await _syncProgress(status: 'skipped');
    if (mounted) {
      Navigator.of(context).pop(const OnboardingOutcome(skipped: true));
    }
  }

  Future<void> _handleComplete({
    int? targetTab,
    bool launchGuidedTour = false,
    bool launchPracticeMode = false,
    bool openHelpCenter = false,
  }) async {
    for (final s in widget.steps) {
      _viewedIds.add(s.id);
    }
    await _syncProgress(status: 'completed');
    if (mounted) {
      Navigator.of(context).pop(
        OnboardingOutcome(
          completed: true,
          targetTab: targetTab,
          launchGuidedTour: launchGuidedTour,
          launchPracticeMode: launchPracticeMode,
          openHelpCenter: openHelpCenter,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final compact = screen.width < 380;
    final borderColor =
        isDark ? BrandColors.darkBorder : const Color(0xFFE2E8F0);
    final step = widget.steps[_page];
    final total = widget.steps.length;
    final isLast = _page == total - 1;
    final accent = step.accentColor;

    final finishLabel = widget.role == 'rider'
        ? (widget.isRiderPendingVerification
              ? 'Go to Verification'
              : 'Open Rider Dashboard')
        : 'Start Exploring';
    final finishTab = widget.role == 'rider'
        ? (widget.isRiderPendingVerification ? 4 : 0)
        : 0;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 18,
          vertical: compact ? 12 : 20,
        ),
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 560,
                maxHeight: (screen.height * 0.90).clamp(450.0, 760.0),
              ),
              child: ConfettiBurstOverlay(
                autoPlay: isLast,
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? BrandColors.darkSurface : Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.55 : 0.22,
                        ),
                        blurRadius: 34,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header with Role Badge, EN/Cebuano Switch, Progress & Skip
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: EdgeInsets.fromLTRB(
                          compact ? 12 : 18,
                          12,
                          compact ? 8 : 12,
                          10,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              accent.withValues(alpha: isDark ? 0.25 : 0.13),
                              isDark
                                  ? BrandColors.darkElevated
                                  : const Color(0xFFF8FAFC),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border(
                            bottom: BorderSide(color: borderColor),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accent.withValues(
                                          alpha: isDark ? 0.26 : 0.14,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            widget.role == 'rider'
                                                ? LucideIcons.bike
                                                : LucideIcons.compass,
                                            size: 12,
                                            color: accent,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              widget.isUpdateOnly
                                                  ? "WHAT'S NEW"
                                                  : (widget.role == 'rider'
                                                        ? 'RIDER TUTORIAL'
                                                        : 'PASSENGER TUTORIAL'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                // EN / Cebuano live toggle
                                TextButton(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                  ),
                                  onPressed: () {
                                    setState(
                                      () => _lang = _lang == 'en' ? 'ceb' : 'en',
                                    );
                                    unawaited(
                                      _syncProgress(status: 'in_progress'),
                                    );
                                  },
                                  child: Text(
                                    _lang == 'en' ? 'EN' : 'CEB',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: accent,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${_page + 1}/$total',
                                  style: AppTheme.monoStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF475569),
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                  ),
                                  onPressed: _handleSkip,
                                  child: const Text(
                                    'Skip',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: (_page + 1) / total,
                                minHeight: 5,
                                color: accent,
                                backgroundColor: isDark
                                    ? Colors.white12
                                    : const Color(0xFFCBD5E1),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Swipeable Step Content
                      Expanded(
                        child: PageView.builder(
                          controller: _pageCtrl,
                          itemCount: total,
                          onPageChanged: (i) {
                            setState(() {
                              _page = i;
                              _viewedIds.add(widget.steps[i].id);
                            });
                            unawaited(_syncProgress(status: 'in_progress'));
                          },
                          itemBuilder: (_, i) {
                            final s = widget.steps[i];
                            final slide = _WalkthroughSlide(
                              stepTag: s.stepTag,
                              title: s.titleFor(_lang),
                              description: s.descriptionFor(_lang),
                              whereToGo: s.whereToGo,
                              targetTabIndex: s.targetTabIndex,
                              icon: s.icon,
                              accent: s.accentColor,
                              howToSteps: s.bulletsFor(_lang),
                              heroAsset: s.imageAsset,
                              isFinal: i == total - 1,
                            );
                            return Column(
                              children: [
                                Expanded(
                                  child: _WalkthroughSlideView(
                                    slide: slide,
                                    isDark: isDark,
                                    compact: compact,
                                  ),
                                ),
                                if (i == total - 1)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      0,
                                      16,
                                      10,
                                    ),
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () => _handleComplete(
                                            launchGuidedTour: true,
                                          ),
                                          icon: const Icon(
                                            LucideIcons.sparkles,
                                            size: 14,
                                          ),
                                          label: const Text('Live UI Tour'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _handleComplete(
                                            launchPracticeMode: true,
                                          ),
                                          icon: const Icon(
                                            LucideIcons.flaskConical,
                                            size: 14,
                                          ),
                                          label: const Text('Practice Mode'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _handleComplete(
                                            openHelpCenter: true,
                                          ),
                                          icon: const Icon(
                                            LucideIcons.bookOpen,
                                            size: 14,
                                          ),
                                          label: const Text('Help Center'),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),

                      // Footer Controls
                      Container(
                        padding: EdgeInsets.fromLTRB(
                          compact ? 12 : 18,
                          10,
                          compact ? 12 : 18,
                          12,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? BrandColors.darkElevated
                              : const Color(0xFFF8FAFC),
                          border: Border(top: BorderSide(color: borderColor)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: _page > 0
                                  ? OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: compact ? 10 : 14,
                                          vertical: 10,
                                        ),
                                      ),
                                      onPressed: () => _goToPage(_page - 1),
                                      icon: const Icon(
                                        LucideIcons.chevronLeft,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Previous',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  : TextButton.icon(
                                      onPressed: () => _handleComplete(
                                        launchPracticeMode: true,
                                      ),
                                      icon: Icon(
                                        LucideIcons.flaskConical,
                                        size: 14,
                                        color: accent,
                                      ),
                                      label: Text(
                                        compact ? 'Practice' : 'Try Practice',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: compact ? 12 : 18,
                                    vertical: 11,
                                  ),
                                ),
                                onPressed: () {
                                  if (isLast) {
                                    _handleComplete(targetTab: finishTab);
                                  } else {
                                    _goToPage(_page + 1);
                                  }
                                },
                                icon: Icon(
                                  isLast
                                      ? LucideIcons.rocket
                                      : LucideIcons.arrowRight,
                                  size: 15,
                                ),
                                label: Text(
                                  isLast ? finishLabel : 'Next',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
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

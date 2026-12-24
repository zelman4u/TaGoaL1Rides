import 'dart:async';

import 'package:animations/animations.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/models/onboarding_models.dart';
import '../../../../data/models/rush_models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../../domain/use_cases/pricing_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cartoon_fleet_stage.dart';
import '../../../core/widgets/interactive_tagoloan_map.dart';
import '../../../core/widgets/modern_ui.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../../../core/widgets/photo_upload_helper.dart';
import 'admin_gamification_panel.dart';
import 'admin_messenger_panel.dart';
import 'admin_onboarding_panel.dart';
import 'admin_pasugo_panel.dart';
import 'admin_rush_panels.dart';
import '../widgets/admin_table_kit.dart';

/// Modern executive Web & Windows Desktop Admin Portal covering all 9 modules.
class AdminPortalScreen extends StatefulWidget {
  const AdminPortalScreen({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    required this.config,
    required this.darkMode,
    required this.onToggleDark,
    required this.onConfigChanged,
    required this.onLogout,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final BootstrapConfig config;
  final bool darkMode;
  final VoidCallback onToggleDark;
  final VoidCallback onConfigChanged;
  final VoidCallback onLogout;

  @override
  State<AdminPortalScreen> createState() => _AdminPortalScreenState();
}

class _AdminPortalScreenState extends State<AdminPortalScreen> {
  int _sectionIndex = 0;
  bool _loading = false;

  AdminOverviewResponse? _overview;
  AdminGamificationOverview? _gamificationOverview;
  AdminPasugoOverview? _pasugoOverview;
  AdminMessengerOverview? _messengerOverview;
  RushAdminOverview? _rushOverview;
  AdminOnboardingOverview? _onboardingOverview;
  AdminFeedbackOverview? _feedbackOverview;
  String _feedbackRoleFilter = 'all';
  String _feedbackCategoryFilter = 'all';
  LiveFleetSnapshot? _liveFleet;
  ({double lat, double lng, int seq})? _mapFocus;
  Timer? _livePollTimer;
  List<AdminUserItem> _users = const [];
  List<AdminRiderApplication> _applications = const [];
  List<EnrichedBooking> _bookings = const [];
  List<PaymentRecord> _payments = const [];
  List<TransactionRecord> _transactions = const [];
  List<SupportTicket> _tickets = const [];
  List<AuditLog> _auditLogs = const [];

  String _passengerStatusFilter = 'all';
  String _riderStatusFilter = 'all';
  String _bookingFilter = 'all';
  String _passengerSearch = '';
  String _riderSearch = '';
  String _auditSearch = '';

  final _baseFareCtrl = TextEditingController();
  final _perKmCtrl = TextEditingController();
  final _perMinCtrl = TextEditingController();
  final _minFareCtrl = TextEditingController();
  final _waitCtrl = TextEditingController();
  final _cancelFeeCtrl = TextEditingController();
  final _freeCancelCtrl = TextEditingController();
  final _commissionCtrl = TextEditingController();
  List<RideCategory> _categoriesDraft = [];

  final _platformNameCtrl = TextEditingController();
  final _supportEmailCtrl = TextEditingController();
  final _supportPhoneCtrl = TextEditingController();
  final _hotlineCtrl = TextEditingController();
  final _areasCtrl = TextEditingController();
  final _gcashAccountNameCtrl = TextEditingController();
  final _gcashMobileCtrl = TextEditingController();
  final _gcashInstructionsCtrl = TextEditingController();
  String _gcashQrUrl = '';
  bool _uploadingGcashQr = false;
  bool _notifEnabled = true;
  bool _autoAssignEnabled = true;

  AppReleaseInfo? _appRelease;
  final _releaseVersionCtrl = TextEditingController();
  final _releaseMinVersionCtrl = TextEditingController();
  final _releaseBuildCtrl = TextEditingController();
  final _releaseMinBuildCtrl = TextEditingController();
  final _releaseNotesCtrl = TextEditingController();
  final _releaseApkUrlCtrl = TextEditingController();
  bool _releaseForceUpdate = true;

  final ScrollController _contentScrollCtrl = ScrollController();
  StreamSubscription<WsEvent>? _wsSub;

  static const _navItems = <({String label, IconData icon})>[
    (label: 'Overview', icon: LucideIcons.layoutDashboard),
    (label: 'Passengers', icon: LucideIcons.users),
    (label: 'Riders', icon: LucideIcons.bike),
    (label: 'Verification', icon: LucideIcons.shieldCheck),
    (label: 'Rush Requests', icon: LucideIcons.sparkles),
    (label: 'Bookings', icon: LucideIcons.car),
    (label: 'Pa-Sugo', icon: LucideIcons.shoppingBag),
    (label: 'Terminals', icon: LucideIcons.mapPin),
    (label: 'Barangays', icon: LucideIcons.map),
    (label: 'Service Coverage', icon: LucideIcons.radar),
    (label: 'Pricing & Policies', icon: LucideIcons.slidersHorizontal),
    (label: 'Finances', icon: LucideIcons.landmark),
    (label: 'Rewards', icon: LucideIcons.trophy),
    (label: 'Messenger', icon: LucideIcons.messageSquare),
    (label: 'Announcements', icon: LucideIcons.megaphone),
    (label: 'Support', icon: LucideIcons.lifeBuoy),
    (label: 'Research & Audit', icon: LucideIcons.scrollText),
    (label: 'Onboarding', icon: LucideIcons.graduationCap),
    (label: 'Settings', icon: LucideIcons.settings),
  ];

  @override
  void initState() {
    super.initState();
    _refreshAll();
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type == 'fleet:live_tick' && ev.payload is Map<String, dynamic>) {
        if (!mounted) return;
        setState(() {
          _liveFleet = LiveFleetSnapshot.fromJson(
            ev.payload as Map<String, dynamic>,
          );
        });
      } else if (ev.type.startsWith('booking:') ||
          ev.type.startsWith('pasugo:') ||
          ev.type.startsWith('rush:') ||
          ev.type.startsWith('messenger:') ||
          ev.type.startsWith('rider:') ||
          ev.type.startsWith('support:') ||
          ev.type.startsWith('feedback:') ||
          ev.type.startsWith('wallet:') ||
          ev.type == 'gamification:updated') {
        if (ev.type == 'wallet:topup_requested') {
          _snack('New GCash top-up proof received for real-money verification!');
        }
        _refreshAll();
      }
    });
    // Consistency fallback timer so live Google Map stays 100% synced even across WS reconnects
    _livePollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _refreshLiveFleetOnly();
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _livePollTimer?.cancel();
    _contentScrollCtrl.dispose();
    _baseFareCtrl.dispose();
    _perKmCtrl.dispose();
    _perMinCtrl.dispose();
    _minFareCtrl.dispose();
    _waitCtrl.dispose();
    _cancelFeeCtrl.dispose();
    _freeCancelCtrl.dispose();
    _commissionCtrl.dispose();
    _platformNameCtrl.dispose();
    _supportEmailCtrl.dispose();
    _supportPhoneCtrl.dispose();
    _hotlineCtrl.dispose();
    _areasCtrl.dispose();
    _gcashAccountNameCtrl.dispose();
    _gcashMobileCtrl.dispose();
    _gcashInstructionsCtrl.dispose();
    _releaseVersionCtrl.dispose();
    _releaseMinVersionCtrl.dispose();
    _releaseBuildCtrl.dispose();
    _releaseMinBuildCtrl.dispose();
    _releaseNotesCtrl.dispose();
    _releaseApkUrlCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    showModernToast(
      context,
      msg,
      isError: isError,
      isSuccess: !isError,
      title: isError ? 'Operations Notice' : 'Operations Updated',
    );
  }

  Future<void> _refreshLiveFleetOnly() async {
    try {
      final fleet = await widget.api.adminLiveFleet();
      if (mounted) setState(() => _liveFleet = fleet);
    } catch (_) {
      // Ignore transient poll failure
    }
  }

  Future<void> _refreshAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.api.adminOverview(),
        widget.api.adminUsers(),
        widget.api.adminRiderApplications(),
        widget.api.adminBookings(),
        widget.api.adminTransactions(),
        widget.api.adminTickets(),
        widget.api.adminAuditLogs(),
        widget.api.adminLiveFleet(),
      ]);
      AdminGamificationOverview? gamOv;
      AdminPasugoOverview? pasugoOv;
      AdminMessengerOverview? messengerOv;
      RushAdminOverview? rushOv;
      AdminOnboardingOverview? onbOv;
      try {
        gamOv = await widget.api.adminGamificationOverview();
      } catch (_) {}
      try {
        pasugoOv = await widget.api.adminPasugoOverview();
      } catch (_) {}
      try {
        messengerOv = await widget.api.adminMessengerOverview();
      } catch (_) {}
      try {
        rushOv = await widget.api.getAdminRushOverview();
      } catch (_) {}
      try {
        onbOv = await widget.api.getAdminOnboardingConfig();
      } catch (_) {}
      AppReleaseInfo? appRel;
      try {
        appRel = await widget.api.getAppVersion();
      } catch (_) {}
      AdminFeedbackOverview? feedbackOv;
      try {
        feedbackOv = await widget.api.adminGetFeedback();
      } catch (_) {}
      if (!mounted) return;
      final ov = results[0] as AdminOverviewResponse;
      final txData =
          results[4]
              as ({
                List<PaymentRecord> payments,
                List<TransactionRecord> transactions,
              });

      setState(() {
        _overview = ov;
        _users = results[1] as List<AdminUserItem>;
        _applications = results[2] as List<AdminRiderApplication>;
        _bookings = results[3] as List<EnrichedBooking>;
        _payments = txData.payments;
        _transactions = txData.transactions;
        _tickets = results[5] as List<SupportTicket>;
        _auditLogs = results[6] as List<AuditLog>;
        _liveFleet = results[7] as LiveFleetSnapshot;
        if (gamOv != null) _gamificationOverview = gamOv;
        if (pasugoOv != null) _pasugoOverview = pasugoOv;
        if (messengerOv != null) _messengerOverview = messengerOv;
        if (rushOv != null) _rushOverview = rushOv;
        if (onbOv != null) _onboardingOverview = onbOv;
        if (feedbackOv != null) _feedbackOverview = feedbackOv;
        if (appRel != null) {
          _appRelease = appRel;
          _releaseVersionCtrl.text = appRel.latestVersion;
          _releaseMinVersionCtrl.text = appRel.minSupportedVersion;
          _releaseBuildCtrl.text = appRel.buildNumber.toString();
          _releaseMinBuildCtrl.text = appRel.minBuildNumber.toString();
          _releaseNotesCtrl.text = appRel.releaseNotes;
          _releaseApkUrlCtrl.text = appRel.apkDownloadUrl;
          _releaseForceUpdate = appRel.forceUpdate;
        }
        _syncDraftControllers(ov);
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _syncDraftControllers(AdminOverviewResponse ov) {
    final f = ov.fareRule;
    _baseFareCtrl.text = f.baseFare.toString();
    _perKmCtrl.text = f.perKmRate.toString();
    _perMinCtrl.text = f.perMinuteRate.toString();
    _minFareCtrl.text = f.minimumFare.toString();
    _waitCtrl.text = f.waitingChargePerMin.toString();
    _cancelFeeCtrl.text = f.cancellationFee.toString();
    _freeCancelCtrl.text = f.freeCancelWindowSec.toString();
    _commissionCtrl.text = f.platformCommissionPct.toString();
    _categoriesDraft = List<RideCategory>.from(ov.categories);

    final s = ov.settings;
    _platformNameCtrl.text = s.platformName;
    _supportEmailCtrl.text = s.supportEmail;
    _supportPhoneCtrl.text = s.supportPhone;
    _hotlineCtrl.text = s.emergencyHotline;
    _areasCtrl.text = s.operatingAreas.join(', ');
    _notifEnabled = s.notificationsEnabled;
    _autoAssignEnabled = s.autoAssignEnabled;
    final gm = s.gcashMerchant;
    _gcashAccountNameCtrl.text = gm?.accountName ?? 'Tagoloan Rides Official';
    _gcashMobileCtrl.text = gm?.mobileNumber ?? '';
    _gcashInstructionsCtrl.text = gm?.instructions ?? '';
    _gcashQrUrl = gm?.qrImageUrl ?? '';
  }

  Future<void> _exportCsv() async {
    try {
      final csv = await widget.api.adminExportCsv();
      if (!mounted) return;
      await showModernCrudModal<void>(
        context,
        title: 'Platform Report CSV Export',
        subtitle: 'Live snapshot ready for spreadsheet import or audit archive',
        icon: LucideIcons.fileSpreadsheet,
        accentColor: BrandColors.primary,
        primaryLabel: 'Copy CSV',
        primaryIcon: LucideIcons.copy,
        cancelLabel: 'Close',
        maxWidth: 660,
        onPrimary: (_) async {
          await Clipboard.setData(ClipboardData(text: csv));
          _snack('CSV report copied to clipboard!');
        },
        bodyBuilder: (_, _) => SelectableText(
          csv,
          style: AppTheme.monoStyle(fontSize: 11.5),
        ),
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  void _selectSection(int idx, {bool closeDrawer = false}) {
    setState(() => _sectionIndex = idx);
    if (_contentScrollCtrl.hasClients) {
      _contentScrollCtrl.jumpTo(0);
    }
    if (closeDrawer && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Widget _buildSidebarBody({
    required bool extended,
    required int pendingApps,
    required int activePasugo,
    required int openMsgReports,
    required bool isDrawer,
  }) {
    return Container(
      width: isDrawer ? 268 : (extended ? 248 : 78),
      decoration: const BoxDecoration(gradient: BrandColors.heroGradient),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: extended ? 18 : 12,
                vertical: 18,
              ),
              child: Row(
                mainAxisAlignment: extended
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: BrandColors.primaryGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.two_wheeler_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  if (extended) ...[
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tagoloan Ride',
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.displayStyle(
                              fontSize: 16,
                              color: Colors.white,
                            ),
                          ),
                          const Text(
                            'Operations Suite',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: BrandColors.sky,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: _navItems.length,
                itemBuilder: (context, i) {
                  final item = _navItems[i];
                  final selected = i == _sectionIndex;
                  final pendingRush = _rushOverview?.metrics.pendingRequests ?? 0;
                  final badgeCount = i == 3
                      ? pendingApps
                      : (i == 4
                            ? pendingRush
                            : (i == 6
                                  ? activePasugo
                                  : (i == 13 ? openMsgReports : 0)));
                  final showBadge = badgeCount > 0;
                  final tile = Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected
                          ? BrandColors.primary.withValues(alpha: 0.9)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _selectSection(i, closeDrawer: isDrawer),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: extended ? 14 : 0,
                            vertical: 12,
                          ),
                          child: Row(
                            mainAxisAlignment: extended
                                ? MainAxisAlignment.start
                                : MainAxisAlignment.center,
                            children: [
                              Badge(
                                isLabelVisible: !extended && showBadge,
                                label: Text('$badgeCount'),
                                backgroundColor: BrandColors.amber,
                                textColor: BrandColors.navy,
                                child: Icon(
                                  item.icon,
                                  size: 20,
                                  color: selected
                                      ? Colors.white
                                      : Colors.white70,
                                ),
                              ),
                              if (extended) ...[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: selected
                                          ? Colors.white
                                          : Colors.white70,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                                if (showBadge)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: BrandColors.amber,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '$badgeCount',
                                      style: const TextStyle(
                                        color: BrandColors.navy,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                  return extended
                      ? tile
                      : Tooltip(message: item.label, child: tile);
                },
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: extended
                  ? Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: BrandColors.primary,
                          child: Text(
                            widget.session.user.fullName
                                .substring(0, 1)
                                .toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.session.user.fullName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              const Text(
                                'Signed In',
                                style: TextStyle(
                                  color: BrandColors.emerald,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Sign Out',
                          onPressed: widget.onLogout,
                          icon: const Icon(
                            Icons.logout_rounded,
                            color: Colors.white70,
                            size: 19,
                          ),
                        ),
                      ],
                    )
                  : IconButton(
                      tooltip: 'Sign Out',
                      onPressed: widget.onLogout,
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: Colors.white70,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final useDrawer = width < 820;
    final extendedSidebar = width >= 1120;
    final compactActions = width < 640;
    final showWindowTip = width < 700;
    final pendingApps = _overview?.kpis.pendingApplications ?? 0;
    final activePasugo = _pasugoOverview?.activeRequests ?? 0;
    final openMsgReports = _messengerOverview?.openReports ?? 0;

    return Scaffold(
      drawer: useDrawer
          ? Drawer(
              width: 268,
              backgroundColor: BrandColors.navy,
              child: _buildSidebarBody(
                extended: true,
                pendingApps: pendingApps,
                activePasugo: activePasugo,
                openMsgReports: openMsgReports,
                isDrawer: true,
              ),
            )
          : null,
      body: Row(
        children: [
          if (!useDrawer)
            _buildSidebarBody(
              extended: extendedSidebar,
              pendingApps: pendingApps,
              activePasugo: activePasugo,
              openMsgReports: openMsgReports,
              isDrawer: false,
            ),

          // Main Content Area
          Expanded(
            child: Column(
              children: [
                AppBar(
                  automaticallyImplyLeading: useDrawer,
                  title: Text(
                    _navItems[_sectionIndex].label,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displayStyle(
                      fontSize: compactActions ? 17 : 20,
                    ),
                  ),
                  actions: [
                    if (compactActions)
                      IconButton(
                        tooltip: 'Export CSV',
                        onPressed: _exportCsv,
                        icon: const Icon(Icons.download_rounded),
                      )
                    else
                      FilledButton.tonalIcon(
                        onPressed: _exportCsv,
                        icon: const Icon(Icons.download_rounded, size: 17),
                        label: const Text('Export CSV'),
                      ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Refresh Data',
                      onPressed: _loading ? null : _refreshAll,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: 'Theme',
                      onPressed: widget.onToggleDark,
                      icon: Icon(
                        widget.darkMode
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
                if (showWindowTip)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    color: BrandColors.amber.withValues(alpha: 0.14),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.desktop_windows_rounded,
                          size: 16,
                          color: BrandColors.amber,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Admin Suite is optimized for wider desktop windows. Widen your window or scroll tables horizontally.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _loading && _overview == null
                      ? const SingleChildScrollView(
                          child: ModernDashboardSkeleton(cardCount: 5),
                        )
                      : PageTransitionSwitcher(
                          duration: const Duration(milliseconds: 220),
                          layoutBuilder: (entries) => Stack(
                            alignment: Alignment.topLeft,
                            fit: StackFit.expand,
                            children: entries,
                          ),
                          transitionBuilder: (child, primary, secondary) =>
                              FadeThroughTransition(
                                animation: primary,
                                secondaryAnimation: secondary,
                                child: child,
                              ),
                          child: SizedBox.expand(
                            key: ValueKey(_sectionIndex),
                            child: Scrollbar(
                              controller: _contentScrollCtrl,
                              thumbVisibility: false,
                              child: SingleChildScrollView(
                                controller: _contentScrollCtrl,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.fromLTRB(
                                  useDrawer ? 14 : 24,
                                  18,
                                  useDrawer ? 14 : 24,
                                  36,
                                ),
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 1460,
                                    ),
                                    child: _buildSection(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection() {
    switch (_sectionIndex) {
      case 0:
        return _buildOverview();
      case 1:
        return _buildPassengers();
      case 2:
        return _buildRiders();
      case 3:
        return _buildVerification();
      case 4:
        return AdminRushModulesPanel(
          section: 'requests',
          api: widget.api,
          overview: _rushOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 5:
        return _buildBookings();
      case 6:
        return AdminPasugoPanel(
          api: widget.api,
          overview: _pasugoOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 7:
        return AdminRushModulesPanel(
          section: 'terminals',
          api: widget.api,
          overview: _rushOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 8:
        return AdminRushModulesPanel(
          section: 'barangays',
          api: widget.api,
          overview: _rushOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 9:
        return AdminRushModulesPanel(
          section: 'coverage',
          api: widget.api,
          overview: _rushOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 10:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdminRushModulesPanel(
              section: 'policies',
              api: widget.api,
              overview: _rushOverview,
              onRefresh: _refreshAll,
              onSnack: _snack,
            ),
            const SizedBox(height: 20),
            _buildFares(),
          ],
        );
      case 11:
        return _buildFinances();
      case 12:
        return AdminGamificationPanel(
          api: widget.api,
          overview: _gamificationOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 13:
        return AdminMessengerPanel(
          api: widget.api,
          overview: _messengerOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 14:
        return AdminRushModulesPanel(
          section: 'announcements',
          api: widget.api,
          overview: _rushOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 15:
        return _buildSupport();
      case 16:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AdminRushModulesPanel(
              section: 'research',
              api: widget.api,
              overview: _rushOverview,
              onRefresh: _refreshAll,
              onSnack: _snack,
            ),
            const SizedBox(height: 20),
            _buildAuditLogs(),
          ],
        );
      case 17:
        return AdminOnboardingPanel(
          api: widget.api,
          overview: _onboardingOverview,
          onRefresh: _refreshAll,
          onSnack: _snack,
        );
      case 18:
        return _buildSettings();
      default:
        return _buildOverview();
    }
  }

  Widget _buildOverview() {
    final ov = _overview;
    if (ov == null) return const SizedBox.shrink();
    final k = ov.kpis;
    final rm = _rushOverview?.metrics;
    final metricDefs = [
      (
        'Registered Customers',
        '${rm?.totalCustomers ?? k.totalPassengers}',
        Icons.people_rounded,
        BrandColors.primary,
      ),
      (
        'Verified Riders',
        '${rm?.verifiedRiders ?? k.activeRiders} (${rm?.availableVerifiedRiders ?? 0} avail)',
        Icons.verified_rounded,
        BrandColors.emerald,
      ),
      (
        'Pending Requests',
        '${rm?.pendingRequests ?? 0} open · ${rm?.confirmedBookings ?? 0} BOOKED',
        Icons.assignment_turned_in_rounded,
        BrandColors.amber,
      ),
      (
        'Active Transactions',
        '${rm?.activeTransactions ?? k.totalBookings}',
        Icons.route_rounded,
        BrandColors.violet,
      ),
      (
        'Completed / Cancelled',
        '${rm?.completedTransactions ?? k.completedTrips} / ${rm?.cancelledTransactions ?? k.cancelledTrips}',
        Icons.check_circle_rounded,
        BrandColors.emerald,
      ),
      (
        'Verified Terminals',
        '${rm?.verifiedTerminals ?? 0} / ${rm?.totalTerminals ?? 0}',
        Icons.location_on_rounded,
        BrandColors.sky,
      ),
      (
        'Active Service Areas',
        '${rm?.activeServiceAreas ?? 0} / ${rm?.totalBarangays ?? 10} Brgys',
        Icons.map_rounded,
        BrandColors.primary,
      ),
      (
        'Confirmed Policies',
        '${rm?.confirmedFarePolicies ?? 0} / 4 (${rm?.pendingFarePolicies ?? 4} pending)',
        Icons.payments_rounded,
        BrandColors.amber,
      ),
    ];

    final maxRev = ov.categoryStats.isEmpty
        ? 100.0
        : (ov.categoryStats
                  .map((s) => s.revenue)
                  .reduce((a, b) => a > b ? a : b) *
              1.3 +
          20.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RunningMotorsParadeStrip(
          label:
              'TAGOLOAN FLEET COMMAND · ${k.activeRiders} ONLINE · MOTORELA · BAO-BAO · XRM · RSX · BARAKO',
          height: 68,
        ),
        const SizedBox(height: 14),
        ModernShadCallout(
          title: 'Real-Time Operations Telemetry',
          badgeText: '${k.activeRiders} ONLINE',
          description:
              'Click any row across Passengers, Riders, Verification, Bookings, Pa-Sugo, or Rewards to open its animated details & actions modal.',
          icon: LucideIcons.radio,
          trailing: const ModernLottieBadge(
            assetPath: 'assets/animations/radar_pulse.json',
            size: 38,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 1040
                ? 4
                : (constraints.maxWidth >= 520 ? 2 : 1);
            const spacing = 14.0;
            final tileWidth =
                ((constraints.maxWidth - (cols - 1) * spacing) / cols)
                    .floorToDouble();
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (int i = 0; i < metricDefs.length; i++)
                  SizedBox(
                    width: tileWidth,
                    child: AnimatedMetricTile(
                      label: metricDefs[i].$1,
                      value: metricDefs[i].$2,
                      icon: metricDefs[i].$3,
                      accent: metricDefs[i].$4,
                      index: i,
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),

        LayoutBuilder(
          builder: (context, c) {
            final sideBySide = c.maxWidth >= 820;
            final chartCard = GlassCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ModernSectionHeader(
                    title: 'Revenue by Vehicle Class (₱)',
                    subtitle: 'Live completed ride volume',
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 195,
                    child: BarChart(
                      BarChartData(
                        maxY: maxRev,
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
                                final idx = v.toInt();
                                if (idx < 0 || idx >= ov.categoryStats.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    ov.categoryStats[idx].name.split(' ').first,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: List.generate(ov.categoryStats.length, (i) {
                          const colors = [
                            BrandColors.primary,
                            BrandColors.violet,
                            BrandColors.sky,
                            BrandColors.emerald,
                          ];
                          return BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: ov.categoryStats[i].revenue,
                                color: colors[i % colors.length],
                                width: 32,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(10),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            );

            const fleetShowcase = VehicleMotionStage(height: 278);

            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: chartCard),
                  const SizedBox(width: 16),
                  const Expanded(flex: 5, child: fleetShowcase),
                ],
              );
            }
            return Column(
              children: [chartCard, const SizedBox(height: 16), fleetShowcase],
            );
          },
        ),
        const SizedBox(height: 22),

        // Consistent All-Time Live Google Map Monitoring (All Riders + All Passengers in Transaction + 3D Running Cars)
        ModernSectionHeader(
          title: 'Live Google Map Fleet & Transaction Monitor',
          subtitle:
              'Real-time 3D vehicles, all riders, and active passenger transactions synced every 1.2s',
          trailing: StatusBadge(
            label:
                '${_liveFleet?.activeTransactions.length ?? 0} Active Trips · LIVE',
            color: BrandColors.emerald,
          ),
        ),
        const SizedBox(height: 12),
        InteractiveTagoloanMap(
          presets: widget.config.locations,
          terminals: _rushOverview?.terminals ?? const [],
          barangays: _rushOverview?.barangays ?? const [],
          serviceAreas: _rushOverview?.serviceAreas ?? const [],
          showLayerToggles: true,
          activeTransactions: _liveFleet?.activeTransactions ?? const [],
          focusTarget: _mapFocus,
          riders: (_liveFleet != null
              ? _liveFleet!.riders
                    .map(
                      (r) => MapMarkerRider(
                        id: r.riderId,
                        label: '${r.fullName} (${r.plateNumber})',
                        mapX: r.currentLocation.mapX,
                        mapY: r.currentLocation.mapY,
                        lat: r.currentLocation.lat,
                        lng: r.currentLocation.lng,
                        headingDeg: r.currentLocation.headingDeg,
                        speedKmh: r.currentLocation.speedKmh,
                        isOnline: r.isOnline,
                        inTransaction: r.inTransaction,
                        vehicleSlug: r.vehicleSlug,
                        locationSource: r.locationSource,
                        locationStale: r.locationStale,
                        lastDispatchPin: r.lastDispatchPin,
                        lastDropoffPin: r.lastDropoffPin,
                      ),
                    )
                    .toList()
              : ov.riderLocations
                    .map(
                      (r) => MapMarkerRider(
                        id: r.riderId,
                        label: '${r.fullName} (${r.plateNumber})',
                        mapX: r.currentLocation.mapX,
                        mapY: r.currentLocation.mapY,
                        lat: r.currentLocation.lat,
                        lng: r.currentLocation.lng,
                        isOnline: r.isOnline,
                      ),
                    )
                    .toList()),
          height: 440,
          title:
              'Live Google Fleet Monitor (${_liveFleet?.riders.length ?? ov.riderLocations.length} riders)',
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Active Rider ↔ Passenger Transactions',
          subtitle: 'Live trips synced every 1.2s · Click any row for full telemetry & map locate',
          icon: Icons.directions_car_rounded,
          countLabel: '${_liveFleet?.activeTransactions.length ?? 0} live',
          onRowTap: (idx) {
            final txs = _liveFleet?.activeTransactions ?? const <LiveTransactionSnapshot>[];
            if (idx < txs.length) _openLiveTxModal(txs[idx]);
          },
          emptyTitle: 'No active passenger transactions',
          emptySubtitle:
              'As soon as a passenger books a ride, the live 3D vehicle and route telemetry appear here automatically.',
          columns: const [
            'Rider & Vehicle',
            'Passenger',
            'Route',
            'Speed / Progress',
            'Fare',
            'Status',
            'Action',
          ],
          rows: [
            for (final tx in _liveFleet?.activeTransactions ?? const <LiveTransactionSnapshot>[])
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tx.riderName ?? 'Assigning Rider',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    Text(
                      '${tx.vehicleModel} · ${tx.plateNumber}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                Text(
                  tx.passengerName,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    '${tx.pickup.name} → ${tx.destination.name}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                Text(
                  '${tx.speedKmh.round()} km/h · ${(tx.progress * 100).round()}%',
                  style: AppTheme.monoStyle(fontSize: 12),
                ),
                Text(
                  formatPhp(tx.finalFare),
                  style: AppTheme.monoStyle(fontSize: 12.5, color: BrandColors.primary),
                ),
                AdminPillBadge(label: tx.status),
                FilledButton.tonalIcon(
                  onPressed: () => setState(() {
                    _mapFocus = (
                      lat: tx.currentLat,
                      lng: tx.currentLng,
                      seq: (_mapFocus?.seq ?? 0) + 1,
                    );
                  }),
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: const Text('Locate'),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildPassengers() {
    final allPassengers =
        _users.where((u) => u.user.role == 'passenger').toList();
    final filtered = allPassengers.where((u) {
      final matchesStatus = _passengerStatusFilter == 'all' ||
          u.user.status == _passengerStatusFilter;
      final q = _passengerSearch.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          u.user.fullName.toLowerCase().contains(q) ||
          u.user.email.toLowerCase().contains(q) ||
          u.user.phone.toLowerCase().contains(q);
      return matchesStatus && matchesQuery;
    }).toList();

    final activeCount =
        allPassengers.where((u) => u.user.status == 'active').length;
    final verifiedIds = allPassengers
        .where((u) => u.passenger?.validIdStatus == 'verified')
        .length;
    final suspCount =
        allPassengers.where((u) => u.user.status == 'suspended').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminModuleHeader(
          title: 'Passenger Management',
          subtitle:
              'Dedicated directory for registered Tagoloan Ride passengers, wallets, and optional Valid IDs',
          trailing: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'all', label: Text('All')),
              ButtonSegment(value: 'active', label: Text('Active')),
              ButtonSegment(value: 'suspended', label: Text('Suspended')),
            ],
            selected: {_passengerStatusFilter},
            onSelectionChanged: (v) =>
                setState(() => _passengerStatusFilter = v.first),
          ),
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'Total Passengers',
              value: '${allPassengers.length}',
              icon: Icons.people_alt_rounded,
              color: BrandColors.sky,
            ),
            (
              label: 'Active Passengers',
              value: '$activeCount',
              icon: Icons.check_circle_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Verified Valid IDs',
              value: '$verifiedIds',
              icon: Icons.verified_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Suspended',
              value: '$suspCount',
              icon: Icons.block_rounded,
              color: suspCount > 0 ? BrandColors.rose : BrandColors.emerald,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Passenger Directory',
          subtitle:
              'Click any passenger row to view full profile, inspect Valid ID, edit, suspend, or delete',
          icon: Icons.person_rounded,
          countLabel: '${filtered.length} passengers',
          onRowTap: (idx) {
            if (idx < filtered.length) _openUserModal(filtered[idx]);
          },
          toolbar: SizedBox(
            width: 260,
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search passenger name, email...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _passengerSearch = v),
            ),
          ),
          emptyTitle: 'No matching passengers',
          emptySubtitle:
              'Try clearing the search query or switching the status filter.',
          columns: const [
            'Passenger',
            'Email Address',
            'Mobile',
            'Wallet & Trips',
            'Valid ID',
            'Status',
          ],
          rows: [
            for (final item in filtered)
              [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandImage(
                      url: item.user.avatarUrl,
                      width: 36,
                      height: 36,
                      borderRadius: BorderRadius.circular(10),
                      fallbackIcon: Icons.person_rounded,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.user.fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          item.user.id,
                          style: AppTheme.monoStyle(
                            fontSize: 10.5,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Text(item.user.email, style: const TextStyle(fontSize: 12.5)),
                Text(
                  item.user.phone,
                  style: AppTheme.monoStyle(fontSize: 12),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      formatPhp(item.passenger?.walletBalance ?? 0),
                      style: AppTheme.monoStyle(
                        fontSize: 12.5,
                        color: BrandColors.emerald,
                      ),
                    ),
                    Text(
                      '${item.passenger?.totalTrips ?? 0} trips · ★ ${(item.passenger?.rating ?? 5.0).toStringAsFixed(2)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                if (item.passenger?.validIdImageUrl?.isNotEmpty == true)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandImage(
                        url: item.passenger!.validIdImageUrl!,
                        width: 34,
                        height: 26,
                        borderRadius: BorderRadius.circular(6),
                        fallbackIcon: Icons.credit_card_rounded,
                      ),
                      const SizedBox(width: 6),
                      AdminPillBadge(
                        label: item.passenger!.validIdStatus,
                        color: item.passenger!.validIdStatus == 'verified'
                            ? BrandColors.emerald
                            : BrandColors.primary,
                      ),
                    ],
                  )
                else
                  Text(
                    'Optional (None)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                AdminPillBadge(label: item.user.status),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildRiders() {
    final allRiders = _users.where((u) => u.user.role == 'rider').toList();
    final filtered = allRiders.where((u) {
      final matchesStatus = _riderStatusFilter == 'all' ||
          (_riderStatusFilter == 'online'
              ? u.rider?.isOnline == true
              : u.user.status == _riderStatusFilter);
      final q = _riderSearch.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          u.user.fullName.toLowerCase().contains(q) ||
          u.user.email.toLowerCase().contains(q) ||
          u.user.phone.toLowerCase().contains(q) ||
          (u.vehicle?.plateNumber.toLowerCase().contains(q) ?? false) ||
          (u.vehicle?.makeModel.toLowerCase().contains(q) ?? false);
      return matchesStatus && matchesQuery;
    }).toList();

    final onlineCount =
        allRiders.where((u) => u.rider?.isOnline == true).length;
    final approvedCount =
        allRiders.where((u) => u.rider?.verificationStatus == 'approved').length;
    final suspCount =
        allRiders.where((u) => u.user.status == 'suspended').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminModuleHeader(
          title: 'Rider Fleet Management',
          subtitle:
              'Dedicated directory for Tagoloan motorcycle, Bao-Bao, and Motorela riders — separate from Passengers',
          trailing: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'all', label: Text('All')),
              ButtonSegment(value: 'online', label: Text('Online')),
              ButtonSegment(value: 'active', label: Text('Active')),
              ButtonSegment(value: 'suspended', label: Text('Suspended')),
            ],
            selected: {_riderStatusFilter},
            onSelectionChanged: (v) =>
                setState(() => _riderStatusFilter = v.first),
          ),
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'Total Riders',
              value: '${allRiders.length}',
              icon: Icons.two_wheeler_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Online Now',
              value: '$onlineCount',
              icon: Icons.wifi_tethering_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Approved Fleet',
              value: '$approvedCount',
              icon: Icons.verified_user_rounded,
              color: BrandColors.violet,
            ),
            (
              label: 'Suspended',
              value: '$suspCount',
              icon: Icons.block_rounded,
              color: suspCount > 0 ? BrandColors.rose : BrandColors.emerald,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Motorcycle & Fleet Riders',
          subtitle:
              'Click any rider row to view vehicle & license details, edit info, suspend, or delete',
          icon: Icons.two_wheeler_rounded,
          countLabel: '${filtered.length} riders',
          onRowTap: (idx) {
            if (idx < filtered.length) _openUserModal(filtered[idx]);
          },
          toolbar: SizedBox(
            width: 260,
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search rider, plate, vehicle...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _riderSearch = v),
            ),
          ),
          emptyTitle: 'No matching riders',
          emptySubtitle:
              'Try clearing the search query or switching the availability filter.',
          columns: const [
            'Rider',
            'Contact',
            'Vehicle & Plate',
            'Trips & Rating',
            'Verification',
            'Status',
          ],
          rows: [
            for (final item in filtered)
              [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandImage(
                      url: item.user.avatarUrl,
                      width: 36,
                      height: 36,
                      borderRadius: BorderRadius.circular(10),
                      fallbackIcon: Icons.two_wheeler_rounded,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          item.user.fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          item.rider?.isOnline == true
                              ? 'ONLINE · LIVE'
                              : 'OFFLINE',
                          style: AppTheme.monoStyle(
                            fontSize: 10.5,
                            color: item.rider?.isOnline == true
                                ? BrandColors.emerald
                                : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(item.user.email, style: const TextStyle(fontSize: 12.5)),
                    Text(
                      item.user.phone,
                      style: AppTheme.monoStyle(
                        fontSize: 11.5,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.vehicle?.makeModel.isNotEmpty == true
                          ? item.vehicle!.makeModel
                          : 'Pending Vehicle',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      item.vehicle?.plateNumber.isNotEmpty == true
                          ? '${item.vehicle!.plateNumber} · ${item.vehicle!.color}'
                          : 'No plate yet',
                      style: AppTheme.monoStyle(
                        fontSize: 11,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${item.rider?.completedTrips ?? 0} trips · ★ ${(item.rider?.rating ?? 5.0).toStringAsFixed(2)}',
                  style: AppTheme.monoStyle(fontSize: 12),
                ),
                AdminPillBadge(
                  label: item.rider?.verificationStatus ??
                      (item.user.verified ? 'approved' : 'pending'),
                ),
                AdminPillBadge(label: item.user.status),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildVerification() {
    final approvedCount = _applications
        .where((a) => a.rider.verificationStatus == 'approved')
        .length;
    final pendingCount = _applications
        .where((a) => a.rider.verificationStatus != 'approved')
        .length;
    final completeDocs = _applications
        .where((a) => a.compliance?.allRequirementsMet == true)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminModuleHeader(
          title: 'Rider Verification & Compliance',
          subtitle:
              'Validate vehicle details and all 5 required compliance documents (4-day auto-removal policy)',
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'Total Riders',
              value: '${_applications.length}',
              icon: Icons.two_wheeler_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Approved & Active',
              value: '$approvedCount',
              icon: Icons.verified_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Pending / Locked',
              value: '$pendingCount',
              icon: Icons.lock_clock_rounded,
              color: BrandColors.amber,
            ),
            (
              label: 'All 6 Docs Submitted',
              value: '$completeDocs',
              icon: Icons.fact_check_rounded,
              color: BrandColors.violet,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Rider Compliance Queue',
          subtitle:
              'Click any rider row to inspect clear photos, Valid IDs, and approve, request docs, reject, or ban.',
          icon: Icons.verified_user_rounded,
          countLabel: '${_applications.length} riders',
          minTableWidth: 1220,
          onRowTap: (idx) {
            if (idx < _applications.length) {
              _openRiderApplicationModal(_applications[idx]);
            }
          },
          emptyTitle: 'No rider applications',
          emptySubtitle: 'New rider registrations will appear here for document validation.',
          columns: const [
            'Rider Applicant',
            'Clear Photo & Valid ID',
            'Vehicle & Plate',
            'License & Gov ID',
            'Compliance Status',
            'Status',
            'Review Actions',
          ],
          rows: [
            for (final app in _applications)
              [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandImage(
                      url: app.user?.avatarUrl ?? '',
                      width: 36,
                      height: 36,
                      borderRadius: BorderRadius.circular(10),
                      fallbackIcon: Icons.person_rounded,
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          app.user?.fullName ?? app.rider.userId,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          app.user?.email ?? app.rider.userId,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
                Builder(
                  builder: (context) {
                    final faceDoc = app.documents
                        .where((d) => d.docType == 'profile_photo')
                        .firstOrNull;
                    final govDoc = app.documents
                        .where((d) => d.docType == 'government_id')
                        .firstOrNull;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: faceDoc == null
                              ? 'Clear Profile Photo missing'
                              : 'Inspect Clear Profile Photo',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: faceDoc == null
                                ? null
                                : () => showImageInspectionDialog(
                                    context,
                                    title:
                                        '${app.user?.fullName ?? 'Rider'} — Clear Face Photo',
                                    subtitle:
                                        'Status: ${faceDoc.status.toUpperCase()} · Validating automatically updates Rider avatar',
                                    imageUrl: faceDoc.fileUrl,
                                    actionButton: FilledButton.icon(
                                      onPressed: () async {
                                        final nav = Navigator.of(context);
                                        try {
                                          await widget.api
                                              .adminValidateRiderPhoto(
                                                app.rider.userId,
                                              );
                                          if (mounted) {
                                            nav.pop();
                                          }
                                          await _refreshAll();
                                          _snack(
                                            'Rider clear photo validated and automatically set as profile picture!',
                                          );
                                        } catch (e) {
                                          _snack(e.toString(), isError: true);
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.verified_user_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Validate & Set Avatar'),
                                    ),
                                  ),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: faceDoc == null
                                      ? BrandColors.rose
                                      : BrandColors.emerald,
                                  width: 1.5,
                                ),
                              ),
                              child: BrandImage(
                                url: faceDoc?.fileUrl ?? '',
                                width: 42,
                                height: 42,
                                borderRadius: BorderRadius.circular(8),
                                fallbackIcon: Icons.face_retouching_off_rounded,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: govDoc == null
                              ? 'Valid Government ID missing'
                              : 'Inspect Clear Valid Government ID',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: govDoc == null
                                ? null
                                : () => showImageInspectionDialog(
                                    context,
                                    title:
                                        '${app.user?.fullName ?? 'Rider'} — Valid Government ID',
                                    subtitle:
                                        'Ref: ${govDoc.documentNumber} (${govDoc.status.toUpperCase()})',
                                    imageUrl: govDoc.fileUrl,
                                  ),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: govDoc == null
                                      ? BrandColors.rose
                                      : BrandColors.primary,
                                  width: 1.5,
                                ),
                              ),
                              child: BrandImage(
                                url: govDoc?.fileUrl ?? '',
                                width: 42,
                                height: 42,
                                borderRadius: BorderRadius.circular(8),
                                fallbackIcon: Icons.credit_card_off_rounded,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      app.vehicle?.makeModel.isNotEmpty == true
                          ? app.vehicle!.makeModel
                          : 'Not submitted',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      app.vehicle?.plateNumber.isNotEmpty == true
                          ? '${app.vehicle!.plateNumber} · ${app.vehicle!.color}'
                          : 'Awaiting vehicle info',
                      style: AppTheme.monoStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Lic: ${app.rider.licenseNumber.isNotEmpty ? app.rider.licenseNumber : '—'}',
                      style: AppTheme.monoStyle(fontSize: 11.5),
                    ),
                    Text(
                      'ID: ${app.rider.govIdNumber.isNotEmpty ? app.rider.govIdNumber : '—'}',
                      style: AppTheme.monoStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
                if (app.compliance != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              app.compliance!.allRequirementsMet
                                  ? Icons.check_circle_rounded
                                  : Icons.timer_rounded,
                              size: 14,
                              color: app.compliance!.allRequirementsMet
                                  ? BrandColors.emerald
                                  : BrandColors.amber,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${app.compliance!.submittedDocTypes.length}/${app.compliance!.requiredDocTypes.length} Docs',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: app.compliance!.allRequirementsMet
                                    ? BrandColors.emerald
                                    : BrandColors.amber,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          app.compliance!.allRequirementsMet
                              ? 'Ready for approval'
                              : app.compliance!.remainingLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                else
                  const Text('—'),
                AdminPillBadge(label: app.rider.verificationStatus),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: (app.compliance != null &&
                              !app.compliance!.allRequirementsMet)
                          ? null
                          : () async {
                              try {
                                await widget.api.adminReviewRider(
                                  app.rider.userId,
                                  decision: 'approved',
                                  notes:
                                      'Validated & approved via Operations Suite',
                                );
                                await _refreshAll();
                                _snack(
                                  'Rider approved, unlocked & validated face photo set as profile picture!',
                                );
                              } catch (e) {
                                _snack(e.toString(), isError: true);
                              }
                            },
                      child: const Text('Approve'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await widget.api.adminReviewRider(
                          app.rider.userId,
                          decision: 'needs_documents',
                          notes:
                              'Please complete all 5 required compliance documents within 4 days.',
                        );
                        await _refreshAll();
                        _snack('Requested missing compliance documents.');
                      },
                      child: const Text('Needs Docs'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await widget.api.adminReviewRider(
                          app.rider.userId,
                          decision: 'rejected',
                          notes: 'Verification criteria not met',
                        );
                        await _refreshAll();
                        _snack('Application rejected (remains locked).');
                      },
                      child: const Text('Reject'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: BrandColors.rose,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await widget.api.adminReviewRider(
                          app.rider.userId,
                          decision: 'ban_delete',
                          notes:
                              'Banned and removed for non-compliance with rider requirements.',
                        );
                        await _refreshAll();
                        _snack('Rider banned and deleted from database.');
                      },
                      child: const Text('Ban'),
                    ),
                  ],
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildBookings() {
    final filtered = _bookings.where((b) {
      if (_bookingFilter == 'active') return b.isActive;
      if (_bookingFilter == 'completed') return b.status == 'completed';
      if (_bookingFilter == 'cancelled') return b.status == 'cancelled';
      return true;
    }).toList();

    final activeCount = _bookings.where((b) => b.isActive).length;
    final completedCount =
        _bookings.where((b) => b.status == 'completed').length;
    final cancelledCount =
        _bookings.where((b) => b.status == 'cancelled').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminModuleHeader(
          title: 'Bookings & Trip Monitor',
          subtitle: 'Real-time dispatch status, fare settlements, and trip history across Tagoloan',
          trailing: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'all', label: Text('All')),
              ButtonSegment(value: 'active', label: Text('Active')),
              ButtonSegment(value: 'completed', label: Text('Completed')),
              ButtonSegment(value: 'cancelled', label: Text('Cancelled')),
            ],
            selected: {_bookingFilter},
            onSelectionChanged: (v) => setState(() => _bookingFilter = v.first),
          ),
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'Total Bookings',
              value: '${_bookings.length}',
              icon: Icons.route_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Active Trips',
              value: '$activeCount',
              icon: Icons.directions_car_rounded,
              color: BrandColors.amber,
            ),
            (
              label: 'Completed Trips',
              value: '$completedCount',
              icon: Icons.check_circle_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Cancelled Trips',
              value: '$cancelledCount',
              icon: Icons.cancel_rounded,
              color: BrandColors.rose,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Trip Ledger',
          subtitle: 'Click any booking row to inspect full route, fare breakdown, and settlement info',
          icon: Icons.list_alt_rounded,
          countLabel: '${filtered.length} trips',
          onRowTap: (idx) {
            if (idx < filtered.length) _openBookingModal(filtered[idx]);
          },
          emptyTitle: 'No bookings in this view',
          emptySubtitle: 'Switch the status filter above to see other trips.',
          columns: const [
            'Booking ID',
            'Route (Pickup → Destination)',
            'Passenger',
            'Assigned Rider',
            'Payment',
            'Fare',
            'Status',
          ],
          rows: [
            for (final b in filtered)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      b.id,
                      style: AppTheme.monoStyle(fontSize: 11.5),
                    ),
                    Text(
                      formatAdminTimestamp(b.createdAt),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${b.pickup.name} → ${b.destination.name}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        '${b.distanceKm.toStringAsFixed(1)} km · ~${b.estimatedMinutes} min',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  b.passenger?.fullName ?? b.passengerId,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
                Text(
                  b.rider?.fullName ?? 'Unassigned',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: b.rider == null ? Colors.grey : null,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      b.paymentMethod.toUpperCase(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                    Text(
                      b.paymentStatus.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: b.paymentStatus == 'paid'
                            ? BrandColors.emerald
                            : BrandColors.amber,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Text(
                  formatPhp(b.finalFare),
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    color: BrandColors.primary,
                  ),
                ),
                AdminPillBadge(label: b.status),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildFares() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminModuleHeader(
          title: 'Fares & Vehicle Classes',
          subtitle:
              'Configure PHP dynamic pricing parameters and active vehicle tiers (broadcasts live to all apps)',
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: 'Dynamic Pricing Rules (PHP ₱)',
          subtitle: 'Base fare, distance/time rates, cancellation policy, and platform commission',
          icon: Icons.tune_rounded,
          trailing: FilledButton.icon(
            onPressed: () async {
              try {
                await widget.api.adminUpdateFareRules({
                  'baseFare': double.tryParse(_baseFareCtrl.text) ?? 3.5,
                  'perKmRate': double.tryParse(_perKmCtrl.text) ?? 1.45,
                  'perMinuteRate': double.tryParse(_perMinCtrl.text) ?? 0.2,
                  'minimumFare': double.tryParse(_minFareCtrl.text) ?? 6.0,
                  'waitingChargePerMin':
                      double.tryParse(_waitCtrl.text) ?? 0.35,
                  'cancellationFee':
                      double.tryParse(_cancelFeeCtrl.text) ?? 3.0,
                  'freeCancelWindowSec':
                      int.tryParse(_freeCancelCtrl.text) ?? 120,
                  'platformCommissionPct':
                      double.tryParse(_commissionCtrl.text) ?? 18.0,
                });
                widget.onConfigChanged();
                await _refreshAll();
                _snack('Fare rules updated and broadcast!');
              } catch (e) {
                _snack(e.toString(), isError: true);
              }
            },
            icon: const Icon(Icons.save_rounded, size: 17),
            label: const Text('Save Fare Rules'),
          ),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _numField('Base Fare (₱)', _baseFareCtrl),
              _numField('Per Km Rate (₱)', _perKmCtrl),
              _numField('Per Minute Rate (₱)', _perMinCtrl),
              _numField('Minimum Fare (₱)', _minFareCtrl),
              _numField('Waiting / Min (₱)', _waitCtrl),
              _numField('Cancellation Fee (₱)', _cancelFeeCtrl),
              _numField('Free Cancel Window (sec)', _freeCancelCtrl),
              _numField('Platform Commission (%)', _commissionCtrl),
            ],
          ),
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Ride Categories',
          subtitle: 'Click any vehicle class row to edit multipliers, capacity, or toggle availability',
          icon: Icons.commute_rounded,
          countLabel: '${_categoriesDraft.length} classes',
          onRowTap: (idx) {
            if (idx < _categoriesDraft.length) _openCategoryModal(idx);
          },
          toolbar: FilledButton.icon(
            onPressed: () async {
              await widget.api.adminUpdateCategories(_categoriesDraft);
              widget.onConfigChanged();
              await _refreshAll();
              _snack('Ride categories saved!');
            },
            icon: const Icon(Icons.check_rounded, size: 17),
            label: const Text('Save Categories'),
          ),
          columns: const [
            'Vehicle Class',
            'Code',
            'Base Multiplier',
            'Per-Km Multiplier',
            'Max Passengers',
            'Status',
            'Enabled',
          ],
          rows: [
            for (int i = 0; i < _categoriesDraft.length; i++)
              [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandImage(
                      url: _categoriesDraft[i].defaultImageUrl,
                      width: 48,
                      height: 32,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _categoriesDraft[i].name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                Text(
                  _categoriesDraft[i].slug.toUpperCase(),
                  style: AppTheme.monoStyle(fontSize: 11.5),
                ),
                Text(
                  '${_categoriesDraft[i].baseFareMultiplier}x',
                  style: AppTheme.monoStyle(fontSize: 12.5),
                ),
                Text(
                  '${_categoriesDraft[i].perKmMultiplier}x',
                  style: AppTheme.monoStyle(fontSize: 12.5),
                ),
                Text('${_categoriesDraft[i].maxPassengers} pax'),
                AdminPillBadge(
                  label: _categoriesDraft[i].active ? 'Active' : 'Disabled',
                  color: _categoriesDraft[i].active
                      ? BrandColors.emerald
                      : Colors.grey,
                ),
                Switch(
                  value: _categoriesDraft[i].active,
                  onChanged: (v) {
                    setState(() {
                      _categoriesDraft[i] = _categoriesDraft[i].copyWith(
                        active: v,
                      );
                    });
                  },
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _numField(String label, TextEditingController ctrl) {
    return SizedBox(
      width: 220,
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  Widget _buildFinances() {
    final paidSum = _payments
        .where((p) => p.status == 'paid')
        .fold<double>(0, (s, p) => s + p.amount);
    final refundSum = _payments
        .where((p) => p.status == 'refunded')
        .fold<double>(0, (s, p) => s + p.amount);
    final gcashTopups = _payments
        .where((p) => p.type == 'wallet_topup')
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminModuleHeader(
          title: 'Finances & Automated GCash Settlements',
          subtitle:
              'Real-money GCash receipts are scanned and verified automatically by the system; audit every receipt, settlement, and ledger entry below',
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'Auto-Verified GCash',
              value: '${gcashTopups.where((p) => p.status == 'paid').length}',
              icon: Icons.verified_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Settled Payments',
              value: formatPhp(paidSum),
              icon: Icons.payments_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Refunded Volume',
              value: formatPhp(refundSum),
              icon: Icons.replay_rounded,
              color: BrandColors.violet,
            ),
            (
              label: 'Ledger Entries',
              value: '${_transactions.length}',
              icon: Icons.account_balance_wallet_rounded,
              color: BrandColors.sky,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Automated GCash Top-Up Verification Log',
          subtitle:
              'Every GCash receipt is scanned automatically for Ref #, Peso amount, recipient match, and duplicate replay — no manual approval needed',
          icon: Icons.verified_user_rounded,
          countLabel:
              '${gcashTopups.where((p) => p.status == 'paid').length} verified / ${gcashTopups.length} total',
          minRowHeight: 62,
          maxRowHeight: 92,
          onRowTap: (idx) {
            if (idx < gcashTopups.length) {
              _openGcashTopupReviewModal(gcashTopups[idx]);
            }
          },
          emptyTitle: 'No GCash top-up requests yet',
          emptySubtitle:
              'When passengers submit a real GCash transfer receipt, it will appear here in real time.',
          columns: const [
            'Receipt #',
            'Passenger & Sender',
            'GCash Ref #',
            'Claimed Amount',
            'Status',
            'Submitted',
          ],
          rows: [
            for (final p in gcashTopups)
              [
                Text(
                  p.receiptNumber,
                  style: AppTheme.monoStyle(fontSize: 12),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      p.gcashSenderName ?? p.userId,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      p.gcashSenderNumber ?? p.userId,
                      style: AppTheme.monoStyle(
                        fontSize: 11,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
                Text(
                  p.gcashReferenceNumber ?? p.gatewayReference ?? '—',
                  style: AppTheme.monoStyle(
                    fontSize: 12,
                    color: BrandColors.primary,
                  ),
                ),
                Text(
                  formatPhp(p.amount),
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    color: BrandColors.emerald,
                  ),
                ),
                AdminPillBadge(label: p.status),
                Text(
                  formatAdminTimestamp(p.createdAt),
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
              ],
          ],
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Payments & Refund Queue',
          subtitle: 'Click any payment row to view receipt details or issue an instant refund',
          icon: Icons.receipt_long_rounded,
          countLabel: '${_payments.length} receipts',
          onRowTap: (idx) {
            if (idx < _payments.length) _openPaymentModal(_payments[idx]);
          },
          emptyTitle: 'No payment records yet',
          emptySubtitle: 'Completed rides and wallet top-ups will appear here.',
          columns: const [
            'Receipt #',
            'Type',
            'Method',
            'Account ID',
            'Amount',
            'Status',
            'Action',
          ],
          rows: [
            for (final p in _payments)
              [
                Text(
                  p.receiptNumber,
                  style: AppTheme.monoStyle(fontSize: 12.5),
                ),
                Text(
                  p.type.replaceAll('_', ' ').toUpperCase(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                AdminPillBadge(
                  label: p.method,
                  color: BrandColors.primary,
                ),
                Text(
                  p.userId,
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
                Text(
                  formatPhp(p.amount),
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    color: BrandColors.emerald,
                  ),
                ),
                AdminPillBadge(label: p.status),
                if (p.status == 'paid')
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BrandColors.rose,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () async {
                      await widget.api.adminRefundPayment(p.id);
                      await _refreshAll();
                      _snack('Payment refunded.');
                    },
                    child: const Text('Refund'),
                  )
                else
                  Text('—', style: Theme.of(context).textTheme.bodySmall),
              ],
          ],
        ),
        const SizedBox(height: 18),
        AdminDataTableCard(
          title: 'Platform Ledger',
          subtitle: 'Latest 30 platform credit and debit entries · Click any row for full details',
          icon: Icons.account_balance_rounded,
          countLabel: '${_transactions.length} total',
          onRowTap: (idx) {
            final shown = _transactions.take(30).toList();
            if (idx < shown.length) _openTransactionModal(shown[idx]);
          },
          emptyTitle: 'No ledger entries',
          emptySubtitle: 'Financial debits and credits are recorded automatically.',
          columns: const [
            'Timestamp',
            'Category',
            'Description',
            'Direction',
            'Amount',
          ],
          rows: [
            for (final t in _transactions.take(30))
              [
                Text(
                  formatAdminTimestamp(t.createdAt),
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
                AdminPillBadge(
                  label: t.category,
                  color: BrandColors.primary,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Text(
                    t.description,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                AdminPillBadge(label: t.direction),
                Text(
                  '${t.direction == 'credit' ? '+' : '-'}${formatPhp(t.amount)}',
                  style: AppTheme.monoStyle(
                    fontSize: 12.5,
                    color: t.direction == 'credit'
                        ? BrandColors.emerald
                        : BrandColors.rose,
                  ),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildSupport() {
    final openCount = _tickets.where((t) => t.status == 'open').length;
    final invCount = _tickets.where((t) => t.status == 'investigating').length;
    final resCount = _tickets.where((t) => t.status == 'resolved').length;
    final fbOv = _feedbackOverview;
    final allFeedback = fbOv?.feedback ?? const <UserFeedbackModel>[];
    final filteredFeedback = allFeedback.where((f) {
      if (_feedbackRoleFilter != 'all' && f.userRole != _feedbackRoleFilter) {
        return false;
      }
      if (_feedbackCategoryFilter != 'all' &&
          f.category != _feedbackCategoryFilter) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminModuleHeader(
          title: 'Customer Service, Feedback & Data Gathering',
          subtitle:
              'Review authenticated Passenger & Rider comments, app upgrade requests, and safety tickets',
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'User Feedback',
              value: '${fbOv?.total ?? 0}',
              icon: Icons.forum_rounded,
              color: BrandColors.violet,
            ),
            (
              label: 'App Upgrade Ideas',
              value: '${fbOv?.upgradeRequestsCount ?? 0}',
              icon: Icons.auto_awesome_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Avg App Rating',
              value: (fbOv?.total ?? 0) > 0
                  ? '★ ${fbOv!.avgRating.toStringAsFixed(1)}'
                  : '—',
              icon: Icons.star_rounded,
              color: BrandColors.amber,
            ),
            (
              label: 'Open / Needs Reply',
              value: '${(fbOv?.openCount ?? 0) + openCount}',
              icon: Icons.mark_chat_unread_rounded,
              color: ((fbOv?.openCount ?? 0) + openCount) > 0
                  ? BrandColors.rose
                  : BrandColors.emerald,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Customer Service Comments & App Upgrade Requests',
          subtitle:
              'Submitted strictly by signed-in Passengers & Riders — click any row to inspect & reply',
          icon: Icons.rate_review_rounded,
          countLabel: '${filteredFeedback.length} entries',
          minRowHeight: 62,
          maxRowHeight: 96,
          toolbar: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('All')),
                  ButtonSegment(value: 'passenger', label: Text('Passengers')),
                  ButtonSegment(value: 'rider', label: Text('Riders')),
                ],
                selected: {_feedbackRoleFilter},
                onSelectionChanged: (s) =>
                    setState(() => _feedbackRoleFilter = s.first),
              ),
              DropdownButton<String>(
                value: _feedbackCategoryFilter,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All Topics')),
                  DropdownMenuItem(
                    value: 'app_upgrade',
                    child: Text('App Upgrades'),
                  ),
                  DropdownMenuItem(
                    value: 'customer_service',
                    child: Text('Customer Service'),
                  ),
                  DropdownMenuItem(
                    value: 'bug_report',
                    child: Text('Bug Reports'),
                  ),
                  DropdownMenuItem(
                    value: 'service_feedback',
                    child: Text('Service Feedback'),
                  ),
                  DropdownMenuItem(value: 'safety', child: Text('Safety')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _feedbackCategoryFilter = v);
                },
              ),
            ],
          ),
          onRowTap: (idx) {
            if (idx < filteredFeedback.length) {
              _openFeedbackModal(filteredFeedback[idx]);
            }
          },
          emptyTitle: 'No user feedback collected yet',
          emptySubtitle:
              'Comments and app upgrade requests submitted by signed-in Passengers and Riders will appear here.',
          columns: const [
            'User & Role',
            'Topic & Rating',
            'Subject & Comment',
            'Status',
            'Submitted',
          ],
          rows: [
            for (final fb in filteredFeedback)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      fb.userName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      '${fb.userRole.toUpperCase()} · ${fb.userEmail}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AdminPillBadge(
                      label: fb.categoryLabel,
                      color: fb.category == 'app_upgrade'
                          ? BrandColors.violet
                          : BrandColors.primary,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '★ ${fb.rating}/5 · ${fb.priority.toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: BrandColors.amber,
                      ),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        fb.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                      Text(
                        fb.comment,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AdminPillBadge(label: fb.status),
                Text(
                  formatAdminTimestamp(fb.createdAt),
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
              ],
          ],
        ),
        const SizedBox(height: 20),
        AdminSummaryStrip(
          items: [
            (
              label: 'Safety Tickets',
              value: '${_tickets.length}',
              icon: Icons.support_agent_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Open / Urgent',
              value: '$openCount',
              icon: Icons.warning_amber_rounded,
              color: openCount > 0 ? BrandColors.rose : BrandColors.emerald,
            ),
            (
              label: 'Investigating',
              value: '$invCount',
              icon: Icons.manage_search_rounded,
              color: BrandColors.amber,
            ),
            (
              label: 'Resolved',
              value: '$resCount',
              icon: Icons.check_circle_rounded,
              color: BrandColors.emerald,
            ),
          ],
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'Incident & Support Tickets',
          subtitle: 'Click any ticket row to read the full report and mark Investigating or Resolved',
          icon: Icons.shield_rounded,
          countLabel: '${_tickets.length} tickets',
          minRowHeight: 62,
          maxRowHeight: 92,
          onRowTap: (idx) {
            if (idx < _tickets.length) _openTicketModal(_tickets[idx]);
          },
          emptyTitle: 'No support tickets filed',
          emptySubtitle: 'All passenger and rider safety reports will show up here.',
          columns: const [
            'Category',
            'Subject & Description',
            'Reported By',
            'Booking Ref',
            'Status',
            'Actions',
          ],
          rows: [
            for (final t in _tickets)
              [
                AdminPillBadge(
                  label: t.category,
                  color: t.category == 'sos'
                      ? BrandColors.rose
                      : BrandColors.primary,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        t.subject,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        t.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Text(
                  t.userId,
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
                Text(
                  t.bookingId ?? '—',
                  style: AppTheme.monoStyle(fontSize: 11.5),
                ),
                AdminPillBadge(label: t.status),
                Wrap(
                  spacing: 6,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: t.status == 'investigating'
                          ? null
                          : () async {
                              await widget.api.adminUpdateTicket(
                                t.id,
                                status: 'investigating',
                                resolutionNotes: 'Assigned to ops specialist',
                              );
                              await _refreshAll();
                            },
                      child: const Text('Investigate'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: t.status == 'resolved'
                          ? null
                          : () async {
                              await widget.api.adminUpdateTicket(
                                t.id,
                                status: 'resolved',
                                resolutionNotes: 'Resolved via Operations Suite',
                              );
                              await _refreshAll();
                            },
                      child: const Text('Resolve'),
                    ),
                  ],
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildAuditLogs() {
    final q = _auditSearch.trim().toLowerCase();
    final filtered = _auditLogs.where((l) {
      if (q.isEmpty) return true;
      return l.action.toLowerCase().contains(q) ||
          l.actorName.toLowerCase().contains(q) ||
          l.details.toLowerCase().contains(q) ||
          l.targetType.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminModuleHeader(
          title: 'Audit Trail',
          subtitle: 'Immutable chronological record of platform actions, verifications, and reward awards',
        ),
        const SizedBox(height: 16),
        AdminDataTableCard(
          title: 'System Activity Log',
          subtitle: 'Click any audit event row to view full immutable details',
          icon: Icons.receipt_long_rounded,
          countLabel: '${filtered.length} events',
          onRowTap: (idx) {
            final shown = filtered.take(80).toList();
            if (idx < shown.length) _openAuditLogModal(shown[idx]);
          },
          toolbar: SizedBox(
            width: 290,
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Filter audit events...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _auditSearch = v),
            ),
          ),
          emptyTitle: 'No audit events match',
          emptySubtitle: 'Adjust the search filter to view recorded platform activity.',
          columns: const [
            'Timestamp',
            'Action',
            'Actor',
            'Target',
            'Details',
          ],
          rows: [
            for (final log in filtered.take(80))
              [
                Text(
                  formatAdminTimestamp(log.createdAt),
                  style: AppTheme.monoStyle(fontSize: 11.5, color: Colors.grey),
                ),
                AdminPillBadge(
                  label: log.action,
                  color: BrandColors.primary,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      log.actorName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      log.actorRole.toUpperCase(),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                Text(
                  '${log.targetType} (${log.targetId})',
                  style: AppTheme.monoStyle(fontSize: 11.5),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Text(
                    log.details,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
          ],
        ),
      ],
    );
  }

  Widget _buildSettings() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminModuleHeader(
          title: 'System Settings',
          subtitle: 'Manage platform identity, service areas, emergency contacts, and automation switches',
          trailing: FilledButton.icon(
            onPressed: () async {
              try {
                await widget.api.adminUpdateSettings({
                  'platformName': _platformNameCtrl.text.trim(),
                  'operatingAreas': _areasCtrl.text
                      .split(',')
                      .map((s) => s.trim())
                      .where((s) => s.isNotEmpty)
                      .toList(),
                  'supportEmail': _supportEmailCtrl.text.trim(),
                  'supportPhone': _supportPhoneCtrl.text.trim(),
                  'emergencyHotline': _hotlineCtrl.text.trim(),
                  'notificationsEnabled': _notifEnabled,
                  'autoAssignEnabled': _autoAssignEnabled,
                  'gcashMerchant': {
                    'accountName': _gcashAccountNameCtrl.text.trim(),
                    'mobileNumber': _gcashMobileCtrl.text.trim(),
                    'qrImageUrl': _gcashQrUrl,
                    'instructions': _gcashInstructionsCtrl.text.trim(),
                  },
                });
                widget.onConfigChanged();
                await _refreshAll();
                _snack('System settings saved!');
              } catch (e) {
                _snack(e.toString(), isError: true);
              }
            },
            icon: const Icon(Icons.save_rounded, size: 17),
            label: const Text('Save All Settings'),
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoCols = constraints.maxWidth >= 820;
            final brandPanel = AdminSurfacePanel(
              title: 'Platform Identity & Operating Zones',
              subtitle: 'Displayed across Passenger and Rider portals',
              icon: Icons.public_rounded,
              child: Column(
                children: [
                  TextField(
                    controller: _platformNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Platform Name',
                      prefixIcon: Icon(Icons.business_rounded, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _areasCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Operating Areas (comma-separated)',
                      prefixIcon: Icon(Icons.map_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            );
            final contactsPanel = AdminSurfacePanel(
              title: 'Support & Emergency Contacts',
              subtitle: 'Used for passenger SOS and rider helpdesk routing',
              icon: Icons.contact_phone_rounded,
              child: Column(
                children: [
                  TextField(
                    controller: _supportEmailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Support Email',
                      prefixIcon: Icon(Icons.email_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _supportPhoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Support Phone',
                      prefixIcon: Icon(Icons.phone_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _hotlineCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Emergency Hotline',
                      prefixIcon: Icon(Icons.emergency_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            );
            if (twoCols) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: brandPanel),
                  const SizedBox(width: 16),
                  Expanded(child: contactsPanel),
                ],
              );
            }
            return Column(
              children: [
                brandPanel,
                const SizedBox(height: 16),
                contactsPanel,
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: 'Automation & Dispatch Controls',
          subtitle: 'Real-time notification delivery and nearest-rider auto-assignment',
          icon: Icons.auto_mode_rounded,
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _notifEnabled,
                onChanged: (v) => setState(() => _notifEnabled = v),
                title: const Text(
                  'Platform Notifications Enabled',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Send automated trip status, compliance, and gamification milestone alerts',
                ),
              ),
              const Divider(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _autoAssignEnabled,
                onChanged: (v) => setState(() => _autoAssignEnabled = v),
                title: const Text(
                  'Auto-Assign Preferred / Nearest Rider',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Automatically route incoming bookings to the nearest verified online rider',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: '1-Tap GCash Checkout Gateway (PayMongo · Mobile-Game Style)',
          subtitle:
              'Opens GCash directly with real-time low-balance detection & instant guaranteed credit — configure PAYMONGO_SECRET_KEY in Railway Variables',
          icon: Icons.bolt_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      (widget.config.gcashGateway?.configured == true
                              ? BrandColors.emerald
                              : BrandColors.amber)
                          .withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color:
                        (widget.config.gcashGateway?.configured == true
                                ? BrandColors.emerald
                                : BrandColors.amber)
                            .withValues(alpha: 0.32),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.config.gcashGateway?.configured == true
                          ? Icons.verified_rounded
                          : Icons.settings_ethernet_rounded,
                      color: widget.config.gcashGateway?.configured == true
                          ? BrandColors.emerald
                          : BrandColors.amber,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.config.gcashGateway?.isLive == true
                                ? 'LIVE REAL-MONEY GCASH CHECKOUT ACTIVE'
                                : (widget.config.gcashGateway?.isTest == true
                                      ? 'PAYMONGO SANDBOX (TEST MODE) ACTIVE'
                                      : 'NOT CONNECTED YET — ADD PAYMONGO_SECRET_KEY IN RAILWAY'),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color:
                                  widget.config.gcashGateway?.configured == true
                                  ? BrandColors.emerald
                                  : BrandColors.amber,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Webhook Endpoint: ${widget.api.baseUrl}/api/webhooks/paymongo',
                            style: AppTheme.monoStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: '${widget.api.baseUrl}/api/webhooks/paymongo',
                          ),
                        );
                        _snack('Copied PayMongo Webhook URL!');
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('Copy Webhook'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: 'Official GCash Receiving Account (Backup Reference)',
          subtitle:
              'Displayed inside the Passenger E-Wallet so passengers send real money directly to your GCash',
          icon: Icons.qr_code_2_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _gcashAccountNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'GCash Account Name',
                        prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _gcashMobileCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 11,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(11),
                      ],
                      decoration: const InputDecoration(
                        labelText: '11-Digit GCash Number',
                        counterText: '',
                        prefixIcon: Icon(Icons.phone_android_rounded, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _gcashInstructionsCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Top-Up Instructions for Passengers',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_gcashQrUrl.isNotEmpty) ...[
                    GestureDetector(
                      onTap: () => showImageInspectionDialog(
                        context,
                        title: 'Official GCash QR Code',
                        subtitle:
                            '${_gcashAccountNameCtrl.text} · ${_gcashMobileCtrl.text}',
                        imageUrl: _gcashQrUrl,
                      ),
                      child: BrandImage(
                        url: _gcashQrUrl,
                        width: 68,
                        height: 68,
                        borderRadius: BorderRadius.circular(12),
                        fallbackIcon: Icons.qr_code_2_rounded,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _uploadingGcashQr
                          ? null
                          : () async {
                              setState(() => _uploadingGcashQr = true);
                              try {
                                final url = await pickAndUploadClearPhoto(
                                  api: widget.api,
                                  purpose: 'gcash_qr',
                                );
                                if (url != null && url.isNotEmpty && mounted) {
                                  setState(() => _gcashQrUrl = url);
                                  _snack(
                                    'GCash QR uploaded! Click "Save All Settings" to publish to all mobile phones.',
                                  );
                                }
                              } catch (e) {
                                _snack(e.toString(), isError: true);
                              } finally {
                                if (mounted) {
                                  setState(() => _uploadingGcashQr = false);
                                }
                              }
                            },
                      icon: _uploadingGcashQr
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_rounded, size: 17),
                      label: Text(
                        _gcashQrUrl.isEmpty
                            ? 'Upload Official GCash QR Code Image'
                            : 'Replace GCash QR Code Image',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminSurfacePanel(
          title: 'Mobile App Release & Force Update',
          subtitle:
              'Push mandatory APK updates to all installed Passenger & Rider Android phones',
          icon: Icons.system_update_rounded,
          trailing: FilledButton.icon(
            onPressed: () async {
              try {
                final updated = await widget.api.adminUpdateAppRelease(
                  latestVersion: _releaseVersionCtrl.text.trim(),
                  minSupportedVersion: _releaseMinVersionCtrl.text.trim(),
                  buildNumber:
                      int.tryParse(_releaseBuildCtrl.text.trim()) ?? 1,
                  minBuildNumber:
                      int.tryParse(_releaseMinBuildCtrl.text.trim()) ?? 1,
                  forceUpdate: _releaseForceUpdate,
                  releaseNotes: _releaseNotesCtrl.text.trim(),
                  apkDownloadUrl: _releaseApkUrlCtrl.text.trim(),
                );
                setState(() => _appRelease = updated);
                widget.onConfigChanged();
                _snack(
                  'Mobile release v${updated.latestVersion} (Build ${updated.buildNumber}) published & broadcast!',
                );
              } catch (e) {
                _snack(e.toString(), isError: true);
              }
            },
            icon: const Icon(Icons.publish_rounded, size: 17),
            label: const Text('Publish Update'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_appRelease != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      AdminPillBadge(
                        label: _appRelease!.apkAvailable
                            ? 'APK Ready (${_appRelease!.apkSizeMb.toStringAsFixed(1)} MB)'
                            : 'APK Pending Upload',
                        color: _appRelease!.apkAvailable
                            ? BrandColors.emerald
                            : BrandColors.amber,
                      ),
                      AdminPillBadge(
                        label:
                            'Live: v${_appRelease!.latestVersion}+${_appRelease!.buildNumber}',
                        color: BrandColors.primary,
                      ),
                      AdminPillBadge(
                        label: _appRelease!.forceUpdate
                            ? 'Force Update ON'
                            : 'Optional Update',
                        color: _appRelease!.forceUpdate
                            ? BrandColors.rose
                            : Colors.blueGrey,
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _releaseVersionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Latest Version (e.g. 1.0.1)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _releaseBuildCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Latest Build #',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _releaseMinVersionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Min Supported Version',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _releaseMinBuildCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Min Required Build #',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _releaseApkUrlCtrl,
                decoration: const InputDecoration(
                  labelText: 'APK Download URL',
                  hintText: '/downloads/TagoloanRides-latest.apk',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _releaseNotesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Release Notes shown to mobile users',
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _releaseForceUpdate,
                onChanged: (v) => setState(() => _releaseForceUpdate = v),
                title: const Text(
                  'Enforce Mandatory Force Update',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Block older mobile builds immediately until they download and install the latest APK',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==================== MODERN ANIMATED RECORD MODALS ====================

  void _openGcashTopupReviewModal(PaymentRecord p) {
    final isPending =
        p.status == 'pending_verification' || p.status == 'pending_gateway';
    Widget? receiptPreview;
    if (p.proofImageUrl != null && p.proofImageUrl!.isNotEmpty) {
      receiptPreview = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SUBMITTED GCASH RECEIPT SCREENSHOT (TAP TO ZOOM)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showImageInspectionDialog(
              context,
              title: 'GCash Receipt · Ref #${p.gcashReferenceNumber ?? p.receiptNumber}',
              subtitle:
                  'Claimed ${formatPhp(p.amount)} from ${p.gcashSenderName ?? p.userId}',
              imageUrl: p.proofImageUrl!,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BrandImage(
                url: p.proofImageUrl!,
                width: double.infinity,
                height: 200,
                borderRadius: BorderRadius.circular(14),
                fallbackIcon: Icons.receipt_long_rounded,
              ),
            ),
          ),
        ],
      );
    }

    showAdminRecordModal(
      context,
      title: 'GCash Top-Up · ${formatPhp(p.amount)}',
      subtitle: 'Ref #${p.gcashReferenceNumber ?? p.receiptNumber}',
      statusBadge: p.status,
      icon: Icons.account_balance_wallet_rounded,
      accentColor: const Color(0xFF007DFE),
      fields: [
        AdminDetailField(
          label: 'Receipt #',
          value: p.receiptNumber,
          monospace: true,
        ),
        AdminDetailField(
          label: 'GCash Reference #',
          value: p.gcashReferenceNumber ?? p.gatewayReference ?? '—',
          monospace: true,
          valueColor: BrandColors.primary,
        ),
        AdminDetailField(
          label: 'Sender Name',
          value: p.gcashSenderName ?? p.userId,
        ),
        AdminDetailField(
          label: 'Sender GCash #',
          value: p.gcashSenderNumber ?? '—',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Claimed Amount',
          value: formatPhp(p.amount),
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(
          label: 'Submitted At',
          value: formatAdminTimestamp(p.createdAt),
          monospace: true,
        ),
        if (p.verifiedBy != null && p.verifiedBy!.isNotEmpty)
          AdminDetailField(
            label: 'Verified By',
            value: p.verifiedBy!,
          ),
        if (p.verificationSummary != null && p.verificationSummary!.isNotEmpty)
          AdminDetailField(
            label: 'Automated Scan Summary',
            value: p.verificationSummary!,
            fullWidth: true,
          ),
        if (p.rejectionReason != null && p.rejectionReason!.isNotEmpty)
          AdminDetailField(
            label: 'Rejection Reason',
            value: p.rejectionReason!,
            valueColor: BrandColors.rose,
            fullWidth: true,
          ),
      ],
      customBody: receiptPreview,
      actions: [
        if (isPending)
          AdminModalAction(
            label: 'Confirm Real Money & Credit',
            icon: Icons.verified_rounded,
            tone: AdminModalActionTone.success,
            onPressed: () async {
              await _openApproveGcashDialog(p);
            },
          ),
        if (isPending)
          AdminModalAction(
            label: 'Reject (Not Received)',
            icon: Icons.cancel_rounded,
            tone: AdminModalActionTone.danger,
            onPressed: () async {
              await _openRejectGcashDialog(p);
            },
          ),
      ],
    );
  }

  Future<void> _openApproveGcashDialog(PaymentRecord p) async {
    final amtCtrl = TextEditingController(text: p.amount.toStringAsFixed(2));
    try {
      final ok = await showModernCrudModal<bool>(
        context,
        title: 'Confirm Real GCash Payment',
        subtitle:
            'Verify Ref #${p.gcashReferenceNumber ?? p.receiptNumber} in your GCash app before crediting',
        icon: Icons.verified_rounded,
        accentColor: BrandColors.emerald,
        primaryLabel: 'Approve & Credit Wallet',
        primaryIcon: Icons.check_circle_rounded,
        primaryColor: BrandColors.emerald,
        onPrimary: (_) async {
          final verifiedAmt = double.tryParse(amtCtrl.text.trim()) ?? p.amount;
          await widget.api.adminReviewGcashTopup(
            p.id,
            decision: 'approved',
            verifiedAmount: verifiedAmt,
          );
          return true;
        },
        bodyBuilder: (_, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Exact Verified Amount Received in GCash (₱)',
                prefixIcon: Icon(LucideIcons.philippinePeso, size: 18),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Once approved, the passenger wallet updates automatically in real time.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      );
      if (ok == true) {
        await _refreshAll();
        _snack('GCash top-up verified and credited in real time!');
      }
    } finally {
      amtCtrl.dispose();
    }
  }

  Future<void> _openRejectGcashDialog(PaymentRecord p) async {
    final reasonCtrl = TextEditingController(
      text: 'GCash transfer not found in receiving account or unclear receipt.',
    );
    try {
      final ok = await showModernCrudModal<bool>(
        context,
        title: 'Reject GCash Top-Up',
        subtitle: 'Ref #${p.gcashReferenceNumber ?? p.receiptNumber}',
        icon: Icons.cancel_rounded,
        accentColor: BrandColors.rose,
        primaryLabel: 'Reject Request',
        primaryIcon: Icons.block_rounded,
        primaryColor: BrandColors.rose,
        onPrimary: (_) async {
          await widget.api.adminReviewGcashTopup(
            p.id,
            decision: 'rejected',
            notes: reasonCtrl.text.trim(),
          );
          return true;
        },
        bodyBuilder: (_, _) => TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Reason shown to passenger',
          ),
        ),
      );
      if (ok == true) {
        await _refreshAll();
        _snack('GCash top-up rejected; wallet remains unchanged.');
      }
    } finally {
      reasonCtrl.dispose();
    }
  }

  void _openFeedbackModal(UserFeedbackModel fb) {
    showAdminRecordModal(
      context,
      title: fb.subject,
      subtitle: '${fb.userName} (${fb.userRole.toUpperCase()}) · ${fb.categoryLabel}',
      statusBadge: fb.status,
      icon: Icons.rate_review_rounded,
      accentColor: BrandColors.violet,
      fields: [
        AdminDetailField(label: 'Account Name', value: fb.userName),
        AdminDetailField(label: 'Role', value: fb.userRole.toUpperCase()),
        AdminDetailField(label: 'Email', value: fb.userEmail),
        AdminDetailField(label: 'Phone', value: fb.userPhone, monospace: true),
        AdminDetailField(
          label: 'App Experience Rating',
          value: '★ ${fb.rating} / 5',
          valueColor: BrandColors.amber,
        ),
        AdminDetailField(
          label: 'Urgency & App Version',
          value: '${fb.priority.toUpperCase()} · v${fb.appVersion ?? '1.0.0'}',
        ),
        AdminDetailField(
          label: 'User Comment',
          value: fb.comment,
          fullWidth: true,
        ),
        if (fb.desiredFeature != null && fb.desiredFeature!.isNotEmpty)
          AdminDetailField(
            label: 'Requested App Upgrade',
            value: fb.desiredFeature!,
            valueColor: BrandColors.violet,
            fullWidth: true,
          ),
        if (fb.adminReply != null && fb.adminReply!.isNotEmpty)
          AdminDetailField(
            label: 'Current Admin Reply (${fb.repliedBy ?? 'Admin'})',
            value: fb.adminReply!,
            valueColor: BrandColors.emerald,
            fullWidth: true,
          ),
      ],
      actions: [
        AdminModalAction(
          label: 'Reply & Update Status',
          icon: Icons.reply_rounded,
          tone: AdminModalActionTone.primary,
          onPressed: () async {
            await _openFeedbackReplyDialog(fb);
          },
        ),
        if (fb.status != 'planned')
          AdminModalAction(
            label: 'Mark Planned',
            icon: Icons.event_available_rounded,
            tone: AdminModalActionTone.warning,
            onPressed: () async {
              await widget.api.adminReplyFeedback(fb.id, status: 'planned');
              await _refreshAll();
              _snack('Marked upgrade request as PLANNED.');
            },
          ),
        if (fb.status != 'resolved')
          AdminModalAction(
            label: 'Mark Resolved',
            icon: Icons.check_circle_rounded,
            tone: AdminModalActionTone.success,
            onPressed: () async {
              await widget.api.adminReplyFeedback(fb.id, status: 'resolved');
              await _refreshAll();
              _snack('Marked feedback as RESOLVED.');
            },
          ),
      ],
    );
  }

  Future<void> _openFeedbackReplyDialog(UserFeedbackModel fb) async {
    final replyCtrl = TextEditingController(text: fb.adminReply ?? '');
    String status = fb.status == 'open' ? 'reviewing' : fb.status;
    try {
      final saved = await showModernCrudModal<bool>(
        context,
        title: 'Reply to ${fb.userName}',
        subtitle: fb.subject,
        icon: Icons.reply_rounded,
        accentColor: BrandColors.violet,
        primaryLabel: 'Send Reply',
        primaryIcon: Icons.send_rounded,
        onPrimary: (setModalState) async {
          await widget.api.adminReplyFeedback(
            fb.id,
            status: status,
            adminReply: replyCtrl.text.trim(),
          );
          return true;
        },
        bodyBuilder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Feedback Status'),
              items: const [
                DropdownMenuItem(value: 'open', child: Text('Open')),
                DropdownMenuItem(value: 'reviewing', child: Text('Reviewing')),
                DropdownMenuItem(
                  value: 'planned',
                  child: Text('Planned for Next App Upgrade'),
                ),
                DropdownMenuItem(
                  value: 'implemented',
                  child: Text('Implemented in Update'),
                ),
                DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
              ],
              onChanged: (v) {
                if (v != null) setModalState(() => status = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: replyCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Official Support Reply (sent directly to user)',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      );
      if (saved == true) {
        await _refreshAll();
        _snack('Reply sent to ${fb.userName}!');
      }
    } finally {
      replyCtrl.dispose();
    }
  }

  void _openLiveTxModal(LiveTransactionSnapshot tx) {
    showAdminRecordModal(
      context,
      title: tx.riderName ?? 'Assigning Rider',
      subtitle: 'Live Trip Telemetry · ${tx.bookingId}',
      statusBadge: tx.status,
      icon: Icons.directions_car_rounded,
      accentColor: BrandColors.primary,
      fields: [
        AdminDetailField(label: 'Passenger', value: tx.passengerName),
        AdminDetailField(
          label: 'Vehicle & Plate',
          value: '${tx.vehicleModel} (${tx.plateNumber})',
        ),
        AdminDetailField(
          label: 'Pickup Location',
          value: tx.pickup.name,
          fullWidth: true,
        ),
        AdminDetailField(
          label: 'Destination',
          value: tx.destination.name,
          fullWidth: true,
        ),
        AdminDetailField(
          label: 'Live Speed / Progress',
          value: '${tx.speedKmh.round()} km/h · ${(tx.progress * 100).round()}%',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Trip Fare',
          value: formatPhp(tx.finalFare),
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(
          label: 'GPS Coordinates',
          value:
              '${tx.currentLat.toStringAsFixed(5)}, ${tx.currentLng.toStringAsFixed(5)}',
          monospace: true,
          fullWidth: true,
        ),
      ],
      actions: [
        AdminModalAction(
          label: 'Locate on Live Map',
          icon: Icons.my_location_rounded,
          tone: AdminModalActionTone.primary,
          onPressed: () async {
            setState(() {
              _mapFocus = (
                lat: tx.currentLat,
                lng: tx.currentLng,
                seq: (_mapFocus?.seq ?? 0) + 1,
              );
            });
            _snack('Centered live map on ${tx.riderName ?? tx.bookingId}.');
          },
        ),
      ],
    );
  }

  void _openUserModal(AdminUserItem item) {
    final u = item.user;
    final p = item.passenger;
    final r = item.rider;
    final v = item.vehicle;
    final isAdmin = u.role == 'admin';

    final fields = <AdminDetailField>[
      AdminDetailField(label: 'Account ID', value: u.id, monospace: true),
      AdminDetailField(label: 'Role', value: u.role.toUpperCase()),
      AdminDetailField(label: 'Email Address', value: u.email),
      AdminDetailField(label: 'Mobile Number', value: u.phone, monospace: true),
      AdminDetailField(
        label: 'Verified Status',
        value: u.verified ? 'Verified' : 'Unverified',
        valueColor: u.verified ? BrandColors.emerald : BrandColors.amber,
      ),
      AdminDetailField(
        label: 'Created At',
        value: formatAdminTimestamp(u.createdAt),
        monospace: true,
      ),
      if (p != null) ...[
        AdminDetailField(
          label: 'Wallet Balance',
          value: formatPhp(p.walletBalance),
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(
          label: 'Trips & Rating',
          value: '${p.totalTrips} trips · ★ ${p.rating.toStringAsFixed(2)}',
        ),
        AdminDetailField(
          label: 'Valid ID Status',
          value:
              '${p.validIdStatus.toUpperCase()}${p.validIdNumber?.isNotEmpty == true ? ' · ${p.validIdNumber}' : ''}',
          fullWidth: true,
        ),
      ],
      if (r != null) ...[
        AdminDetailField(
          label: 'Rider Status',
          value:
              '${r.verificationStatus.toUpperCase()} (${r.isOnline ? 'ONLINE' : 'OFFLINE'})',
        ),
        AdminDetailField(
          label: 'Completed & Rating',
          value: '${r.completedTrips} trips · ★ ${r.rating.toStringAsFixed(2)}',
        ),
        if (v != null)
          AdminDetailField(
            label: 'Vehicle & Plate',
            value: '${v.makeModel} · ${v.plateNumber} (${v.color})',
            fullWidth: true,
          ),
        AdminDetailField(
          label: 'Driver License',
          value: r.licenseNumber.isNotEmpty ? r.licenseNumber : '—',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Government ID',
          value: r.govIdNumber.isNotEmpty ? r.govIdNumber : '—',
          monospace: true,
        ),
      ],
    ];

    Widget? idPreview;
    if (p != null && (p.validIdImageUrl?.isNotEmpty == true)) {
      idPreview = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SUBMITTED VALID ID PHOTO',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showImageInspectionDialog(
              context,
              title: '${u.fullName} — Valid ID',
              subtitle:
                  'ID #: ${p.validIdNumber ?? 'N/A'} (${p.validIdStatus.toUpperCase()})',
              imageUrl: p.validIdImageUrl!,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: BrandImage(
                url: p.validIdImageUrl!,
                width: double.infinity,
                height: 170,
                borderRadius: BorderRadius.circular(14),
                fallbackIcon: Icons.credit_card_rounded,
              ),
            ),
          ),
        ],
      );
    }

    showAdminRecordModal(
      context,
      title: u.fullName,
      subtitle: '${u.role.toUpperCase()} · ${u.email}',
      statusBadge: u.status,
      icon: u.role == 'rider'
          ? Icons.two_wheeler_rounded
          : (isAdmin
                ? Icons.admin_panel_settings_rounded
                : Icons.person_rounded),
      accentColor: isAdmin
          ? BrandColors.violet
          : (u.role == 'rider' ? BrandColors.primary : BrandColors.sky),
      avatarUrl: u.avatarUrl,
      fields: fields,
      customBody: idPreview,
      actions: [
        if (!isAdmin)
          AdminModalAction(
            label: 'Edit Info',
            icon: Icons.edit_rounded,
            tone: AdminModalActionTone.primary,
            onPressed: () async {
              await _openEditUserDialog(item);
            },
          ),
        if (p != null &&
            p.validIdImageUrl?.isNotEmpty == true &&
            p.validIdStatus != 'verified')
          AdminModalAction(
            label: 'Verify Valid ID',
            icon: Icons.verified_rounded,
            tone: AdminModalActionTone.success,
            onPressed: () async {
              await widget.api.adminUpdateUser(u.id, {
                'validIdStatus': 'verified',
              });
              await _refreshAll();
              _snack('Passenger Valid ID verified!');
            },
          ),
        if (!isAdmin)
          AdminModalAction(
            label: u.status == 'suspended' ? 'Reactivate' : 'Suspend',
            icon: u.status == 'suspended'
                ? Icons.check_circle_outline_rounded
                : Icons.pause_circle_outline_rounded,
            tone: u.status == 'suspended'
                ? AdminModalActionTone.success
                : AdminModalActionTone.warning,
            onPressed: () async {
              final nextStatus =
                  u.status == 'suspended' ? 'active' : 'suspended';
              await widget.api.adminUpdateUser(u.id, {'status': nextStatus});
              await _refreshAll();
              _snack('${u.fullName} status updated to $nextStatus.');
            },
          ),
        if (!isAdmin)
          AdminModalAction(
            label: 'Delete Account',
            icon: Icons.delete_outline_rounded,
            tone: AdminModalActionTone.danger,
            confirmTitle: 'Delete ${u.fullName}?',
            confirmMessage:
                'This permanently removes ${u.email} from Tagoloan Ride and logs the deletion in the audit trail.',
            onPressed: () async {
              await widget.api.adminDeleteUser(u.id);
              await _refreshAll();
              _snack('Deleted account ${u.fullName}.');
            },
          ),
      ],
    );
  }

  Future<void> _openEditUserDialog(AdminUserItem item) async {
    final nameCtrl = TextEditingController(text: item.user.fullName);
    final phoneCtrl = TextEditingController(text: item.user.phone);
    bool verified = item.user.verified;
    try {
      final saved = await showModernCrudModal<bool>(
        context,
        title: 'Edit ${item.user.fullName}',
        subtitle: '${item.user.role.toUpperCase()} · ${item.user.email}',
        icon: LucideIcons.userPen,
        accentColor: BrandColors.primary,
        primaryLabel: 'Save Changes',
        primaryIcon: LucideIcons.save,
        primaryResult: true,
        maxWidth: 460,
        bodyBuilder: (_, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full Name',
                prefixIcon: Icon(LucideIcons.user, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.number,
              maxLength: 11,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
              decoration: const InputDecoration(
                labelText: 'Mobile Number (11 digits)',
                counterText: '',
                prefixIcon: Icon(LucideIcons.phone, size: 18),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: verified,
              onChanged: (v) => setModalState(() => verified = v),
              title: const Text('Verified Account'),
            ),
          ],
        ),
      );
      if (saved == true) {
        await widget.api.adminUpdateUser(item.user.id, {
          'fullName': nameCtrl.text.trim(),
          'phone': phoneCtrl.text.trim(),
          'verified': verified,
        });
        await _refreshAll();
        _snack('Updated ${nameCtrl.text.trim()} successfully.');
      }
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      nameCtrl.dispose();
      phoneCtrl.dispose();
    }
  }

  void _openRiderApplicationModal(AdminRiderApplication app) {
    final faceDoc = app.documents
        .where((d) => d.docType == 'profile_photo')
        .firstOrNull;
    final govDoc = app.documents
        .where((d) => d.docType == 'government_id')
        .firstOrNull;
    final canApprove =
        app.compliance == null || app.compliance!.allRequirementsMet;
    final name = app.user?.fullName ?? app.rider.userId;

    showAdminRecordModal(
      context,
      title: name,
      subtitle: app.user?.email ?? app.rider.userId,
      statusBadge: app.rider.verificationStatus,
      icon: Icons.verified_user_rounded,
      accentColor: BrandColors.primary,
      avatarUrl: app.user?.avatarUrl,
      fields: [
        AdminDetailField(
          label: 'Mobile Number',
          value: app.user?.phone ?? '—',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Compliance Progress',
          value: app.compliance != null
              ? '${app.compliance!.submittedDocTypes.length}/${app.compliance!.requiredDocTypes.length} Docs · ${app.compliance!.allRequirementsMet ? 'Ready' : app.compliance!.remainingLabel}'
              : '—',
          valueColor: canApprove ? BrandColors.emerald : BrandColors.amber,
        ),
        AdminDetailField(
          label: 'Vehicle Make / Model',
          value: app.vehicle?.makeModel.isNotEmpty == true
              ? app.vehicle!.makeModel
              : 'Not submitted',
        ),
        AdminDetailField(
          label: 'Plate & Color',
          value: app.vehicle?.plateNumber.isNotEmpty == true
              ? '${app.vehicle!.plateNumber} · ${app.vehicle!.color}'
              : 'Awaiting vehicle info',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Driver License #',
          value: app.rider.licenseNumber.isNotEmpty
              ? app.rider.licenseNumber
              : '—',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Government ID #',
          value: app.rider.govIdNumber.isNotEmpty ? app.rider.govIdNumber : '—',
          monospace: true,
        ),
      ],
      customBody: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SUBMITTED PHOTOS & DOCUMENTS (CLICK TO INSPECT)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (faceDoc != null)
                _docPreviewCard(
                  label: 'Clear Face Photo',
                  status: faceDoc.status,
                  imageUrl: faceDoc.fileUrl,
                  accent: BrandColors.emerald,
                  onTap: () => showImageInspectionDialog(
                    context,
                    title: '$name — Clear Face Photo',
                    subtitle: 'Status: ${faceDoc.status.toUpperCase()}',
                    imageUrl: faceDoc.fileUrl,
                  ),
                ),
              if (govDoc != null)
                _docPreviewCard(
                  label: 'Valid Government ID',
                  status: govDoc.status,
                  imageUrl: govDoc.fileUrl,
                  accent: BrandColors.primary,
                  onTap: () => showImageInspectionDialog(
                    context,
                    title: '$name — Valid Government ID',
                    subtitle: 'Ref: ${govDoc.documentNumber}',
                    imageUrl: govDoc.fileUrl,
                  ),
                ),
              for (final doc in app.documents.where(
                (d) =>
                    d.docType != 'profile_photo' &&
                    d.docType != 'government_id',
              ))
                _docPreviewCard(
                  label: doc.docType.replaceAll('_', ' ').toUpperCase(),
                  status: doc.status,
                  imageUrl: doc.fileUrl,
                  accent: BrandColors.violet,
                  onTap: () => showImageInspectionDialog(
                    context,
                    title: '$name — ${doc.docType.replaceAll('_', ' ')}',
                    subtitle: 'Ref: ${doc.documentNumber}',
                    imageUrl: doc.fileUrl,
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        if (faceDoc != null)
          AdminModalAction(
            label: 'Validate Photo',
            icon: Icons.face_retouching_natural_rounded,
            tone: AdminModalActionTone.primary,
            onPressed: () async {
              await widget.api.adminValidateRiderPhoto(app.rider.userId);
              await _refreshAll();
              _snack('Rider photo validated & set as official avatar!');
            },
          ),
        AdminModalAction(
          label: 'Approve Rider',
          icon: Icons.verified_rounded,
          tone: AdminModalActionTone.success,
          enabled: canApprove,
          onPressed: () async {
            await widget.api.adminReviewRider(
              app.rider.userId,
              decision: 'approved',
              notes: 'All compliance requirements verified by Admin.',
            );
            await _refreshAll();
            _snack('Rider approved & unlocked for dispatch!');
          },
        ),
        AdminModalAction(
          label: 'Needs Docs',
          icon: Icons.assignment_late_outlined,
          tone: AdminModalActionTone.warning,
          onPressed: () async {
            await widget.api.adminReviewRider(
              app.rider.userId,
              decision: 'needs_documents',
              notes: 'Please upload clear required compliance documents.',
            );
            await _refreshAll();
            _snack('Requested clearer documents from rider.');
          },
        ),
        AdminModalAction(
          label: 'Reject',
          icon: Icons.cancel_outlined,
          tone: AdminModalActionTone.secondary,
          onPressed: () async {
            await widget.api.adminReviewRider(
              app.rider.userId,
              decision: 'rejected',
              notes: 'Verification criteria not met.',
            );
            await _refreshAll();
            _snack('Application rejected.');
          },
        ),
        AdminModalAction(
          label: 'Ban & Delete',
          icon: Icons.delete_forever_rounded,
          tone: AdminModalActionTone.danger,
          confirmTitle: 'Ban & Delete $name?',
          confirmMessage:
              'This permanently removes the rider account and blocks their email/phone from re-registering.',
          onPressed: () async {
            await widget.api.adminReviewRider(
              app.rider.userId,
              decision: 'ban_delete',
              notes: 'Banned and deleted for non-compliance.',
            );
            await _refreshAll();
            _snack('Rider banned and deleted.');
          },
        ),
      ],
    );
  }

  Widget _docPreviewCard({
    required String label,
    required String status,
    required String imageUrl,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: 148,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BrandImage(
              url: imageUrl,
              width: 132,
              height: 82,
              borderRadius: BorderRadius.circular(10),
              fallbackIcon: Icons.description_rounded,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
            Text(
              status.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openBookingModal(EnrichedBooking b) {
    showAdminRecordModal(
      context,
      title: 'Booking ${b.id}',
      subtitle: '${b.pickup.name} → ${b.destination.name}',
      statusBadge: b.status,
      icon: Icons.route_rounded,
      accentColor: BrandColors.primary,
      fields: [
        AdminDetailField(
          label: 'Passenger',
          value: b.passenger?.fullName ?? b.passengerId,
        ),
        AdminDetailField(
          label: 'Assigned Rider',
          value: b.rider?.fullName ?? 'Unassigned',
        ),
        AdminDetailField(
          label: 'Pickup Point',
          value: '${b.pickup.name} (${b.pickup.address})',
          fullWidth: true,
        ),
        AdminDetailField(
          label: 'Destination',
          value: '${b.destination.name} (${b.destination.address})',
          fullWidth: true,
        ),
        AdminDetailField(
          label: 'Distance & ETA',
          value: '${b.distanceKm.toStringAsFixed(2)} km · ~${b.estimatedMinutes} min',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Payment',
          value: '${b.paymentMethod.toUpperCase()} (${b.paymentStatus.toUpperCase()})',
        ),
        AdminDetailField(
          label: 'Base / Distance / Time',
          value:
              '${formatPhp(b.fareBreakdown.baseFare)} / ${formatPhp(b.fareBreakdown.distanceFare)} / ${formatPhp(b.fareBreakdown.timeFare)}',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Final Fare',
          value: formatPhp(b.finalFare),
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(
          label: 'Created At',
          value: formatAdminTimestamp(b.createdAt),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Ride Mode & Pax',
          value: '${b.rideMode.toUpperCase()} · ${b.passengerCount} pax',
        ),
      ],
      actions: [
        AdminModalAction(
          label: 'Copy Booking ID',
          icon: Icons.copy_rounded,
          tone: AdminModalActionTone.secondary,
          closeOnComplete: false,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: b.id));
            _snack('Copied ${b.id} to clipboard.');
          },
        ),
      ],
    );
  }

  void _openCategoryModal(int idx) {
    final cat = _categoriesDraft[idx];
    showAdminRecordModal(
      context,
      title: cat.name,
      subtitle: 'Vehicle Class Code: ${cat.slug.toUpperCase()}',
      statusBadge: cat.active ? 'Active' : 'Disabled',
      statusColor: cat.active ? BrandColors.emerald : Colors.grey,
      icon: Icons.commute_rounded,
      accentColor: BrandColors.primary,
      avatarUrl: cat.defaultImageUrl,
      fields: [
        AdminDetailField(label: 'Code / Slug', value: cat.slug, monospace: true),
        AdminDetailField(
          label: 'Max Passengers',
          value: '${cat.maxPassengers} pax',
        ),
        AdminDetailField(
          label: 'Base Multiplier',
          value: '${cat.baseFareMultiplier}x',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Per-Km Multiplier',
          value: '${cat.perKmMultiplier}x',
          monospace: true,
        ),
      ],
      actions: [
        AdminModalAction(
          label: 'Edit Category',
          icon: Icons.edit_rounded,
          tone: AdminModalActionTone.primary,
          onPressed: () async {
            await _openEditCategoryDialog(idx);
          },
        ),
        AdminModalAction(
          label: cat.active ? 'Disable Class' : 'Enable Class',
          icon: cat.active
              ? Icons.visibility_off_rounded
              : Icons.visibility_rounded,
          tone: cat.active
              ? AdminModalActionTone.warning
              : AdminModalActionTone.success,
          onPressed: () async {
            setState(() {
              _categoriesDraft[idx] = cat.copyWith(active: !cat.active);
            });
            await widget.api.adminUpdateCategories(_categoriesDraft);
            widget.onConfigChanged();
            await _refreshAll();
            _snack(
              '${cat.name} ${cat.active ? 'disabled' : 'enabled'} and broadcast!',
            );
          },
        ),
      ],
    );
  }

  Future<void> _openEditCategoryDialog(int idx) async {
    final cat = _categoriesDraft[idx];
    final nameCtrl = TextEditingController(text: cat.name);
    final baseCtrl = TextEditingController(
      text: cat.baseFareMultiplier.toString(),
    );
    final kmCtrl = TextEditingController(text: cat.perKmMultiplier.toString());
    final paxCtrl = TextEditingController(text: cat.maxPassengers.toString());
    try {
      final saved = await showModernCrudModal<bool>(
        context,
        title: 'Edit ${cat.name}',
        subtitle: 'Vehicle class multipliers & seating capacity',
        icon: LucideIcons.slidersHorizontal,
        accentColor: BrandColors.primary,
        primaryLabel: 'Save Category',
        primaryIcon: LucideIcons.save,
        primaryResult: true,
        maxWidth: 440,
        bodyBuilder: (_, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Display Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: baseCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Base Fare Multiplier',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: kmCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Per-Km Multiplier',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: paxCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Max Passengers',
              ),
            ),
          ],
        ),
      );
      if (saved == true) {
        setState(() {
          _categoriesDraft[idx] = RideCategory(
            id: cat.id,
            slug: cat.slug,
            name: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : cat.name,
            description: cat.description,
            baseFareMultiplier:
                double.tryParse(baseCtrl.text) ?? cat.baseFareMultiplier,
            perKmMultiplier:
                double.tryParse(kmCtrl.text) ?? cat.perKmMultiplier,
            maxPassengers: int.tryParse(paxCtrl.text) ?? cat.maxPassengers,
            active: cat.active,
            etaOffsetMin: cat.etaOffsetMin,
            defaultImageUrl: cat.defaultImageUrl,
          );
        });
        await widget.api.adminUpdateCategories(_categoriesDraft);
        widget.onConfigChanged();
        await _refreshAll();
        _snack('Saved ride category changes!');
      }
    } finally {
      nameCtrl.dispose();
      baseCtrl.dispose();
      kmCtrl.dispose();
      paxCtrl.dispose();
    }
  }

  void _openPaymentModal(PaymentRecord p) {
    showAdminRecordModal(
      context,
      title: 'Receipt ${p.receiptNumber}',
      subtitle: '${p.type.replaceAll('_', ' ').toUpperCase()} · ${p.method.toUpperCase()}',
      statusBadge: p.status,
      icon: Icons.receipt_long_rounded,
      accentColor: BrandColors.emerald,
      fields: [
        AdminDetailField(label: 'Payment ID', value: p.id, monospace: true),
        AdminDetailField(label: 'Account ID', value: p.userId, monospace: true),
        AdminDetailField(
          label: 'Amount',
          value: formatPhp(p.amount),
          monospace: true,
          valueColor: BrandColors.emerald,
        ),
        AdminDetailField(label: 'Method', value: p.method.toUpperCase()),
        AdminDetailField(
          label: 'Booking Ref',
          value: p.bookingId ?? 'Wallet Top-up',
          monospace: true,
        ),
        AdminDetailField(
          label: 'Recorded At',
          value: formatAdminTimestamp(p.createdAt),
          monospace: true,
        ),
      ],
      actions: [
        if (p.status == 'paid')
          AdminModalAction(
            label: 'Issue Instant Refund',
            icon: Icons.replay_rounded,
            tone: AdminModalActionTone.danger,
            confirmTitle: 'Refund ${formatPhp(p.amount)}?',
            confirmMessage:
                'This credits ${formatPhp(p.amount)} back to account ${p.userId} and marks receipt ${p.receiptNumber} as refunded.',
            onPressed: () async {
              await widget.api.adminRefundPayment(p.id);
              await _refreshAll();
              _snack('Payment ${p.receiptNumber} refunded.');
            },
          ),
      ],
    );
  }

  void _openTransactionModal(TransactionRecord t) {
    showAdminRecordModal(
      context,
      title: t.category.replaceAll('_', ' ').toUpperCase(),
      subtitle: 'Ledger Entry · ${t.id}',
      statusBadge: t.direction,
      icon: Icons.account_balance_rounded,
      accentColor:
          t.direction == 'credit' ? BrandColors.emerald : BrandColors.rose,
      fields: [
        AdminDetailField(
          label: 'Amount',
          value: '${t.direction == 'credit' ? '+' : '-'}${formatPhp(t.amount)}',
          monospace: true,
          valueColor:
              t.direction == 'credit' ? BrandColors.emerald : BrandColors.rose,
        ),
        AdminDetailField(
          label: 'Timestamp',
          value: formatAdminTimestamp(t.createdAt),
          monospace: true,
        ),
        AdminDetailField(label: 'Account ID', value: t.userId, monospace: true),
        AdminDetailField(label: 'Direction', value: t.direction.toUpperCase()),
        AdminDetailField(
          label: 'Description',
          value: t.description,
          fullWidth: true,
        ),
      ],
    );
  }

  void _openTicketModal(SupportTicket t) {
    showAdminRecordModal(
      context,
      title: t.subject,
      subtitle: 'Ticket ${t.id} · ${t.category.toUpperCase()}',
      statusBadge: t.status,
      icon: t.category == 'sos'
          ? Icons.sos_rounded
          : Icons.support_agent_rounded,
      accentColor:
          t.category == 'sos' ? BrandColors.rose : BrandColors.primary,
      fields: [
        AdminDetailField(label: 'Reported By', value: t.userId, monospace: true),
        AdminDetailField(
          label: 'Booking Ref',
          value: t.bookingId ?? '—',
          monospace: true,
        ),
        AdminDetailField(label: 'Category', value: t.category.toUpperCase()),
        AdminDetailField(
          label: 'Submitted At',
          value: formatAdminTimestamp(t.createdAt),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Full Report Description',
          value: t.description,
          fullWidth: true,
        ),
        if (t.resolutionNotes?.isNotEmpty == true)
          AdminDetailField(
            label: 'Resolution Notes',
            value: t.resolutionNotes!,
            fullWidth: true,
          ),
      ],
      actions: [
        if (t.status != 'investigating')
          AdminModalAction(
            label: 'Mark Investigating',
            icon: Icons.manage_search_rounded,
            tone: AdminModalActionTone.warning,
            onPressed: () async {
              await widget.api.adminUpdateTicket(
                t.id,
                status: 'investigating',
                resolutionNotes: 'Assigned to ops specialist',
              );
              await _refreshAll();
              _snack('Ticket marked as investigating.');
            },
          ),
        if (t.status != 'resolved')
          AdminModalAction(
            label: 'Mark Resolved',
            icon: Icons.check_circle_rounded,
            tone: AdminModalActionTone.success,
            onPressed: () async {
              await widget.api.adminUpdateTicket(
                t.id,
                status: 'resolved',
                resolutionNotes: 'Resolved via Operations Suite',
              );
              await _refreshAll();
              _snack('Ticket marked as resolved!');
            },
          ),
      ],
    );
  }

  void _openAuditLogModal(AuditLog log) {
    showAdminRecordModal(
      context,
      title: log.action.replaceAll('_', ' '),
      subtitle: 'Immutable Security Audit Event · ${log.id}',
      statusBadge: log.actorRole,
      icon: Icons.verified_user_outlined,
      accentColor: BrandColors.violet,
      fields: [
        AdminDetailField(
          label: 'Timestamp',
          value: formatAdminTimestamp(log.createdAt),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Actor',
          value: '${log.actorName} (${log.actorRole.toUpperCase()})',
        ),
        AdminDetailField(
          label: 'Target Type',
          value: log.targetType.toUpperCase(),
        ),
        AdminDetailField(
          label: 'Target ID',
          value: log.targetId,
          monospace: true,
        ),
        AdminDetailField(
          label: 'Full Event Details',
          value: log.details,
          fullWidth: true,
        ),
      ],
      actions: [
        AdminModalAction(
          label: 'Copy Details',
          icon: Icons.copy_rounded,
          tone: AdminModalActionTone.secondary,
          closeOnComplete: false,
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(
                text:
                    '[${log.createdAt}] ${log.action} by ${log.actorName}: ${log.details}',
              ),
            );
            _snack('Audit event copied to clipboard.');
          },
        ),
      ],
    );
  }
}

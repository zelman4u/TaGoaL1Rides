import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:toastification/toastification.dart';
import 'package:tagoloan_rides/data/models/models.dart';
import 'package:tagoloan_rides/data/models/onboarding_models.dart';
import 'package:tagoloan_rides/data/models/pasugo_recommendations_model.dart';
import 'package:tagoloan_rides/data/models/rush_models.dart';
import 'package:tagoloan_rides/data/services/api_client.dart';
import 'package:tagoloan_rides/data/services/platform_guard.dart';
import 'package:tagoloan_rides/data/services/realtime_service.dart';
import 'package:tagoloan_rides/domain/use_cases/map_tracker.dart';
import 'package:tagoloan_rides/ui/core/theme/app_theme.dart';
import 'package:tagoloan_rides/ui/core/widgets/app_walkthrough_guide.dart';
import 'package:tagoloan_rides/ui/core/widgets/cartoon_fleet_stage.dart';
import 'package:tagoloan_rides/ui/core/widgets/gamification_widgets.dart';
import 'package:tagoloan_rides/ui/core/widgets/help_learning_center.dart';
import 'package:tagoloan_rides/ui/core/widgets/interactive_guided_tour.dart';
import 'package:tagoloan_rides/ui/core/widgets/interactive_tagoloan_map.dart';
import 'package:tagoloan_rides/ui/core/widgets/mobile_permissions_card.dart';
import 'package:tagoloan_rides/ui/core/widgets/modern_ui.dart';
import 'package:tagoloan_rides/ui/core/widgets/modern_ux_kit.dart';
import 'package:tagoloan_rides/ui/core/widgets/motion_transitions.dart';
import 'package:tagoloan_rides/ui/core/widgets/motorcycle_splash_loader.dart';
import 'package:tagoloan_rides/ui/core/widgets/onboarding_practice_mode.dart';
import 'package:tagoloan_rides/ui/core/widgets/vehicle_3d_marker.dart';
import 'package:tagoloan_rides/ui/core/widgets/weather_live_banner.dart';
import 'package:tagoloan_rides/ui/features/admin/views/admin_messenger_panel.dart';
import 'package:tagoloan_rides/ui/features/admin/views/admin_onboarding_panel.dart';
import 'package:tagoloan_rides/ui/features/admin/views/admin_pasugo_panel.dart';
import 'package:tagoloan_rides/ui/features/admin/views/admin_portal_screen.dart';
import 'package:tagoloan_rides/ui/features/admin/views/admin_rush_panels.dart';
import 'package:tagoloan_rides/ui/features/admin/widgets/admin_table_kit.dart';
import 'package:tagoloan_rides/ui/features/auth/views/auth_portal_screen.dart';
import 'package:tagoloan_rides/ui/features/auth/views/otp_verification_screen.dart';
import 'package:tagoloan_rides/ui/features/messenger/views/messenger_chat_screen.dart';
import 'package:tagoloan_rides/ui/features/messenger/views/messenger_inbox_screen.dart';
import 'package:tagoloan_rides/ui/features/passenger/views/pasugo_passenger_panel.dart';
import 'package:tagoloan_rides/ui/features/rider/widgets/rider_availability_modals.dart';
import 'package:tagoloan_rides/ui/features/rush/views/rush_customer_board.dart';
import 'package:tagoloan_rides/ui/features/rush/views/rush_rider_board.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('MotorcycleSplashLoader renders title and subtitle', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const MotorcycleSplashLoader(
          title: 'Tagoloan Ride',
          subtitle: 'Testing Flutter Splash',
        ),
      ),
    );
    expect(find.text('Tagoloan Ride'), findsOneWidget);
    expect(find.text('Testing Flutter Splash'), findsOneWidget);
  });

  testWidgets('InteractiveTagoloanMap renders vector fallback with pins', (
    WidgetTester tester,
  ) async {
    const pickup = GeoPoint(
      name: 'Tagoloan Municipal Hall',
      district: 'Poblacion',
      address: 'National Highway',
      lat: 8.5394,
      lng: 124.7538,
      mapX: 25,
      mapY: 44,
    );
    const dest = GeoPoint(
      name: 'Tagoloan Polymedic Hospital',
      district: 'Santa Cruz',
      address: 'PHIVIDEC',
      lat: 8.5504,
      lng: 124.7659,
      mapX: 44,
      mapY: 24,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: InteractiveTagoloanMap(
            pickup: pickup,
            destination: dest,
            routeDistanceKm: 2.3,
            routeEtaMin: 8,
            initialVectorMode: true,
          ),
        ),
      ),
    );

    expect(find.text('Tagoloan Municipal Hall'), findsOneWidget);
    expect(find.text('Tagoloan Polymedic Hospital'), findsOneWidget);
    expect(find.text('2.3 km · 8 min'), findsOneWidget);
  });

  testWidgets('VehicleMotionStage displays animated car/motorcycle showcase', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: VehicleMotionStage(selectedSlug: 'motorcycle', autoCycle: false),
        ),
      ),
    );
    expect(find.text('Express Motorcycle'), findsOneWidget);
  });

  testWidgets(
    'Unified AuthPortalScreen reveals zero Admin branding on unified mode',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AuthPortalScreen(
            api: ApiClient(),
            portalMode: AppPortalMode.unified,
            categories: const [],
            darkMode: false,
            onToggleDark: () {},
            onAuthenticated: (_) {},
            onConfigureServer: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Use OTP Code'), findsNothing);
      expect(find.textContaining('Admin'), findsNothing);
      expect(find.textContaining('admin'), findsNothing);
    },
  );

  testWidgets('Vehicle3DMapModel renders 3D car and motorcycle without errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Vehicle3DMapModel(
                vehicleSlug: 'car',
                headingDeg: 45,
                hasPassenger: true,
                isMoving: true,
              ),
              Vehicle3DMapModel(
                vehicleSlug: 'motorcycle',
                headingDeg: 120,
                hasPassenger: true,
                isMoving: true,
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(Vehicle3DMapModel), findsNWidgets(2));
  });

  testWidgets('TierBadgeEmblem and MonthlyLeaderboardView render gamification UI cleanly', (
    WidgetTester tester,
  ) async {
    const lb = LeaderboardResponse(
      monthKey: '2026-12',
      role: 'rider',
      category: 'overall_performance',
      availableMonths: ['2026-12', '2026-11'],
      entries: [
        LeaderboardEntry(
          monthKey: '2026-12',
          role: 'rider',
          category: 'overall_performance',
          userId: 'usr_rdr_1',
          fullName: 'Carlos Mendoza',
          avatarUrl: '',
          tierSlug: 'gold',
          rank: 1,
          score: 242.5,
          metricValue: 242.5,
          metricLabel: '242.5 pts',
          verifiedRides: 42,
          rating: 4.95,
        ),
        LeaderboardEntry(
          monthKey: '2026-12',
          role: 'rider',
          category: 'overall_performance',
          userId: 'usr_rdr_2',
          fullName: 'Marco Reyes',
          avatarUrl: '',
          tierSlug: 'silver',
          rank: 2,
          score: 198.0,
          metricValue: 198.0,
          metricLabel: '198.0 pts',
          verifiedRides: 28,
          rating: 4.88,
        ),
      ],
    );
    const awards = [
      MonthlyAward(
        id: 'awd_1',
        monthKey: '2026-12',
        awardType: 'rider_of_the_month',
        userId: 'usr_rdr_1',
        fullName: 'Carlos Mendoza',
        avatarUrl: '',
        tierSlug: 'gold',
        score: 242.5,
        bonusPoints: 500,
        summary: 'Weighted Score 242.5 · 42 verified rides',
        announcedAt: '2026-12-08T00:00:00Z',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const TierBadgeEmblem(
                  tierSlug: 'platinum',
                  role: 'passenger',
                  showLabel: true,
                ),
                MonthlyLeaderboardView(
                  role: 'rider',
                  selectedCategory: 'overall_performance',
                  leaderboard: lb,
                  monthlyAwards: awards,
                  currentUserId: 'usr_rdr_1',
                  onCategoryChanged: (_) {},
                  onMonthChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('PLATINUM MEMBER'), findsOneWidget);
    expect(find.text('Rider Monthly Leaderboard'), findsOneWidget);
    expect(find.text('Carlos Mendoza (You)'), findsOneWidget);
    expect(find.textContaining('RIDER OF THE MONTH'), findsOneWidget);
  });

  testWidgets('AdminDataTableCard pins to top, renders multi-line rows without overlap, and keeps all action buttons clickable', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    int approveTaps = 0;
    int banTaps = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SizedBox.expand(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: AdminDataTableCard(
                title: 'Rider Compliance Queue',
                subtitle: 'Verify all action buttons remain clickable',
                countLabel: '2 riders',
                minTableWidth: 1180,
                columns: const [
                  'Rider Applicant',
                  'Vehicle',
                  'Compliance',
                  'Status',
                  'Review Actions',
                ],
                rows: [
                  [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rico Dela Cruz', style: TextStyle(fontWeight: FontWeight.w800)),
                        Text('rico@rider.app'),
                      ],
                    ),
                    const Text('Honda Click 160 · K10-991'),
                    const Text('6/6 Docs · Ready for approval'),
                    const AdminPillBadge(label: 'pending'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        FilledButton(
                          onPressed: () => approveTaps++,
                          child: const Text('Approve'),
                        ),
                        OutlinedButton(
                          onPressed: () {},
                          child: const Text('Needs Docs'),
                        ),
                        OutlinedButton(
                          onPressed: () {},
                          child: const Text('Reject'),
                        ),
                        OutlinedButton(
                          onPressed: () => banTaps++,
                          child: const Text('Ban'),
                        ),
                      ],
                    ),
                  ],
                  [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Elena Cruz', style: TextStyle(fontWeight: FontWeight.w800)),
                        Text('elena@rider.app'),
                      ],
                    ),
                    const Text('Pearl City Sedan · KAX-318'),
                    const Text('3/6 Docs · 3d 20h left'),
                    const AdminPillBadge(label: 'pending'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        const FilledButton(onPressed: null, child: Text('Approve')),
                        OutlinedButton(onPressed: () {}, child: const Text('Needs Docs')),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify table is pinned near the top (NOT floating vertically centered in the middle!)
    final cardTop = tester.getTopLeft(find.byType(AdminDataTableCard)).dy;
    expect(cardTop, lessThan(40));

    // Verify Row 1 and Row 2 buttons do not overlap and are cleanly clickable
    await tester.tap(find.text('Approve').first);
    await tester.tap(find.text('Ban').first);
    await tester.pump();

    expect(approveTaps, 1);
    expect(banTaps, 1);
  });

  testWidgets(
    'Mobile screens render consistently with zero overflow across every phone & tablet model size',
    (WidgetTester tester) async {
      const deviceSizes = <({String name, Size size})>[
        (name: 'Compact 320x568', size: Size(320, 568)),
        (name: 'Budget Android 360x640', size: Size(360, 640)),
        (name: 'Standard Phone 390x844', size: Size(390, 844)),
        (name: 'Large Pro Max 430x932', size: Size(430, 932)),
        (name: 'Landscape Phone 667x375', size: Size(667, 375)),
        (name: 'Tablet / Foldable 768x1024', size: Size(768, 1024)),
      ];

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final d in deviceSizes) {
        tester.view.physicalSize = d.size;
        tester.view.devicePixelRatio = 1.0;

        // 1. Full-screen Motorcycle Splash Loader
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: const MotorcycleSplashLoader(
              title: 'Tagoloan Ride',
              subtitle: 'Starting your ride experience...',
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Splash overflowed on ${d.name}',
        );

        // 2. Unified Auth Screen (Login + Register)
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            builder: (context, child) {
              final m = MediaQuery.of(context);
              return MediaQuery(
                data: m.copyWith(textScaler: const TextScaler.linear(1.15)),
                child: child!,
              );
            },
            home: AuthPortalScreen(
              api: ApiClient(),
              portalMode: AppPortalMode.unified,
              categories: const [],
              darkMode: false,
              onToggleDark: () {},
              onAuthenticated: (_) {},
              onConfigureServer: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Auth screen overflowed on ${d.name}',
        );
      }
    },
  );

  testWidgets('AdminPasugoPanel and PasugoPassengerPanel render cleanly across desktop and compact 320px mobile', (
    WidgetTester tester,
  ) async {
    const sampleLoc = GeoPoint(
      name: 'Tagoloan Municipal Hall',
      district: 'Poblacion, Tagoloan',
      address: 'National Highway',
      lat: 8.5394,
      lng: 124.7538,
      mapX: 25,
      mapY: 44,
    );
    const sampleConfig = PasugoConfig(
      serviceFee: 35,
      baseDeliveryFee: 25,
      perKmDeliveryRate: 10,
      groupHandlingFee: 20,
      maxPurchaseLimit: 3000,
      riderCommissionPct: 15,
      permittedCategories: ['Food & Drinks', 'Groceries'],
      updatedAt: '2026-12-08T10:00:00Z',
    );
    const sampleReq = PasugoRequest(
      id: 'psg_test_1',
      customerId: 'usr_pass_1',
      riderId: 'usr_rdr_1',
      serviceMode: 'standard',
      category: 'Food & Drinks',
      storeName: 'Jollibee Tagoloan',
      storeLocation: sampleLoc,
      deliveryLocation: sampleLoc,
      customerContact: '+639171234567',
      deliveryInstructions: 'Leave at front gate',
      preferredDeliveryNotes: '',
      scheduledFor: '2026-12-08T10:30:00Z',
      maxBudget: 1000,
      allowRiderContact: true,
      allowSubstitutions: true,
      requireApprovalForSubs: true,
      distanceKm: 1.5,
      estimatedItemsCost: 220,
      actualItemsCost: 235,
      serviceFee: 35,
      deliveryFee: 40,
      additionalFee: 0,
      estimatedTotal: 295,
      finalTotal: 310,
      riderNetEarnings: 63.75,
      paymentMethod: 'cash',
      paymentStatus: 'paid',
      status: 'completed',
      items: [
        PasugoItem(
          id: 'item_1',
          name: '2pc Chickenjoy',
          quantity: 1,
          variantSize: 'Spicy',
          estimatedPrice: 220,
          instructions: 'Extra gravy',
          status: 'purchased',
        ),
      ],
      substitutions: [],
      timeline: [],
      messages: [],
      createdAt: '2026-12-08T10:00:00Z',
      updatedAt: '2026-12-08T10:30:00Z',
      customerName: 'Ana Santos',
      riderName: 'Carlos Mendoza',
    );

    const overview = AdminPasugoOverview(
      totalRequests: 1,
      activeRequests: 0,
      completedRequests: 1,
      cancelledRequests: 0,
      totalVolume: 310,
      totalFees: 75,
      discrepancies: 0,
      config: sampleConfig,
      stores: [],
      requests: [sampleReq],
    );

    // 1. Desktop AdminPaSugoPanel
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: AdminPasugoPanel(
              api: ApiClient(),
              overview: overview,
              onRefresh: () async {},
              onSnack: (_, {bool isError = false}) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Pa-Sugo Buy & Deliver Operations'), findsOneWidget);
    expect(find.text('Jollibee Tagoloan'), findsOneWidget);

    // 2. Compact 320px Mobile PasugoPassengerPanel
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: PasugoPassengerPanel(
              api: ApiClient(),
              wsEvents: const Stream<WsEvent>.empty(),
              session: const AuthSession(
                token: 'test-token',
                user: PublicUser(
                  id: 'usr_pass_1',
                  role: 'passenger',
                  fullName: 'Ana Santos',
                  email: 'ana@tagoloan.app',
                  phone: '+639171234567',
                  avatarUrl: '',
                  status: 'active',
                  verified: true,
                  permissions: [],
                  createdAt: '2026-12-08T00:00:00Z',
                ),
              ),
              locations: const [sampleLoc],
              onSnack: (_, {bool isError = false}) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Pa-Sugo · Buy & Deliver'), findsOneWidget);

    // 3. Compact 320px MobilePermissionsCard
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: MobilePermissionsCard(
              onSnack: (_, {bool isError = false}) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Mobile Permissions & Always-On Sync'), findsOneWidget);
    expect(find.text('Notifications (All-Time Alerts)'), findsOneWidget);
    expect(find.text('Always-On Background Location'), findsOneWidget);
    expect(find.text('Gallery & Camera Photo Access'), findsOneWidget);

    // 4. Compact 320px WeatherLiveBanner (Rainy Midnight & Sunny)
    const rainyMidnight = WeatherUpdate(
      location: 'Tagoloan, Misamis Oriental',
      temperatureC: 24.5,
      feelsLikeC: 26.0,
      humidityPct: 94,
      windKmh: 12.0,
      precipitationMm: 2.5,
      weatherCode: 61,
      condition: 'rainy_midnight',
      timePeriod: 'midnight',
      isDay: false,
      isRaining: true,
      isMidnight: true,
      headline: 'Rainy Midnight in Tagoloan',
      advisoryMessage: 'It is raining this midnight in Tagoloan. Stay dry!',
      riderTip: 'Wear rain gear and keep headlights on.',
      passengerTip: 'Use Pa-Sugo Buy & Deliver to stay dry indoors.',
      alertKey: '2026-12-08_midnight_rainy_midnight',
      source: 'open-meteo',
      updatedAt: '2026-12-08T16:30:00Z',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: WeatherLiveBanner(
              api: ApiClient(),
              wsEvents: const Stream<WsEvent>.empty(),
              role: 'passenger',
              initialWeather: rainyMidnight,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('Rainy Midnight in Tagoloan'), findsOneWidget);
    expect(find.text('LIVE · RAINY MIDNIGHT'), findsOneWidget);
  });

  testWidgets(
    'MessengerChatScreen, MessengerInboxScreen, and AdminMessengerPanel render cleanly with zero call/video buttons',
    (WidgetTester tester) async {
      const testSession = AuthSession(
        token: 'tok_test',
        user: PublicUser(
          id: 'usr_pass_1',
          role: 'passenger',
          fullName: 'Ana Santos',
          email: 'ana@tagoloan.app',
          phone: '+639171234567',
          avatarUrl: '',
          status: 'active',
          verified: true,
          permissions: [],
          createdAt: '2026-12-08T00:00:00Z',
        ),
      );
      const testConv = ChatConversationModel(
        id: 'conv_1',
        contextType: 'ride',
        contextId: 'bk_101',
        passengerId: 'usr_pass_1',
        riderId: 'usr_rdr_1',
        title: 'Pa-Ride · Municipal Hall → Sta. Cruz',
        subtitle: 'Booking bk_101',
        status: 'active',
        contextStatus: 'arriving',
        contextSummary: 'Municipal Hall → Sta. Cruz · ₱85.00',
        lastMessagePreview: 'On my way now 🏍️',
        unreadCount: 2,
        muted: false,
        archived: false,
        notificationsEnabled: true,
        counterpart: ChatCounterpart(
          id: 'usr_rdr_1',
          fullName: 'Carlos Mendoza',
          role: 'rider',
          avatarUrl: '',
          isOnline: true,
          rating: 4.95,
        ),
        createdAt: '2026-12-08T10:00:00Z',
        updatedAt: '2026-12-08T10:05:00Z',
      );
      const testMsgs = [
        ChatMessageModel(
          id: 'm1',
          conversationId: 'conv_1',
          senderId: 'usr_pass_1',
          senderName: 'Ana Santos',
          senderRole: 'passenger',
          messageType: 'text',
          body: 'I am near the gate 👋',
          reactions: [
            MessageReactionModel(
              userId: 'usr_rdr_1',
              userName: 'Carlos Mendoza',
              reactionKey: 'heart',
              emoji: '❤️',
              createdAt: '2026-12-08T10:02:00Z',
            ),
          ],
          deliveryStatus: 'read',
          createdAt: '2026-12-08T10:01:00Z',
        ),
        ChatMessageModel(
          id: 'm2',
          conversationId: 'conv_1',
          senderId: 'usr_rdr_1',
          senderName: 'Carlos Mendoza',
          senderRole: 'rider',
          messageType: 'text',
          body: 'On my way now 🏍️',
          reactions: [],
          deliveryStatus: 'read',
          createdAt: '2026-12-08T10:03:00Z',
        ),
      ];

      // 1. Compact 320px MessengerChatScreen — verify bubbles, reaction, read receipt, emoji picker, and ZERO call/video icons
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MessengerChatScreen(
            api: ApiClient(),
            wsEvents: const Stream<WsEvent>.empty(),
            session: testSession,
            conversation: testConv,
            initialMessages: testMsgs,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.text('Carlos Mendoza'), findsWidgets);
      expect(find.text('I am near the gate 👋'), findsOneWidget);
      expect(find.text('❤️'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);

      // Strictly confirm NO voice call, video call, or audio recording buttons exist
      expect(find.byIcon(Icons.call), findsNothing);
      expect(find.byIcon(Icons.phone), findsNothing);
      expect(find.byIcon(Icons.videocam), findsNothing);
      expect(find.byIcon(Icons.mic), findsNothing);

      // Toggle Emoji Picker open on 320px screen with zero overflow
      await tester.tap(find.byIcon(Icons.emoji_emotions_outlined));
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull);

      // 2. Compact 320px MessengerInboxScreen
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MessengerInboxScreen(
            api: ApiClient(),
            wsEvents: const Stream<WsEvent>.empty(),
            session: testSession,
            initialConversations: const [testConv],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.text('PA-RIDE'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // 3. Desktop AdminMessengerPanel
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: AdminMessengerPanel(
                api: ApiClient(),
                overview: const AdminMessengerOverview(
                  totalConversations: 4,
                  activeConversations: 2,
                  totalMessages: 28,
                  photoMessages: 5,
                  openReports: 1,
                  resolvedReports: 0,
                  config: MessengerConfigModel(
                    photoSharingEnabled: true,
                    maxPhotoSizeMb: 5,
                    allowedMimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
                    retentionDays: 180,
                    rateLimitPerMinute: 25,
                    updatedAt: '2026-12-08T10:00:00Z',
                  ),
                  reports: [
                    AdminMessageReportItem(
                      id: 'mrpt_1',
                      conversationId: 'conv_1',
                      reporterId: 'usr_pass_1',
                      reportedUserId: 'usr_rdr_1',
                      reporterName: 'Ana Santos',
                      reportedUserName: 'Carlos Mendoza',
                      reportedUserStatus: 'active',
                      conversationTitle: 'Pa-Ride · Municipal Hall → Sta. Cruz',
                      contextType: 'ride',
                      contextId: 'bk_101',
                      reason: 'Ride or Pa-Sugo dispute',
                      details: 'Checking landmark photo',
                      status: 'open',
                      createdAt: '2026-12-08T10:05:00Z',
                      updatedAt: '2026-12-08T10:05:00Z',
                    ),
                  ],
                ),
                onRefresh: () async {},
                onSnack: (_, {bool isError = false}) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.text('In-App Messenger Moderation & Policy'), findsOneWidget);
      expect(find.text('Audited Review'), findsOneWidget);

      // 4. Standalone OtpVerificationScreen (outside Login page) on compact 320px phone
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OtpVerificationScreen(
            api: ApiClient(),
            challenge: const OtpChallengeResponse(
              challengeToken: 'tok_chal',
              purpose: 'login_2fa',
              maskedEmail: 'an**@tagoloan.ph',
              deliveryChannel: 'smtp',
              resendCooldownSec: 30,
              message: 'A 6-digit security code has been emailed to an**@tagoloan.ph.',
            ),
            onVerified: (_) {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      expect(find.text('Two-Factor Verification'), findsOneWidget);
      expect(find.text('SENT TO EMAIL INBOX (SMTP)'), findsOneWidget);
      expect(find.text('Verify & Continue'), findsOneWidget);
    },
  );

  testWidgets(
    '3D Cartoon Fleet Ad Carousel, Running Motors Parade & Motorela/Bao-Bao 3D Marker render cleanly across mobile and desktop',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final sz in const [Size(320, 568), Size(1280, 800)]) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;

        String? tappedAction;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CartoonAdBannerCarousel(
                      autoCycle: false,
                      onActionTap: (key) => tappedAction = key,
                    ),
                    const SizedBox(height: 12),
                    const RunningMotorsParadeStrip(
                      label:
                          'TAGOLOAN FLEET · MOTORELA · BAO-BAO · XRM · RSX · BARAKO',
                    ),
                    const SizedBox(height: 12),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Vehicle3DMapModel(
                          vehicleSlug: 'tricycle',
                          hasPassenger: true,
                          isMoving: true,
                        ),
                        SizedBox(width: 16),
                        Vehicle3DMapModel(
                          vehicleSlug: 'tricycle',
                          hasPassenger: false,
                          isMoving: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Cartoon fleet widgets overflowed at ${sz.width}x${sz.height}',
        );
        expect(find.text('Zip Across Tagoloan Faster'), findsOneWidget);
        expect(find.text('Book Express'), findsOneWidget);

        await tester.tap(find.text('Book Express'));
        await tester.pump();
        expect(tappedAction, 'ride_motorcycle');
      }
    },
  );

  testWidgets(
    'Login page scrolls smoothly on short windows and Admin portal stays consistent across wide, medium, and narrow windows',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Short desktop window & short mobile window: verify AuthPortalScreen scrolls cleanly
      for (final sz in const [Size(1280, 480), Size(390, 520)]) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: AuthPortalScreen(
              api: ApiClient(),
              portalMode: AppPortalMode.unified,
              categories: const [],
              darkMode: false,
              onToggleDark: () {},
              onAuthenticated: (_) {},
              onConfigureServer: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);

        // Verify page actually scrolls vertically on short viewport
        final scrollableFinder = find.byType(SingleChildScrollView).first;
        await tester.drag(scrollableFinder, const Offset(0, -220));
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        expect(find.text('Create an Account'), findsOneWidget);
      }

      // 2. AdminPortalScreen across wide (1440px), compact rail (960px), and narrow drawer (600px) windows
      const adminUser = PublicUser(
        id: 'usr_admin_1',
        role: 'admin',
        fullName: 'admin',
        email: 'admin@rider.app',
        phone: '+639179000001',
        avatarUrl: '',
        status: 'active',
        verified: true,
        permissions: ['*'],
        createdAt: '2026-12-09T00:00:00Z',
      );
      const adminSession = AuthSession(token: 'tok_admin', user: adminUser);
      const cfg = BootstrapConfig(
        settings: SystemSettings(
          platformName: 'Tagoloan Ride',
          supportEmail: 'support@tagoloan.ph',
          supportPhone: '+639170000000',
          emergencyHotline: '911',
          operatingAreas: ['Tagoloan'],
          notificationsEnabled: true,
          autoAssignEnabled: true,
          updatedAt: '2026-12-09T00:00:00Z',
        ),
        fareRule: FareRule(
          id: 'fare_default',
          baseFare: 30,
          perKmRate: 12,
          perMinuteRate: 2,
          minimumFare: 35,
          waitingChargePerMin: 2,
          cancellationFee: 15,
          freeCancelWindowSec: 120,
          platformCommissionPct: 12,
          currency: 'PHP',
          updatedAt: '2026-12-09T00:00:00Z',
        ),
        categories: [],
        locations: [],
      );

      for (final sz in const [Size(1440, 900), Size(960, 720), Size(600, 720)]) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: AdminPortalScreen(
              api: ApiClient(),
              wsEvents: const Stream<WsEvent>.empty(),
              session: adminSession,
              config: cfg,
              darkMode: false,
              onToggleDark: () {},
              onConfigChanged: () {},
              onLogout: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          tester.takeException(),
          isNull,
          reason: 'AdminPortalScreen overflowed at ${sz.width}x${sz.height}',
        );
      }
      // On narrow 600px window, verify desktop-window tip is shown
      expect(
        find.textContaining('Admin Suite is optimized for wider desktop windows'),
        findsOneWidget,
      );

      // 3. Verify Passengers and Riders are separated into dedicated Admin sidebar modules & tables
      tester.view.physicalSize = const Size(1440, 900);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AdminPortalScreen(
            api: ApiClient(),
            wsEvents: const Stream<WsEvent>.empty(),
            session: adminSession,
            config: cfg,
            darkMode: false,
            onToggleDark: () {},
            onConfigChanged: () {},
            onLogout: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Passengers'), findsWidgets);
      expect(find.text('Riders'), findsWidgets);
      expect(find.text('Users'), findsNothing);

      await tester.tap(find.text('Passengers').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Passenger Management'), findsOneWidget);
      expect(find.text('Passenger Directory'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Riders').first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Rider Fleet Management'), findsOneWidget);
      expect(find.text('Motorcycle & Fleet Riders'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Clicking any AdminDataTableCard row opens smooth animated record modal with details, edit, and confirmed delete operations',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;

      int editCount = 0;
      int deleteCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Padding(
                padding: const EdgeInsets.all(16),
                child: AdminDataTableCard(
                  title: 'Registered Accounts',
                  countLabel: '1 shown',
                  columns: const ['User', 'Role', 'Status'],
                  onRowTap: (index) {
                    showAdminRecordModal(
                      ctx,
                      title: 'Ana Santos',
                      subtitle: 'PASSENGER · ana@rider.app',
                      statusBadge: 'active',
                      fields: const [
                        AdminDetailField(
                          label: 'Mobile Number',
                          value: '+639171234567',
                          monospace: true,
                        ),
                        AdminDetailField(
                          label: 'Wallet Balance',
                          value: '₱250.00',
                          monospace: true,
                        ),
                      ],
                      actions: [
                        AdminModalAction(
                          label: 'Edit Info',
                          icon: Icons.edit_rounded,
                          tone: AdminModalActionTone.primary,
                          closeOnComplete: false,
                          onPressed: () async => editCount++,
                        ),
                        AdminModalAction(
                          label: 'Delete Account',
                          icon: Icons.delete_outline_rounded,
                          tone: AdminModalActionTone.danger,
                          confirmTitle: 'Delete Ana Santos?',
                          confirmMessage: 'Confirm permanent deletion.',
                          onPressed: () async => deleteCount++,
                        ),
                      ],
                    );
                  },
                  rows: const [
                    [
                      Text('Ana Santos'),
                      AdminPillBadge(label: 'passenger'),
                      AdminPillBadge(label: 'active'),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Click directly on the row data (no need to hunt for side buttons!)
      expect(find.text('Click row for details'), findsOneWidget);
      await tester.tap(find.text('Ana Santos'));
      await tester.pumpAndSettle();

      // Animated modal popped up with details & operations
      expect(find.text('+639171234567'), findsOneWidget);
      expect(find.text('₱250.00'), findsOneWidget);
      expect(find.text('Edit Info'), findsOneWidget);
      expect(find.text('Delete Account'), findsOneWidget);

      // Trigger Edit operation inside modal
      await tester.tap(find.text('Edit Info'));
      await tester.pumpAndSettle();
      expect(editCount, 1);

      // Trigger Delete operation -> confirm dialog -> executes & closes modal
      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();
      expect(find.text('Delete Ana Santos?'), findsOneWidget);

      await tester.tap(find.text('Delete Account').last);
      await tester.pumpAndSettle();
      expect(deleteCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Modern UI plugins (shadcn_ui, lucide_icons, skeletonizer, wolt_modal_sheet, toastification, confetti, lottie) render cleanly',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ToastificationWrapper(
          child: MaterialApp(
            theme: AppTheme.light(),
            builder: (ctx, child) => ShadTheme(
              data: buildTagoloanShadTheme(isDark: false),
              child: child ?? const SizedBox.shrink(),
            ),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ConfettiBurstOverlay(
                  autoPlay: true,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ModernShadCallout(
                          title: 'Live Fleet Engine',
                          badgeText: 'SHADCN',
                          description: 'Modern UI plugins active.',
                          icon: LucideIcons.sparkles,
                          trailing: ModernLottieBadge(
                            assetPath: 'assets/animations/radar_pulse.json',
                            size: 36,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: () => showModernToast(
                            ctx,
                            'Modern toast works!',
                            isSuccess: true,
                          ),
                          child: const Text('Trigger Toast'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () => showModernWoltSheet(
                            ctx,
                            title: 'Modern Sheet',
                            child: const Text('Wolt responsive sheet body'),
                          ),
                          child: const Text('Open Wolt Sheet'),
                        ),
                        const SizedBox(height: 10),
                        const ModernDashboardSkeleton(cardCount: 2),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Live Fleet Engine'), findsOneWidget);
      expect(find.text('SHADCN'), findsOneWidget);

      await tester.tap(find.text('Trigger Toast'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Modern toast works!'), findsOneWidget);
      toastification.dismissAll(delayForAnimation: false);
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.text('Open Wolt Sheet'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Modern Sheet'), findsOneWidget);
      expect(find.text('Wolt responsive sheet body'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Mobile super-app UI (MobileServiceQuickTiles, MobileQuickStatStrip, ModernFloatingNavBar) renders with zero overflow on 320px and 390px phones',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final sz in const [Size(320, 568), Size(390, 844)]) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;

        String selectedService = 'ride';
        int selectedTab = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            builder: (ctx, child) => ShadTheme(
              data: buildTagoloanShadTheme(isDark: false),
              child: child ?? const SizedBox.shrink(),
            ),
            home: StatefulBuilder(
              builder: (ctx, setLocal) => Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MobileServiceQuickTiles(
                        selectedValue: selectedService,
                        onSelected: (v) => setLocal(() => selectedService = v),
                        options: const [
                          MobileServiceOption(
                            value: 'ride',
                            label: 'Pa-Ride',
                            subtitle: 'Book a ride',
                            icon: LucideIcons.bike,
                            accent: BrandColors.primary,
                            badge: 'FAST',
                          ),
                          MobileServiceOption(
                            value: 'pasugo',
                            label: 'Pa-Sugo',
                            subtitle: 'Buy & deliver',
                            icon: LucideIcons.shoppingBag,
                            accent: BrandColors.emerald,
                            badge: 'NEW',
                          ),
                          MobileServiceOption(
                            value: 'deliver',
                            label: 'Pa-Deliver',
                            subtitle: 'Send parcel',
                            icon: LucideIcons.package,
                            accent: BrandColors.violet,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const MobileQuickStatStrip(
                        stats: [
                          (
                            label: 'Wallet',
                            value: '₱350.00',
                            icon: LucideIcons.wallet,
                            accent: BrandColors.emerald,
                          ),
                          (
                            label: 'Points',
                            value: '420 pts',
                            icon: LucideIcons.sparkles,
                            accent: BrandColors.primary,
                          ),
                          (
                            label: 'Tier',
                            value: 'GOLD',
                            icon: LucideIcons.trophy,
                            accent: BrandColors.amber,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                bottomNavigationBar: ModernFloatingNavBar(
                  selectedIndex: selectedTab,
                  onSelected: (i) => setLocal(() => selectedTab = i),
                  items: const [
                    FloatingNavItem(
                      icon: LucideIcons.mapPin,
                      label: 'Ride',
                      badgeCount: 2,
                    ),
                    FloatingNavItem(icon: LucideIcons.route, label: 'Trips'),
                    FloatingNavItem(icon: LucideIcons.trophy, label: 'Rewards'),
                    FloatingNavItem(icon: LucideIcons.wallet, label: 'Wallet'),
                    FloatingNavItem(icon: LucideIcons.user, label: 'Profile'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Mobile super-app UI overflowed at ${sz.width}x${sz.height}',
        );

        await tester.tap(find.text('Pa-Sugo'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(selectedService, 'pasugo');

        await tester.tap(find.text('Rewards'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(selectedTab, 2);
      }
    },
  );

  testWidgets(
    'Unified showModernCrudModal and showModernConfirmModal work smoothly on mobile and desktop without overflow',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final sz in const [Size(390, 844), Size(1280, 800)]) {
        tester.view.physicalSize = sz;
        tester.view.devicePixelRatio = 1.0;

        String? savedValue;
        bool? confirmResult;
        final ctrl = TextEditingController();

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Column(
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        savedValue = await showModernCrudModal<String>(
                          ctx,
                          title: 'Create Item',
                          subtitle: 'Unified CRUD modal form',
                          icon: LucideIcons.plus,
                          accentColor: BrandColors.primary,
                          primaryLabel: 'Save Item',
                          validate: () => ctrl.text.trim().isNotEmpty,
                          bodyBuilder: (_, _) => TextField(
                            controller: ctrl,
                            decoration: const InputDecoration(
                              labelText: 'Item Name',
                            ),
                          ),
                          onPrimary: (_) async => ctrl.text.trim(),
                        );
                      },
                      child: const Text('Open CRUD'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        confirmResult = await showModernConfirmModal(
                          ctx,
                          title: 'Delete Record?',
                          message: 'This removes the test item permanently.',
                          confirmLabel: 'Confirm Delete',
                        );
                      },
                      child: const Text('Open Confirm'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open CRUD modal & verify validation keeps modal open when empty
        await tester.tap(find.text('Open CRUD'));
        await tester.pumpAndSettle();
        expect(find.text('Create Item'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Save Item'));
        await tester.pumpAndSettle();
        expect(find.text('Create Item'), findsOneWidget);
        expect(savedValue, isNull);

        // Enter text and submit cleanly
        await tester.enterText(find.byType(TextField), 'Jollibee Chickenjoy');
        await tester.tap(find.text('Save Item'));
        await tester.pumpAndSettle();
        expect(savedValue, 'Jollibee Chickenjoy');
        expect(tester.takeException(), isNull);

        // 2. Open Confirm modal -> Confirm returns true
        await tester.tap(find.text('Open Confirm'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Record?'), findsOneWidget);
        await tester.tap(find.text('Confirm Delete'));
        await tester.pumpAndSettle();
        expect(confirmResult, isTrue);
        expect(tester.takeException(), isNull);

        ctrl.dispose();
      }
    },
  );

  testWidgets(
    'New-account App Walkthrough triggers for new Passenger & Rider accounts, persists completion, and renders overflow-free on 320px and 390px phones',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      // 1. Verify persistence rules for new Passenger & Rider accounts
      AppWalkthroughStorage.markNewlyRegistered('usr_new_pax_1');
      expect(
        await AppWalkthroughStorage.shouldAutoTrigger(
          userId: 'usr_new_pax_1',
          role: 'passenger',
          createdAtIso: DateTime.now().toIso8601String(),
          hasExistingActivity: false,
        ),
        isTrue,
      );
      expect(
        await AppWalkthroughStorage.shouldAutoTrigger(
          userId: 'usr_new_rider_1',
          role: 'rider',
          createdAtIso: DateTime.now().toIso8601String(),
          hasExistingActivity: false,
        ),
        isTrue,
      );

      // 2. Render & walk through Passenger guide on compact 320x568 phone
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;

      int? paxTargetTab;
      int? riderTargetTab;
      int replayTaps = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        paxTargetTab = await showAppWalkthroughModal(
                          ctx,
                          role: 'passenger',
                          userName: 'Maria Cruz',
                          userId: 'usr_new_pax_1',
                        );
                      },
                      child: const Text('Launch Passenger Guide'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        riderTargetTab = await showAppWalkthroughModal(
                          ctx,
                          role: 'rider',
                          userName: 'Juan Dela Cruz',
                          userId: 'usr_new_rider_1',
                          isRiderPendingVerification: true,
                        );
                      },
                      child: const Text('Launch Rider Guide'),
                    ),
                    const SizedBox(height: 12),
                    AppWalkthroughReplayCard(
                      role: 'passenger',
                      onLaunch: () => replayTaps++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Replay card works
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(replayTaps, 1);

      // Step through all 6 Passenger slides
      await tester.tap(find.text('Launch Passenger Guide'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('PASSENGER QUICK START'), findsOneWidget);
      expect(find.text('Welcome to Tagoloan Ride, Maria!'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (int step = 0; step < 5; step++) {
        await tester.tap(find.text('Next Step'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Start Using App'), findsOneWidget);
      await tester.tap(find.text('Start Using App'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(paxTargetTab, 4);

      // After completing, auto-trigger returns false for this account
      expect(
        await AppWalkthroughStorage.shouldAutoTrigger(
          userId: 'usr_new_pax_1',
          role: 'passenger',
          createdAtIso: DateTime.now().toIso8601String(),
          hasExistingActivity: false,
        ),
        isFalse,
      );

      // 3. Step through all 6 Rider slides (pending verification -> routes to Profile tab 4)
      tester.view.physicalSize = const Size(390, 844);
      await tester.tap(find.text('Launch Rider Guide'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('RIDER QUICK START'), findsOneWidget);
      expect(find.text('Welcome to the Fleet, Juan!'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (int step = 0; step < 5; step++) {
        await tester.tap(find.text('Next Step'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Go to Verification'), findsOneWidget);
      await tester.tap(find.text('Go to Verification'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(riderTargetTab, 4);
      expect(tester.takeException(), isNull);

      expect(
        await AppWalkthroughStorage.shouldAutoTrigger(
          userId: 'usr_new_rider_1',
          role: 'rider',
          createdAtIso: DateTime.now().toIso8601String(),
          hasExistingActivity: false,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'Phase 12 Tagoloan Rush UI: RushCustomerBoard, RushRiderBoard, AdminRushModulesPanel, and expanded Tagoloan Rosario map bounds render cleanly',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Verify Barangay Rosario (8.5368, 124.8305) is no longer clipped by map bounds
      final rosarioPt = projectTagoloanLatLngToPercent(8.5368, 124.8305);
      expect(rosarioPt.x, lessThan(95.0));
      expect(rosarioPt.x, greaterThan(80.0));

      const paxSession = AuthSession(
        token: 'tok_pax',
        user: PublicUser(
          id: 'usr_pax_1',
          role: 'passenger',
          fullName: 'Maria Santos',
          email: 'maria@tagoloan.ph',
          phone: '+639171112222',
          avatarUrl: '',
          status: 'active',
          verified: true,
          permissions: [],
          createdAt: '2026-12-10T00:00:00Z',
        ),
      );
      const riderSession = AuthSession(
        token: 'tok_rider',
        user: PublicUser(
          id: 'usr_rider_1',
          role: 'rider',
          fullName: 'Carlos Santos',
          email: 'carlos@tagoloan.ph',
          phone: '+639173334444',
          avatarUrl: '',
          status: 'active',
          verified: true,
          permissions: [],
          createdAt: '2026-12-10T00:00:00Z',
        ),
      );

      // 2. RushCustomerBoard & RushRiderBoard on compact 320x568 phone
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  RushCustomerBoard(
                    api: ApiClient(),
                    wsEvents: const Stream<WsEvent>.empty(),
                    session: paxSession,
                    onSnack: (_, {bool isError = false}) {},
                  ),
                  const SizedBox(height: 16),
                  RushRiderBoard(
                    api: ApiClient(),
                    wsEvents: const Stream<WsEvent>.empty(),
                    session: riderSession,
                    isLockedPendingApproval: false,
                    onSnack: (_, {bool isError = false}) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Create Service Request'), findsOneWidget);
      expect(find.text('Update Current Barangay / Landmark'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 3. AdminRushModulesPanel across Terminals, Coverage, Policies, Research on 1280x800 desktop
      tester.view.physicalSize = const Size(1280, 800);
      final sampleOverview = RushAdminOverview(
        metrics: const RushAdminMetrics(
          totalCustomers: 10,
          verifiedRiders: 3,
          unverifiedRiders: 1,
          availableVerifiedRiders: 2,
          ridersOnTransactions: 1,
          pendingRequests: 1,
          confirmedBookings: 1,
          activeTransactions: 1,
          completedTransactions: 5,
          cancelledTransactions: 0,
          verifiedTerminals: 0,
          totalTerminals: 4,
          activeServiceAreas: 0,
          totalBarangays: 10,
          confirmedFarePolicies: 0,
          pendingFarePolicies: 4,
        ),
        barangays: const [
          BarangayRecord(
            id: 'brgy_rosario',
            name: 'Rosario',
            lat: 8.5368,
            lng: 124.8305,
            population2020: 1130,
            source: 'PhilAtlas',
            verifiedDate: '2026-12-10',
          ),
        ],
        serviceAreas: const [
          ServiceAreaRecord(
            barangayId: 'brgy_rosario',
            barangayName: 'Rosario',
            overallStatus: 'pending_confirmation',
            services: {
              'pasakay': 'pending_confirmation',
              'pasugo': 'pending_confirmation',
              'pabili': 'pending_confirmation',
              'pickup': 'pending_confirmation',
            },
            terminalIds: [],
            notes: 'Pending confirmation',
            updatedAt: '2026-12-10T00:00:00Z',
          ),
        ],
        terminals: const [
          TerminalRecord(
            id: 'term_1',
            name: 'Tagoloan Public Market Transport Area',
            category: 'public_transport',
            address: 'Poblacion, Tagoloan',
            barangayId: 'brgy_poblacion',
            barangayName: 'Poblacion',
            landmark: 'New Tagoloan Public Market',
            lat: null,
            lng: null,
            transportType: 'Habal-habal hub',
            isMotorcycleTerminal: true,
            rushAffiliation: 'unconfirmed',
            serviceTypes: [],
            operatingHours: 'Pending confirmation',
            status: 'inactive',
            verificationStatus: 'PARTIALLY VERIFIED',
            source: 'PIA News',
            lastVerifiedDate: '2026-12-10',
            assignedRiderIds: [],
          ),
        ],
        farePolicies: const [
          FarePolicyRecord(
            serviceType: 'pabili',
            label: 'Pabili (Buy & Deliver on Behalf)',
            status: 'pending_configuration',
            paymentMethods: ['cash'],
            notes: 'Pending admin confirmation',
            updatedAt: '2026-12-10T00:00:00Z',
          ),
        ],
        farePolicyHistory: const [],
        announcements: const [],
        verificationSources: const [
          VerificationSourceRecord(
            id: 'vsrc_1',
            subject: 'SLHBTC Tagoloan Terminal (Excluded Lead)',
            category: 'terminal',
            status: 'VERIFIED',
            summary: 'Industrial bulk cargo port, not habal-habal.',
            sourceRef: 'ism-isps.com',
            lastCheckedDate: '2026-12-10',
          ),
        ],
        serviceRequests: const [],
      );

      for (final sec in const [
        'terminals',
        'barangays',
        'coverage',
        'policies',
        'research',
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AdminRushModulesPanel(
                  section: sec,
                  api: ApiClient(),
                  overview: sampleOverview,
                  onRefresh: () async {},
                  onSnack: (_, {bool isError = false}) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          tester.takeException(),
          isNull,
          reason: 'AdminRushModulesPanel($sec) threw an exception',
        );
      }
    },
  );

  testWidgets(
    'Section 11 Interactive Onboarding UI: EN/Cebuano 13/14-step tutorial, Spotlight Guided Tour, Zero-Risk Practice Mode, Help Center & Admin Panel',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      final sampleSteps = const [
        OnboardingStepModel(
          id: 'pax_01_welcome',
          role: 'passenger',
          order: 1,
          category: 'getting_started',
          stepTag: 'STEP 1 OF 2',
          titleEn: 'Welcome to Tagoloan Rides!',
          titleCeb: 'Maayong Pag-abot sa Tagoloan Rides!',
          descriptionEn: 'Book Pasakay, Pasugo, Pabili & Pick-Up with rider choice.',
          descriptionCeb: 'Pag-book og Pasakay, Pasugo, Pabili ug Pick-Up.',
          bulletsEn: ['Choose your preferred verified rider.'],
          bulletsCeb: ['Ikaw mismo ang mopili sa rider.'],
          whereToGo: 'Home Tab',
          targetTabIndex: 0,
          iconKey: 'sparkles',
          accentHex: '#2563EB',
          enabled: true,
          minVersion: 1,
        ),
        OnboardingStepModel(
          id: 'pax_02_complete',
          role: 'passenger',
          order: 2,
          category: 'completion',
          stepTag: 'STEP 2 OF 2',
          titleEn: "You're Ready to Use Tagoloan Rides!",
          titleCeb: 'Andam na Ka Mogamit sa Tagoloan Rides!',
          descriptionEn: 'Start exploring or try Practice Mode.',
          descriptionCeb: 'Magsugod na o sulayi ang Practice Mode.',
          bulletsEn: ['Zero real bookings in practice mode.'],
          bulletsCeb: ['Walay tinuod nga booking sa practice mode.'],
          whereToGo: 'Dashboard',
          targetTabIndex: 0,
          iconKey: 'rocket',
          accentHex: '#10B981',
          enabled: true,
          minVersion: 1,
        ),
      ];

      // 1. Test Synced Onboarding Modal + EN/Cebuano toggle + Spotlight Tour + Practice Mode on compact 320x568 phone
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;

      final targetBtnKey = GlobalKey();
      OnboardingOutcome? outcome;
      bool tourFinished = false;
      bool practiceFinished = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    ElevatedButton(
                      key: targetBtnKey,
                      onPressed: () async {
                        outcome = await showSyncedRoleOnboardingModal(
                          ctx,
                          api: ApiClient(),
                          role: 'passenger',
                          userId: 'usr_test_onb',
                          steps: sampleSteps,
                          persistToBackend: false,
                        );
                      },
                      child: const Text('Open Synced Onboarding'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        tourFinished = await showInteractiveGuidedTour(
                          ctx,
                          stops: [
                            GuidedTourStop(
                              targetKey: targetBtnKey,
                              stepBadge: 'STOP 1',
                              title: 'Highlighted Real Button',
                              description: 'Actual widget spotlight test.',
                              icon: LucideIcons.sparkles,
                            ),
                          ],
                        );
                      },
                      child: const Text('Open Live UI Tour'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        practiceFinished = await showOnboardingPracticeMode(
                          ctx,
                          role: 'passenger',
                        );
                      },
                      child: const Text('Open Practice Sandbox'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Synced Onboarding -> toggle EN to Cebuano -> Next -> Finish
      await tester.tap(find.text('Open Synced Onboarding'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Welcome to Tagoloan Rides!'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('EN'));
      await tester.pump();
      expect(find.text('Maayong Pag-abot sa Tagoloan Rides!'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Start Exploring'), findsOneWidget);
      await tester.tap(find.text('Start Exploring'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(outcome?.completed, isTrue);
      expect(tester.takeException(), isNull);

      // Open Spotlight Guided Tour highlighting actual target widget
      await tester.tap(find.text('Open Live UI Tour'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Highlighted Real Button'), findsOneWidget);
      await tester.tap(find.text('Finish Tour'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tourFinished, isTrue);
      expect(tester.takeException(), isNull);

      // Open Practice Mode Sandbox (Passenger 5 steps -> clearly labeled DEMO ONLY)
      await tester.tap(find.text('Open Practice Sandbox'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('PRACTICE MODE · DEMO ONLY'), findsOneWidget);
      for (int i = 0; i < 4; i++) {
        await tester.tap(find.text('Continue Practice'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Finish Practice'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(practiceFinished, isTrue);

      // 2. HelpLearningCenterScreen + AdminOnboardingPanel render cleanly
      tester.view.physicalSize = const Size(390, 844);
      final meData = OnboardingMeResponse(
        enabled: true,
        configVersion: 1,
        shouldAutoShow: false,
        isUpdateOnly: false,
        steps: sampleSteps,
        unseenNewSteps: const [],
        progress: const OnboardingProgressModel(
          userId: 'usr_test_onb',
          role: 'passenger',
          status: 'in_progress',
          completedVersion: 0,
          currentStep: 1,
          completedStepIds: ['pax_01_welcome'],
          guidedTourCompleted: true,
          practiceCompleted: true,
          language: 'en',
          updatedAt: '2026-12-10T00:00:00Z',
        ),
        faqs: const [
          OnboardingFaqModel(
            id: 'faq_1',
            role: 'all',
            category: 'Booking',
            questionEn: 'How does Tagoloan Rush work?',
            answerEn: 'Post request, compare riders, choose and confirm BOOKED.',
            questionCeb: 'Unsaon pag-book?',
            answerCeb: 'Post request ug pilia ang rider.',
            enabled: true,
          ),
        ],
        safetyBannerEn: 'Verify official rider badge.',
        safetyBannerCeb: 'Siguroha ang badge.',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: HelpLearningCenterScreen(
            api: ApiClient(),
            role: 'passenger',
            initialData: meData,
            onResumeOrReplayTutorial: () {},
            onRestartTutorial: () {},
            onLaunchGuidedTour: () {},
            onLaunchPracticeMode: () {},
            onOpenSingleStep: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resume Tutorial'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('How does Tagoloan Rush work?'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('How does Tagoloan Rush work?'), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: AdminOnboardingPanel(
                api: ApiClient(),
                overview: AdminOnboardingOverview(
                  version: 1,
                  enabled: true,
                  passengerSteps: sampleSteps,
                  riderSteps: sampleSteps,
                  faqs: const [],
                  safetyBannerEn: 'Stay safe',
                  safetyBannerCeb: 'Pag-amping',
                  totalTrackedUsers: 4,
                  completedCount: 2,
                  inProgressCount: 1,
                  skippedCount: 1,
                  notStartedCount: 0,
                  guidedTourCompletedCount: 2,
                  practiceCompletedCount: 1,
                ),
                onRefresh: () async {},
                onSnack: (_, {bool isError = false}) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('First-Time Onboarding & Step-by-Step Tutorial Manager'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Live animated pointing app tour transitions real tabs, glides spotlight, switches EN/Bisaya, and renders overflow-free at 320px',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final tab0Key = GlobalKey();
      final tab1Key = GlobalKey();
      int activeTab = 0;
      GuidedTourResult? tourResult;
      final visitedSteps = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: StatefulBuilder(
            builder: (ctx, setState) => Scaffold(
              appBar: AppBar(title: Text('Tab $activeTab')),
              body: Column(
                children: [
                  if (activeTab == 0)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: ElevatedButton(
                        key: tab0Key,
                        onPressed: () {},
                        child: const Text('Rush Board Target'),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 320, left: 12, right: 12),
                      child: ElevatedButton(
                        key: tab1Key,
                        onPressed: () {},
                        child: const Text('Rewards Tab Target'),
                      ),
                    ),
                  ElevatedButton(
                    onPressed: () async {
                      tourResult = await showLiveAppIntroductionTour(
                        ctx,
                        onStepChanged: (idx, _, _) async => visitedSteps.add(idx),
                        stops: [
                          GuidedTourStop(
                            targetKey: tab0Key,
                            stepBadge: 'STEP ONE',
                            stepBadgeCeb: 'UNANG LAKANG',
                            title: 'Pick Your Service',
                            titleCeb: 'Pilia ang Serbisyo',
                            description: 'Pointing straight at Rush Board.',
                            descriptionCeb: 'Nagtudlo sa Rush Board.',
                            pointerLabel: 'Switch services here',
                            pointerLabelCeb: 'Ilis dinhi',
                            icon: Icons.explore,
                            onBeforeShow: () async => setState(() => activeTab = 0),
                          ),
                          GuidedTourStop(
                            targetKey: tab1Key,
                            stepBadge: 'STEP TWO',
                            stepBadgeCeb: 'IKADUHANG LAKANG',
                            title: 'Earn Rewards',
                            titleCeb: 'Pagtigom ug Points',
                            description: 'Automatically switched to Tab 1!',
                            descriptionCeb: 'Mibalhin na sa Tab 1!',
                            pointerLabel: 'Rewards right here',
                            pointerLabelCeb: 'Rewards dinhi',
                            icon: Icons.star,
                            onBeforeShow: () async => setState(() => activeTab = 1),
                          ),
                        ],
                      );
                    },
                    child: const Text('Launch Pointing Tour'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch Pointing Tour'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(activeTab, 0);
      expect(find.text('Pick Your Service'), findsOneWidget);
      expect(find.text('Switch services here'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Toggle EN -> Bisaya live inside the floating coachmark bubble
      await tester.tap(find.text('EN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pilia ang Serbisyo'), findsOneWidget);
      expect(find.text('Ilis dinhi'), findsOneWidget);

      // Tap Sunod -> actually transitions app to activeTab == 1 & glides spotlight!
      await tester.tap(find.text('Sunod'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(activeTab, 1);
      expect(find.text('Pagtigom ug Points'), findsOneWidget);
      expect(find.text('Rewards dinhi'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Finish tour
      await tester.tap(find.text('Human & Sugdi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(tourResult?.completed, isTrue);
      expect(tourResult?.language, 'ceb');
      expect(visitedSteps, containsAllInOrder([0, 1]));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Rider Availability Rules modal, 1-min Cooldown Break Banner + Insist Override, and Buy-Again Recommendations model work cleanly at 320px',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 1. Verify Buy-Again & Nearest-Store Recommendations model parsing
      final parsed = PasugoRecommendationsResponse.fromJson({
        'hasPreviousOrders': true,
        'totalSavedOrders': 14,
        'totalSavedItems': 9,
        'buyAgainOrders': [
          {
            'orderId': 'psg_1',
            'storeName': 'Jollibee Tagoloan',
            'category': 'Food & Drinks',
            'storeLocation': {'name': 'Jollibee Tagoloan', 'lat': 8.539, 'lng': 124.754},
            'deliveryLocation': {'name': 'Tagoloan Municipal Hall', 'lat': 8.5394, 'lng': 124.7538},
            'items': [
              {'name': 'Chickenjoy 2pc', 'quantity': 2, 'sizeOrVariant': 'Spicy', 'estimatedPrice': 199, 'instructions': ''},
            ],
            'orderCount': 3,
            'distanceFromRefKm': 0.4,
            'status': 'completed',
          },
        ],
        'sameItemAlternativeStores': [
          {
            'itemName': 'Chickenjoy 2pc',
            'sizeOrVariant': 'Spicy',
            'estimatedPrice': 199,
            'previousStoreName': 'Jollibee Tagoloan',
            'recommendedStoreId': 'store_2',
            'recommendedStoreName': 'McDonald\'s Tagoloan',
            'recommendedCategory': 'Food & Drinks',
            'recommendedLocation': {'name': 'McDonald\'s Tagoloan', 'lat': 8.540, 'lng': 124.755},
            'distanceKm': 0.3,
            'reason': 'Nearest store (0.3 km away) for "Chickenjoy 2pc"',
            'isNearestStore': true,
          },
        ],
        'recentDeliveryLocations': [
          {
            'location': {'name': 'Tagoloan Municipal Hall', 'lat': 8.5394, 'lng': 124.7538},
            'useCount': 5,
            'lastUsedAt': '2026-12-10T00:00:00Z',
          },
        ],
      });
      expect(parsed.hasPreviousOrders, isTrue);
      expect(parsed.totalSavedOrders, 14);
      expect(parsed.buyAgainOrders.first.itemsSummary, contains('Chickenjoy 2pc'));
      expect(parsed.sameItemAlternativeStores.first.isNearestStore, isTrue);

      // 2. Verify Rider Availability Rules Modal + 1-Min Cooldown Banner + Early Override
      bool? agreed;
      bool? insisted;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  SystematicFadeSlideSwitcher(
                    child: RiderCooldownBreakBanner(
                      key: const ValueKey('cooldown_banner'),
                      remainingSeconds: 45,
                      busy: false,
                      onInsistGoOnline: () async {
                        insisted = await showRiderCooldownOverrideModal(
                          ctx,
                          remainingSeconds: 45,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () async {
                      agreed = await showRiderAvailabilityRulesModal(ctx);
                    },
                    child: const Text('Open Rules Modal'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0:45'), findsOneWidget);
      expect(find.text('1-Minute Post-Service Break'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open Availability Rules modal, tick checkbox, confirm
      await tester.tap(find.text('Open Rules Modal'));
      await tester.pumpAndSettle();
      expect(find.text('Availability Commitment & Rules'), findsOneWidget);
      expect(find.text('No Rejection While Available'), findsOneWidget);

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirm & Go Available'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & Go Available'));
      await tester.pumpAndSettle();
      expect(agreed, isTrue);
      expect(tester.takeException(), isNull);

      // Trigger Insist Override modal and confirm
      await tester.tap(find.text('Insist · Go Available Now'));
      await tester.pumpAndSettle();
      expect(find.text('1-Minute Post-Service Break Active'), findsOneWidget);
      await tester.tap(find.text('Yes, I Insist · Go Available'));
      await tester.pumpAndSettle();
      expect(insisted, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

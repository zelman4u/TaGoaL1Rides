import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagoloan_rides/data/models/models.dart';
import 'package:tagoloan_rides/data/models/onboarding_models.dart';
import 'package:tagoloan_rides/data/models/pasugo_recommendations_model.dart';
import 'package:tagoloan_rides/data/models/rush_models.dart';
import 'package:tagoloan_rides/data/services/api_client.dart';
import 'package:tagoloan_rides/data/services/platform_guard.dart';
import 'package:tagoloan_rides/data/services/realtime_service.dart';
import 'package:tagoloan_rides/ui/core/theme/app_theme.dart';
import 'package:tagoloan_rides/ui/core/widgets/modern_ux_kit.dart';
import 'package:tagoloan_rides/ui/core/widgets/motorcycle_splash_loader.dart';
import 'package:tagoloan_rides/ui/features/auth/views/auth_portal_screen.dart';
import 'package:tagoloan_rides/ui/features/messenger/views/messenger_chat_screen.dart';
import 'package:tagoloan_rides/ui/features/messenger/views/messenger_inbox_screen.dart';
import 'package:tagoloan_rides/ui/features/passenger/views/passenger_portal_screen.dart';
import 'package:tagoloan_rides/ui/features/rider/views/rider_portal_screen.dart';

BootstrapConfig _auditConfig() {
  return BootstrapConfig.fromJson({
    'locations': [
      {
        'name': 'Tagoloan Public Market & Transport Terminal',
        'district': 'Poblacion',
        'address': 'National Highway, Poblacion, Tagoloan',
        'lat': 8.5394,
        'lng': 124.7538,
        'mapX': 28,
        'mapY': 44,
      },
      {
        'name': 'Tagoloan Polymedic General Hospital (PHIVIDEC)',
        'district': 'Santa Cruz',
        'address': 'PHIVIDEC Industrial Estate, Santa Cruz',
        'lat': 8.5504,
        'lng': 124.7659,
        'mapX': 58,
        'mapY': 28,
      },
      {
        'name': 'Barangay Baluarte Covered Court & Chapel',
        'district': 'Baluarte',
        'address': 'Zone 3 Baluarte, Tagoloan',
        'lat': 8.5312,
        'lng': 124.7481,
        'mapX': 22,
        'mapY': 65,
      },
    ],
    'categories': [
      {
        'id': 'cat_moto',
        'slug': 'motorcycle',
        'name': 'Express Motorcycle (Habal-Habal)',
        'description': 'Fast motorcycle ride across Tagoloan',
        'baseFareMultiplier': 1.0,
        'perKmMultiplier': 1.0,
        'maxPassengers': 1,
        'defaultImageUrl': 'assets/images/cartoon_fleet/cartoon_xrm_red.jpg',
        'active': true,
      },
      {
        'id': 'cat_tricycle',
        'slug': 'tricycle',
        'name': 'Classic Mindanao Motorela',
        'description': 'Covered Motorela for daily errands',
        'baseFareMultiplier': 1.2,
        'perKmMultiplier': 1.1,
        'maxPassengers': 4,
        'defaultImageUrl': 'assets/images/cartoon_fleet/cartoon_motorela_blue.jpg',
        'active': true,
      },
    ],
    'fareRule': {
      'baseFare': 25,
      'perKmRate': 12,
      'waitingFeePerMin': 3,
      'minimumFare': 30,
      'commissionRate': 0.15,
      'groupDiscountRate': 0.12,
      'cancellationPenalty': 20,
    },
    'settings': {
      'appName': 'Tagoloan Rides',
      'supportPhone': '09171234567',
      'supportEmail': 'support@tagoloanrides.local',
      'maintenanceMode': false,
    },
  });
}

AuthSession _passengerSession() {
  return AuthSession.fromJson({
    'token': 'audit_passenger_token',
    'user': {
      'id': 'usr_pas_audit',
      'role': 'passenger',
      'fullName': 'Maria Clara Dela Cruz-Tagoloan',
      'email': 'mariaclara.delacruz@tagoloan.ph',
      'phone': '+63 917 888 9944',
      'status': 'active',
      'avatarUrl': '',
      'emailVerified': true,
      'twoFactorEnabled': true,
    },
    'passengerProfile': {
      'userId': 'usr_pas_audit',
      'walletBalance': 1425.50,
      'validIdStatus': 'verified',
      'validIdNumber': 'PH-2026-99887766',
      'savedLocations': [
        {
          'id': 'sv_1',
          'label': 'Home',
          'name': 'Barangay Baluarte Covered Court & Chapel',
          'district': 'Baluarte',
          'address': 'Zone 3 Baluarte',
          'lat': 8.5312,
          'lng': 124.7481,
          'mapX': 22,
          'mapY': 65,
        },
      ],
    },
  });
}

AuthSession _riderSession({bool approved = true, bool cooldown = false}) {
  return AuthSession.fromJson({
    'token': 'audit_rider_token',
    'user': {
      'id': 'usr_rdr_audit',
      'role': 'rider',
      'fullName': 'Roberto "Bobby" Villanueva Jr.',
      'email': 'bobby.villanueva@tagoloan.ph',
      'phone': '+63 918 555 2211',
      'status': 'active',
      'avatarUrl': '',
      'emailVerified': true,
      'twoFactorEnabled': false,
    },
    'riderProfile': {
      'userId': 'usr_rdr_audit',
      'isOnline': approved && !cooldown,
      'verificationStatus': approved ? 'approved' : 'pending',
      'rating': 4.94,
      'completedTrips': 128,
      'smoothRideScore': 98,
      'cooldownUntil': cooldown
          ? DateTime.now().add(const Duration(seconds: 42)).toIso8601String()
          : null,
      'currentLocation': {
        'lat': 8.5394,
        'lng': 124.7538,
        'mapX': 28,
        'mapY': 44,
      },
    },
    'vehicle': {
      'id': 'veh_1',
      'riderId': 'usr_rdr_audit',
      'categoryId': 'cat_moto',
      'makeModel': 'Honda XRM 125 Dual Sport Fi',
      'plateNumber': 'TAG-8842',
      'color': 'Fighting Red',
      'year': 2025,
    },
    'documents': [
      {
        'id': 'doc_1',
        'riderId': 'usr_rdr_audit',
        'docType': 'drivers_license',
        'documentNumber': 'K02-19-004821-PRO',
        'status': approved ? 'approved' : 'pending',
        'fileUrl': '',
      },
      {
        'id': 'doc_2',
        'riderId': 'usr_rdr_audit',
        'docType': 'government_id',
        'documentNumber': 'PHL-NAT-9920182736',
        'status': approved ? 'approved' : 'pending',
        'fileUrl': '',
      },
    ],
    'compliance': {
      'requiredDocTypes': [
        'profile_photo',
        'drivers_license',
        'government_id',
        'vehicle_registration',
        'vehicle_photo',
        'franchise_permit',
      ],
      'submittedDocTypes': ['drivers_license', 'government_id'],
      'missingDocTypes': [
        'profile_photo',
        'vehicle_registration',
        'vehicle_photo',
        'franchise_permit',
      ],
      'allRequirementsMet': approved,
      'remainingLabel': approved
          ? 'Verified & Approved'
          : '3 days 14h left to submit remaining docs',
    },
  });
}

class _AuditFakeApiClient extends ApiClient {
  _AuditFakeApiClient({this.includeActiveBooking = false});

  final bool includeActiveBooking;

  static Map<String, dynamic> _sampleBookingJson({
    required String id,
    required String status,
  }) => {
    'id': id,
    'passengerId': 'usr_pas_audit',
    'riderId': 'usr_rdr_audit',
    'categoryId': 'cat_moto',
    'rideMode': 'single',
    'status': status,
    'paymentMethod': 'ewallet',
    'paymentStatus': status == 'completed' ? 'paid' : 'pending',
    'distanceKm': 3.4,
    'estimatedMinutes': 11,
    'finalFare': 75.0,
    'scheduledFor': '2026-12-10T10:30:00Z',
    'createdAt': '2026-12-10T10:15:00Z',
    'pickup': {
      'name': 'Tagoloan Public Market & Transport Terminal',
      'district': 'Poblacion',
      'address': 'National Highway',
      'lat': 8.5394,
      'lng': 124.7538,
      'mapX': 28,
      'mapY': 44,
    },
    'destination': {
      'name': 'Tagoloan Polymedic General Hospital (PHIVIDEC)',
      'district': 'Santa Cruz',
      'address': 'PHIVIDEC Estate',
      'lat': 8.5504,
      'lng': 124.7659,
      'mapX': 58,
      'mapY': 28,
    },
    'fareBreakdown': {
      'baseFare': 25.0,
      'distanceFare': 40.8,
      'waitingFee': 0.0,
      'discountAmount': 0.0,
      'totalFare': 75.0,
      'platformCommission': 11.25,
      'riderNetEarnings': 63.75,
    },
    'category': {
      'id': 'cat_moto',
      'slug': 'motorcycle',
      'name': 'Express Motorcycle (Habal-Habal)',
      'description': 'Fast motorcycle ride',
      'baseFareMultiplier': 1.0,
      'perKmMultiplier': 1.0,
      'maxPassengers': 1,
      'defaultImageUrl': '',
      'active': true,
    },
    'passenger': {
      'id': 'usr_pas_audit',
      'fullName': 'Maria Clara Dela Cruz-Tagoloan',
      'phone': '+63 917 888 9944',
      'avatarUrl': '',
    },
    'rider': {
      'id': 'usr_rdr_audit',
      'fullName': 'Roberto "Bobby" Villanueva Jr.',
      'phone': '+63 918 555 2211',
      'avatarUrl': '',
      'rating': 4.94,
      'smoothRideScore': 98,
      'currentLocation': {'lat': 8.541, 'lng': 124.755, 'mapX': 32, 'mapY': 40},
      'vehicle': {
        'id': 'veh_1',
        'riderId': 'usr_rdr_audit',
        'categoryId': 'cat_moto',
        'makeModel': 'Honda XRM 125 Dual Sport Fi',
        'plateNumber': 'TAG-8842',
        'color': 'Red',
        'year': 2025,
      },
    },
  };

  @override
  Future<WeatherUpdate> getCurrentWeather({bool refresh = false}) async {
    return WeatherUpdate.fromJson({
      'condition': 'rainy',
      'location': 'Tagoloan, Misamis Oriental',
      'headline': 'Light Passing Rain along National Highway',
      'temperatureC': 27.0,
      'humidityPct': 84,
      'advisoryMessage': 'Bring a raincoat — roads near Baluarte & Poblacion are wet.',
      'passengerTip': 'Allow 5 extra minutes for rider arrival during rain.',
      'riderTip': 'Reduce speed on wet pavement and keep parcel waterproofed.',
      'updatedAt': '2026-12-10T10:00:00Z',
    });
  }

  @override
  Future<OnboardingMeResponse> getMyOnboarding() async {
    return OnboardingMeResponse.fromJson({
      'role': 'passenger',
      'onboardingVersion': 1,
      'onboardingEnabled': true,
      'shouldAutoShow': false,
      'hasNewVersionUpdate': false,
      'progress': {
        'userId': 'usr_pas_audit',
        'status': 'completed',
        'completedVersion': 1,
        'currentStepIndex': 0,
        'completedStepIds': <String>[],
        'guidedTourCompleted': true,
        'practiceCompleted': true,
        'preferredLanguage': 'en',
        'updatedAt': '2026-12-10T00:00:00Z',
      },
      'steps': const <Map<String, dynamic>>[],
      'faqs': const <Map<String, dynamic>>[],
      'safetyBannerEn': 'Verify rider identity before boarding.',
      'safetyBannerCeb': 'Susiha ang rider una mosakay.',
    });
  }

  @override
  Future<List<EnrichedBooking>> getMyBookings() async {
    return [
      if (includeActiveBooking)
        EnrichedBooking.fromJson(
          _sampleBookingJson(id: 'bkg_active_1', status: 'arriving'),
        ),
      EnrichedBooking.fromJson(
        _sampleBookingJson(id: 'bkg_done_1', status: 'completed'),
      ),
      EnrichedBooking.fromJson(
        _sampleBookingJson(id: 'bkg_cancel_2', status: 'cancelled'),
      ),
    ];
  }

  @override
  Future<({List<PaymentRecord> payments, List<TransactionRecord> transactions})>
  getMyPayments() async {
    return (
      payments: const <PaymentRecord>[],
      transactions: [
        TransactionRecord.fromJson({
          'id': 'tx_1',
          'userId': 'usr_pas_audit',
          'direction': 'credit',
          'category': 'wallet_topup',
          'amount': 500.0,
          'description': 'Tagoloan E-Wallet Instant Top-Up via GCash Express',
          'createdAt': '2026-12-10T09:15:00Z',
        }),
        TransactionRecord.fromJson({
          'id': 'tx_2',
          'userId': 'usr_pas_audit',
          'direction': 'debit',
          'category': 'ride_fare',
          'amount': 75.0,
          'description': 'Pa-Ride: Public Market → Polymedic General Hospital',
          'createdAt': '2026-12-10T10:15:00Z',
        }),
      ],
    );
  }

  @override
  Future<List<NotificationRecord>> getNotifications() async => const [];

  @override
  Future<List<SupportTicket>> getMyTickets() async {
    return [
      SupportTicket.fromJson({
        'id': 'tkt_1',
        'userId': 'usr_pas_audit',
        'category': 'general',
        'subject': 'Lost Umbrella on Poblacion to Baluarte Trip',
        'description': 'Left a folding blue umbrella in the Motorela basket.',
        'status': 'open',
        'createdAt': '2026-12-10T08:00:00Z',
      }),
    ];
  }

  @override
  Future<
    ({
      double distanceKm,
      List<NearbyDriverOption> options,
      bool fallbackUsed,
      int nearestCount,
    })
  >
  getNearbyDrivers({
    String? categoryId,
    required double pickupLat,
    required double pickupLng,
    required double destLat,
    required double destLng,
    required String rideMode,
    bool includeFallback = true,
  }) async {
    return (
      distanceKm: 3.4,
      fallbackUsed: false,
      nearestCount: 2,
      options: [
        NearbyDriverOption.fromJson({
          'riderId': 'usr_rdr_audit',
          'fullName': 'Roberto "Bobby" Villanueva Jr.',
          'avatarUrl': '',
          'rating': 4.94,
          'completedTrips': 128,
          'distanceToPickupKm': 0.6,
          'etaMinutes': 3,
          'estimatedFare': 75.0,
          'recommendedNearest': true,
          'currentLocation': {
            'lat': 8.540,
            'lng': 124.754,
            'mapX': 30,
            'mapY': 42,
          },
          'vehicle': {
            'id': 'veh_1',
            'riderId': 'usr_rdr_audit',
            'categoryId': 'cat_moto',
            'makeModel': 'Honda XRM 125 Dual Sport Fi',
            'plateNumber': 'TAG-8842',
            'color': 'Red',
            'year': 2025,
          },
          'category': {
            'id': 'cat_moto',
            'slug': 'motorcycle',
            'name': 'Express Motorcycle',
            'description': 'Fast',
            'baseFareMultiplier': 1.0,
            'perKmMultiplier': 1.0,
            'maxPassengers': 1,
            'defaultImageUrl': '',
            'active': true,
          },
        }),
      ],
    );
  }

  @override
  Future<GamificationDashboard> getMyGamification() async {
    return GamificationDashboard.fromJson({
      'account': {
        'userId': 'usr_pas_audit',
        'role': 'passenger',
        'currentTierSlug': 'gold',
        'availablePoints': 1250,
        'lifetimePoints': 3480,
        'redeemedPoints': 2230,
        'currentStreak': 7,
        'monthlyScore': 218.5,
        'referralCode': 'TAGOLOAN-MARIACLARA',
      },
      'currentTier': {
        'slug': 'gold',
        'name': 'Gold Passenger',
        'minPoints': 1000,
        'minRides': 20,
        'pointsMultiplier': 1.5,
        'benefits': ['Priority Offers', 'Special Vouchers', '1.5x Points'],
      },
      'nextTier': {
        'slug': 'platinum',
        'name': 'Platinum Passenger',
        'minPoints': 5000,
        'minRides': 60,
        'pointsMultiplier': 2.0,
        'benefits': ['VIP Perks'],
      },
      'progressToNextPct': 64,
      'pointsToNextTier': 1520,
      'ridesToNextTier': 12,
      'completedRides': 48,
      'currentRank': 2,
      'promoCampaign': {
        'active': true,
        'name': 'Tagoloan Fiesta Weekend',
        'multiplier': 2.0,
      },
      'riderPerformance': {
        'score': 242.5,
        'verifiedRides': 42,
        'rating': 4.95,
        'completionRatePct': 98.0,
        'safetyScore': 100.0,
      },
      'allAchievementDefs': [
        {
          'slug': 'first_ride',
          'name': 'First Tagoloan Ride',
          'description': 'Complete your first verified trip in Tagoloan.',
          'iconKey': 'motorcycle',
          'bonusPoints': 50,
          'limitedTime': false,
        },
        {
          'slug': 'fiesta_streak',
          'name': 'Fiesta Streak Champion',
          'description': 'Book 7 consecutive days of rides.',
          'iconKey': 'flame',
          'bonusPoints': 200,
          'limitedTime': true,
        },
      ],
      'achievements': [
        {
          'slug': 'first_ride',
          'name': 'First Tagoloan Ride',
          'unlockedAt': '2026-12-01T00:00:00Z',
        },
      ],
      'challenges': [
        {
          'id': 'ch_1',
          'cadence': 'weekly',
          'title': 'Complete 5 Verified Tagoloan Rides This Week',
          'description': 'Book any Pa-Ride or Pa-Sugo order around Tagoloan.',
          'targetCount': 5,
          'currentCount': 3,
          'bonusPoints': 150,
          'completed': false,
        },
      ],
      'availableVouchers': [
        {
          'id': 'vch_1',
          'title': '₱35 Off Poblacion-to-PHIVIDEC Express Ride',
          'description': 'Valid for any motorcycle or Motorela trip.',
          'discountPhp': 35.0,
          'pointsCost': 300,
          'minTierSlug': 'silver',
          'stock': 25,
          'active': true,
        },
      ],
      'myVouchers': [
        {
          'id': 'red_1',
          'voucherId': 'vch_1',
          'voucherTitle': '₱35 Off Poblacion-to-PHIVIDEC Express Ride',
          'code': 'TR-GOLD-8842',
          'status': 'available',
          'redeemedAt': '2026-12-09T12:00:00Z',
        },
      ],
      'transactions': [
        {
          'id': 'gtx_1',
          'type': 'ride_reward',
          'pointsDelta': 50,
          'description': 'Completed verified ride #bkg_done_1',
          'createdAt': '2026-12-10T10:15:00Z',
        },
      ],
      'monthlyAwards': [
        {
          'id': 'awd_1',
          'monthKey': '2026-12',
          'awardType': 'passenger_of_the_month',
          'userId': 'usr_pas_audit',
          'fullName': 'Maria Clara Dela Cruz-Tagoloan',
          'avatarUrl': '',
          'tierSlug': 'gold',
          'score': 218.5,
          'bonusPoints': 500,
          'summary': 'Top loyal Tagoloan passenger · 48 rides',
          'announcedAt': '2026-12-08T00:00:00Z',
        },
      ],
    });
  }

  @override
  Future<LeaderboardResponse> getLeaderboard({
    required String role,
    required String category,
    String? monthKey,
  }) async {
    return LeaderboardResponse.fromJson({
      'monthKey': '2026-12',
      'role': role,
      'category': category,
      'availableMonths': ['2026-12', '2026-11'],
      'entries': [
        {
          'monthKey': '2026-12',
          'role': role,
          'category': category,
          'userId': 'usr_1',
          'fullName': 'Roberto "Bobby" Villanueva Jr.',
          'avatarUrl': '',
          'tierSlug': 'platinum',
          'rank': 1,
          'score': 285.0,
          'metricValue': 285.0,
          'metricLabel': '285.0 pts',
          'verifiedRides': 54,
          'rating': 4.97,
        },
        {
          'monthKey': '2026-12',
          'role': role,
          'category': category,
          'userId': 'usr_pas_audit',
          'fullName': 'Maria Clara Dela Cruz-Tagoloan',
          'avatarUrl': '',
          'tierSlug': 'gold',
          'rank': 2,
          'score': 218.5,
          'metricValue': 218.5,
          'metricLabel': '218.5 pts',
          'verifiedRides': 48,
          'rating': 4.92,
        },
        {
          'monthKey': '2026-12',
          'role': role,
          'category': category,
          'userId': 'usr_3',
          'fullName': 'Jomar Santos',
          'avatarUrl': '',
          'tierSlug': 'silver',
          'rank': 3,
          'score': 164.0,
          'metricValue': 164.0,
          'metricLabel': '164.0 pts',
          'verifiedRides': 31,
          'rating': 4.88,
        },
      ],
    });
  }

  @override
  Future<
    ({
      List<ChatConversationModel> conversations,
      int totalUnread,
      MessengerConfigModel config,
    })
  >
  getMessengerConversations({
    String? search,
    bool includeArchived = false,
  }) async {
    return (
      totalUnread: 2,
      config: MessengerConfigModel.fromJson({
        'maxPhotoSizeMb': 5,
        'retentionDays': 90,
      }),
      conversations: [
        ChatConversationModel.fromJson({
          'id': 'conv_1',
          'contextType': 'pasugo',
          'contextId': 'PSG-2026-0091',
          'passengerId': 'usr_pas_audit',
          'riderId': 'usr_rdr_audit',
          'passengerName': 'Maria Clara Dela Cruz-Tagoloan',
          'riderName': 'Roberto "Bobby" Villanueva Jr.',
          'unreadCount': 2,
          'muted': false,
          'archived': false,
          'lastMessagePreview': 'Maam naa na ko diri sa Jollibee Tagoloan counter!',
          'lastMessageAt': '2026-12-10T10:20:00Z',
          'updatedAt': '2026-12-10T10:20:00Z',
          'counterpart': {
            'id': 'usr_rdr_audit',
            'fullName': 'Roberto "Bobby" Villanueva Jr.',
            'role': 'rider',
            'avatarUrl': '',
            'isOnline': true,
          },
        }),
      ],
    );
  }

  @override
  Future<RushDirectoryResponse> getRushDirectory() async {
    return RushDirectoryResponse.fromJson({
      'barangays': [
        {'id': 'b1', 'name': 'Poblacion'},
        {'id': 'b2', 'name': 'Baluarte'},
        {'id': 'b3', 'name': 'Santa Cruz'},
      ],
      'terminals': const [],
      'serviceAreas': const [],
      'farePolicies': const [],
      'announcements': [
        {
          'id': 'ann_1',
          'title': 'Tagoloan Rush Official Operating Advisory',
          'body': 'Always check the Verified Rider badge before confirming BOOKED.',
          'active': true,
        },
      ],
    });
  }

  @override
  Future<List<RushServiceRequest>> getMyRushRequests() async => _sampleRushRequests();

  @override
  Future<List<RushServiceRequest>> getRiderRushRequests() async => _sampleRushRequests();

  List<RushServiceRequest> _sampleRushRequests() => [
    RushServiceRequest.fromJson({
      'id': 'rush_1',
      'customerId': 'usr_pas_audit',
      'customerDisplayName': 'Anonymous Customer',
      'customerPhone': '',
      'serviceType': 'pabili',
      'title': 'Pabili 2pc Spicy Chickenjoy + Large Fries at Jollibee Poblacion',
      'description': 'Please request extra gravy and deliver near Baluarte Basketball Court.',
      'pickupBarangay': 'Poblacion',
      'pickupLocation': 'Jollibee Tagoloan National Highway Branch',
      'destinationBarangay': 'Baluarte',
      'destinationLocation': 'Zone 3 Baluarte near Basketball Court & Chapel',
      'status': 'open',
      'isAnonymous': true,
      'createdAt': '2026-12-10T10:05:00Z',
      'agreedPricingSnapshot': {
        'serviceType': 'pabili',
        'isConfirmed': false,
      },
      'responses': [
        {
          'id': 'resp_1',
          'riderId': 'usr_rdr_audit',
          'riderName': 'Roberto "Bobby" Villanueva Jr.',
          'officialLogoVerified': true,
          'reportedBarangay': 'Poblacion',
          'reportedLandmark': 'Beside Tagoloan Public Market Gate 2',
          'locationSource': 'gps',
          'locationStale': false,
          'etaNote': '3 mins away from Jollibee',
          'message': 'Available now! I am right across Poblacion Plaza.',
          'status': 'submitted',
          'createdAt': '2026-12-10T10:06:00Z',
        },
      ],
    }),
  ];

  @override
  Future<({List<PasugoStore> stores, PasugoConfig config})>
  getPasugoDirectory({String? query, String? category}) async {
    return (
      config: PasugoConfig.fromJson({
        'serviceFee': 25,
        'baseDeliveryFee': 30,
        'perKmDeliveryRate': 10,
        'groupHandlingFee': 15,
        'maxPurchaseLimit': 3000,
        'permittedCategories': ['Food & Drinks', 'Groceries', 'Pharmacy & Medicine'],
      }),
      stores: [
        PasugoStore.fromJson({
          'id': 'st_1',
          'name': 'Jollibee Tagoloan National Highway',
          'category': 'Food & Drinks',
          'barangay': 'Poblacion',
          'openHours': '06:00 - 22:00',
          'lat': 8.5394,
          'lng': 124.7538,
          'mapX': 28,
          'mapY': 44,
        }),
      ],
    );
  }

  @override
  Future<List<PasugoRequest>> getMyPasugoRequests() async => [_samplePasugo()];

  @override
  Future<PasugoRecommendationsResponse> getPasugoRecommendations({
    double? lat,
    double? lng,
  }) async {
    return PasugoRecommendationsResponse.fromJson({
      'hasPreviousOrders': true,
      'totalSavedOrders': 6,
      'totalSavedItems': 11,
      'buyAgainOrders': [
        {
          'orderId': 'psg_1',
          'storeName': 'Jollibee Tagoloan National Highway',
          'category': 'Food & Drinks',
          'storeLocation': {
            'name': 'Jollibee Tagoloan National Highway',
            'district': 'Poblacion',
            'lat': 8.5394,
            'lng': 124.7538,
          },
          'deliveryLocation': {
            'name': 'Barangay Baluarte Covered Court & Chapel',
            'district': 'Baluarte',
            'lat': 8.5312,
            'lng': 124.7481,
          },
          'items': [
            {
              'name': '2pc Chickenjoy Value Meal',
              'quantity': 2,
              'sizeOrVariant': 'Spicy + Regular Coke',
              'estimatedPrice': 199,
              'instructions': 'Extra gravy',
            },
          ],
          'orderCount': 4,
          'distanceFromRefKm': 0.5,
          'paymentMethod': 'cash',
          'status': 'completed',
        },
      ],
      'sameItemAlternativeStores': [
        {
          'itemName': '2pc Chickenjoy Value Meal',
          'sizeOrVariant': 'Spicy',
          'estimatedPrice': 199,
          'previousStoreName': 'Jollibee Tagoloan National Highway',
          'recommendedStoreId': 'st_2',
          'recommendedStoreName': 'McDonald\'s Tagoloan Crossing Branch',
          'recommendedCategory': 'Food & Drinks',
          'recommendedLocation': {
            'name': 'McDonald\'s Tagoloan Crossing',
            'lat': 8.540,
            'lng': 124.755,
          },
          'distanceKm': 0.3,
          'reason': 'Nearest alternative store (0.3 km away)',
          'isNearestStore': true,
        },
      ],
      'recentDeliveryLocations': [
        {
          'location': {
            'name': 'Barangay Baluarte Covered Court & Chapel',
            'district': 'Baluarte',
            'lat': 8.5312,
            'lng': 124.7481,
          },
          'useCount': 4,
          'lastUsedAt': '2026-12-10T00:00:00Z',
        },
      ],
    });
  }

  @override
  Future<
    ({
      bool verificationBlocked,
      List<PasugoRequest> availableRequests,
      List<PasugoRequest> myRequests,
    })
  >
  getRiderPasugoRequests() async {
    return (
      verificationBlocked: false,
      availableRequests: [_samplePasugo(status: 'searching_for_rider')],
      myRequests: [_samplePasugo(status: 'purchasing_items')],
    );
  }

  PasugoRequest _samplePasugo({String status = 'purchasing_items'}) {
    return PasugoRequest.fromJson({
      'id': 'PSG-2026-0091',
      'customerId': 'usr_pas_audit',
      'customerName': 'Maria Clara Dela Cruz-Tagoloan',
      'customerContact': '+63 917 888 9944',
      'riderId': status == 'searching_for_rider' ? null : 'usr_rdr_audit',
      'riderName': status == 'searching_for_rider'
          ? null
          : 'Roberto "Bobby" Villanueva Jr.',
      'riderPhone': '+63 918 555 2211',
      'serviceMode': 'standard',
      'category': 'Food & Drinks',
      'storeName': 'Jollibee Tagoloan National Highway',
      'status': status,
      'paymentMethod': 'cash',
      'distanceKm': 2.1,
      'estimatedItemsCost': 398.0,
      'serviceFee': 25.0,
      'deliveryFee': 45.0,
      'additionalFee': 0.0,
      'estimatedTotal': 468.0,
      'riderNetEarnings': 59.5,
      'maxBudget': 600.0,
      'deliveryInstructions': 'Blue gate right beside Baluarte Chapel',
      'storeLocation': {
        'name': 'Jollibee Tagoloan National Highway',
        'district': 'Poblacion',
        'address': 'National Highway',
        'lat': 8.5394,
        'lng': 124.7538,
        'mapX': 28,
        'mapY': 44,
      },
      'deliveryLocation': {
        'name': 'Barangay Baluarte Covered Court & Chapel',
        'district': 'Baluarte',
        'address': 'Zone 3 Baluarte',
        'lat': 8.5312,
        'lng': 124.7481,
        'mapX': 22,
        'mapY': 65,
      },
      'items': [
        {
          'id': 'it_1',
          'name': '2pc Chickenjoy Value Meal',
          'quantity': 2,
          'variantSize': 'Spicy + Regular Coke',
          'estimatedPrice': 199.0,
          'instructions': 'Extra gravy please',
          'status': 'pending',
        },
      ],
      'substitutions': const [],
      'messages': const [],
      'createdAt': '2026-12-10T10:10:00Z',
    });
  }

  @override
  Future<RiderRequestsResponse> getRiderRequests() async {
    return RiderRequestsResponse(
      verificationBlocked: false,
      verificationStatus: 'approved',
      incomingRequests: [
        EnrichedBooking.fromJson(
          _sampleBookingJson(id: 'bkg_inc_1', status: 'searching'),
        ),
      ],
      myBookings: [
        if (includeActiveBooking)
          EnrichedBooking.fromJson(
            _sampleBookingJson(id: 'bkg_act_r1', status: 'assigned'),
          ),
        EnrichedBooking.fromJson(
          _sampleBookingJson(id: 'bkg_hist_1', status: 'completed'),
        ),
      ],
    );
  }

  @override
  Future<RiderEarningsResponse> getRiderEarnings() async {
    return RiderEarningsResponse.fromJson({
      'totalNet': 12480.50,
      'totalGross': 14682.95,
      'totalCommission': 2202.45,
      'dailyEarnings': 685.0,
      'weeklyEarnings': 4120.0,
      'monthlyEarnings': 12480.50,
      'completedTripCount': 128,
      'payoutRecords': [
        {
          'id': 'pay_1',
          'userId': 'usr_rdr_audit',
          'direction': 'credit',
          'category': 'ride_payout',
          'amount': 63.75,
          'description': 'Net Settlement: Public Market → Polymedic General Hospital',
          'createdAt': '2026-12-10T10:18:00Z',
        },
        {
          'id': 'pay_2',
          'userId': 'usr_rdr_audit',
          'direction': 'debit',
          'category': 'commission',
          'amount': 11.25,
          'description': 'Platform Service Commission (15%) · Trip #bkg_hist_1',
          'createdAt': '2026-12-10T10:18:00Z',
        },
      ],
    });
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapMobile(Widget child) {
    return ShadTheme(
      data: buildTagoloanShadTheme(isDark: false),
      child: MaterialApp(theme: AppTheme.light(), home: child),
    );
  }

  Future<void> jumpScrollAll(WidgetTester tester) async {
    final scrollables = find.byType(Scrollable);
    final count = scrollables.evaluate().length;
    for (int i = 0; i < count; i++) {
      final current = find.byType(Scrollable).evaluate().toList();
      if (i >= current.length) break;
      final el = current[i];
      if (!el.mounted) continue;
      final state = (el as StatefulElement).state;
      if (state is ScrollableState && state.mounted && state.position.hasContentDimensions) {
        final max = state.position.maxScrollExtent;
        if (max > 0) {
          state.position.jumpTo(max * 0.5);
          await tester.pump(const Duration(milliseconds: 60));
          if (state.mounted) {
            state.position.jumpTo(max);
            await tester.pump(const Duration(milliseconds: 60));
          }
          if (state.mounted) {
            state.position.jumpTo(0);
            await tester.pump(const Duration(milliseconds: 60));
          }
        }
      }
    }
  }

  for (final vp in const [
    (name: 'Pixel9_360x800', size: Size(360, 800)),
    (name: 'Compact_320x568', size: Size(320, 568)),
  ]) {
    testWidgets(
      'Audit AuthPortalScreen mobile (${vp.name})',
      timeout: const Timeout(Duration(seconds: 25)),
      (tester) async {
      tester.view.physicalSize = vp.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final errors = <String>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.toString());
      addTearDown(() => FlutterError.onError = oldHandler);

      await tester.pumpWidget(
        wrapMobile(
          AuthPortalScreen(
            api: _AuditFakeApiClient(),
            portalMode: AppPortalMode.unified,
            categories: _auditConfig().categories,
            darkMode: false,
            onToggleDark: () {},
            onAuthenticated: (_) {},
            onConfigureServer: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      // Switch to Register tab as well
      if (find.text('Create an Account').evaluate().isNotEmpty) {
        await tester.tap(find.text('Create an Account').first);
        await tester.pump(const Duration(milliseconds: 400));
        // Toggle Rider role inside Register to verify zero overflow & smooth reset
        if (find.text('Rider').evaluate().isNotEmpty) {
          await tester.tap(find.text('Rider').first);
          await tester.pump(const Duration(milliseconds: 350));
        }
      }

      // On standard Pixel 9 (360x800), both Login & Registration fit cleanly without erratic scrolling
      if (vp.name == 'Pixel9_360x800') {
        final scrollables = find.byType(Scrollable).evaluate().toList();
        for (final el in scrollables) {
          final st = (el as StatefulElement).state;
          if (st is ScrollableState && st.position.hasContentDimensions) {
            expect(
              st.position.maxScrollExtent,
              lessThanOrEqualTo(24.0),
              reason: 'Auth form should not require awkward scrolling on Pixel 9',
            );
          }
        }
      }

      FlutterError.onError = oldHandler;
      expect(errors, isEmpty, reason: 'Auth errors on ${vp.name}:\n${errors.join('\n')}');
    });

    testWidgets(
      'Audit MotorcycleSplashLoader word-by-word riding-left animation (${vp.name})',
      timeout: const Timeout(Duration(seconds: 25)),
      (tester) async {
      tester.view.physicalSize = vp.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final errors = <String>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.toString());
      addTearDown(() => FlutterError.onError = oldHandler);

      try {
        await tester.pumpWidget(
          wrapMobile(
            const MotorcycleSplashLoader(
              title: 'Tagoloan Rides',
              subtitle: 'Starting your ride experience...',
            ),
          ),
        );
        // Word 1 ("TAGOLOAN") rides in first moving leftward
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('TAGOLOAN'), findsOneWidget);
        final x1Early = tester.getCenter(find.text('TAGOLOAN')).dx;

        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('RIDES'), findsOneWidget);
        final x1Later = tester.getCenter(find.text('TAGOLOAN')).dx;
        expect(
          x1Later,
          lessThan(x1Early),
          reason: '"TAGOLOAN" should glide/ride leftward over time',
        );

        // Advance through word-2 arrival & seamless transition to blended emblem
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pump(const Duration(milliseconds: 500));
      } finally {
        FlutterError.onError = oldHandler;
      }

      expect(
        errors,
        isEmpty,
        reason: 'Splash errors on ${vp.name}:\n${errors.join('\n')}',
      );
    });

    testWidgets(
      'Audit PassengerPortalScreen all 5 tabs + modes (${vp.name})',
      timeout: const Timeout(Duration(seconds: 25)),
      (tester) async {
      tester.view.physicalSize = vp.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final errors = <String>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.toString());
      addTearDown(() => FlutterError.onError = oldHandler);

      final ws = StreamController<WsEvent>.broadcast();
      addTearDown(ws.close);

      try {
        await tester.pumpWidget(
          wrapMobile(
            PassengerPortalScreen(
              api: _AuditFakeApiClient(includeActiveBooking: false),
              wsEvents: ws.stream,
              session: _passengerSession(),
              config: _auditConfig(),
              darkMode: false,
              onToggleDark: () {},
              onSessionUpdate: (_) {},
              onLogout: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 400));

        // Switch service modes on Home tab: Rush Board -> Pa-Ride -> Pa-Sugo
        for (final mode in const ['Pa-Ride', 'Pa-Sugo', 'Rush Board']) {
          if (find.text(mode).evaluate().isNotEmpty) {
            await tester.tap(find.text(mode).first, warnIfMissed: false);
            await tester.pump(const Duration(milliseconds: 120));
            await jumpScrollAll(tester);
          }
        }

        // Cycle through bottom nav tabs: Trips, Rewards, Wallet, Profile
        for (final tab in const ['Trips', 'Rewards', 'Wallet', 'Profile']) {
          await tester.tap(find.text(tab).last, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          await jumpScrollAll(tester);
        }

        // Open Receipt modal from Trips tab
        await tester.tap(find.text('Trips').last, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 120));
        if (find.text('Receipt').evaluate().isNotEmpty) {
          await tester.tap(find.text('Receipt').first, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
        }
      } finally {
        FlutterError.onError = oldHandler;
      }
      expect(
        errors,
        isEmpty,
        reason: 'PassengerPortal errors on ${vp.name}:\n${errors.join('\n')}',
      );
    });

    testWidgets(
      'Audit RiderPortalScreen all 5 tabs + modes (${vp.name})',
      timeout: const Timeout(Duration(seconds: 25)),
      (tester) async {
      tester.view.physicalSize = vp.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final errors = <String>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.toString());
      addTearDown(() => FlutterError.onError = oldHandler);

      final ws = StreamController<WsEvent>.broadcast();
      addTearDown(ws.close);

      await tester.pumpWidget(
        wrapMobile(
          RiderPortalScreen(
            api: _AuditFakeApiClient(includeActiveBooking: true),
            wsEvents: ws.stream,
            session: _riderSession(approved: true, cooldown: true),
            config: _auditConfig(),
            darkMode: false,
            onToggleDark: () {},
            onSessionUpdate: (_) {},
            onLogout: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 150));

      // Switch dispatch modes: Pa-Ride -> Pa-Sugo -> Rush Board
      for (final mode in const ['Pa-Ride', 'Pa-Sugo', 'Rush Board']) {
        if (find.text(mode).evaluate().isNotEmpty) {
          await tester.tap(find.text(mode).first, warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 120));
          await jumpScrollAll(tester);
        }
      }

      // Cycle through bottom nav tabs: Earnings, Rewards, History, Profile
      for (final tab in const ['Earnings', 'Rewards', 'History', 'Profile']) {
        await tester.tap(find.text(tab).last, warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 120));
        await jumpScrollAll(tester);
      }

      FlutterError.onError = oldHandler;
      expect(
        errors,
        isEmpty,
        reason: 'RiderPortal errors on ${vp.name}:\n${errors.join('\n')}',
      );
    });

    testWidgets(
      'Audit MessengerInboxScreen & MessengerChatScreen (${vp.name})',
      timeout: const Timeout(Duration(seconds: 25)),
      (tester) async {
      tester.view.physicalSize = vp.size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final errors = <String>[];
      final oldHandler = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.toString());
      addTearDown(() => FlutterError.onError = oldHandler);

      final ws = StreamController<WsEvent>.broadcast();
      addTearDown(ws.close);

      final api = _AuditFakeApiClient();
      final convs = (await api.getMessengerConversations()).conversations;

      await tester.pumpWidget(
        wrapMobile(
          MessengerInboxScreen(
            api: api,
            wsEvents: ws.stream,
            session: _passengerSession(),
            initialConversations: convs,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      await tester.pumpWidget(
        wrapMobile(
          MessengerChatScreen(
            api: api,
            wsEvents: ws.stream,
            session: _passengerSession(),
            conversation: convs.first,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      FlutterError.onError = oldHandler;
      expect(
        errors,
        isEmpty,
        reason: 'Messenger errors on ${vp.name}:\n${errors.join('\n')}',
      );
    });
  }
}

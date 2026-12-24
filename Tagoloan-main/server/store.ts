import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { hashPassword } from './auth';
import { createDefaultOnboardingSeed } from './onboardingService';
import {
  computeLatLngHeadingDegrees,
  projectTagoloanLatLngToPercent,
} from '../src/shared/mapTracker';
import { calculateFareBreakdown, estimateTravelMinutes, haversineDistanceKm } from '../src/shared/pricing';
import type {
  AchievementDefinition,
  AnnouncementRecord,
  AppReleaseConfig,
  AuditLog,
  BannedIdentifierRecord,
  BarangayRecord,
  Booking,
  BookingEventRecord,
  ChallengeProgressRecord,
  ChatConversation,
  ChatMessage,
  EnrichedBooking,
  FarePolicyHistoryEntry,
  FarePolicyRecord,
  FareRule,
  GamificationChallenge,
  GamificationConfig,
  GeoPoint,
  LeaderboardEntry,
  LiveFleetSnapshot,
  LiveTransactionSnapshot,
  MembershipTier,
  MessageReport,
  MessengerConfig,
  MonthlyAwardRecord,
  NotificationRecord,
  OnboardingConfigRecord,
  PasugoConfig,
  PasugoMessage,
  PasugoRequest,
  PasugoStore,
  PassengerProfile,
  PaymentRecord,
  RewardTransaction,
  RewardVoucher,
  RideCategory,
  RiderComplianceSummary,
  RiderDocument,
  RiderProfile,
  RiderResponseRecord,
  ServiceAreaRecord,
  ServiceRequestRecord,
  SupportTicket,
  SystemSettings,
  TerminalRecord,
  TransactionRecord,
  User,
  UserAchievementRecord,
  UserFeedbackRecord,
  UserOnboardingProgressRecord,
  UserRewardAccount,
  UserRole,
  Vehicle,
  VerificationSourceRecord,
  VoucherRedemption,
} from '../src/shared/types';

export const RIDER_COMPLIANCE_WINDOW_MS = 4 * 24 * 60 * 60 * 1000; // 4 days

export const REQUIRED_RIDER_DOC_TYPES: RiderDocument['docType'][] = [
  'profile_photo',
  'government_id',
  'drivers_license',
  'vehicle_registration',
  'vehicle_photo',
  'franchise_permit',
];

export interface DatabaseState {
  schemaVersion: number;
  users: User[];
  passengers: PassengerProfile[];
  riders: RiderProfile[];
  vehicles: Vehicle[];
  riderDocuments: RiderDocument[];
  rideCategories: RideCategory[];
  fareRule: FareRule;
  bookings: Booking[];
  payments: PaymentRecord[];
  transactions: TransactionRecord[];
  notifications: NotificationRecord[];
  supportTickets: SupportTicket[];
  auditLogs: AuditLog[];
  systemSettings: SystemSettings;
  presetsLocations: GeoPoint[];
  bannedIdentifiers: BannedIdentifierRecord[];
  gamificationConfig: GamificationConfig;
  membershipTiers: MembershipTier[];
  rewardAccounts: UserRewardAccount[];
  rewardTransactions: RewardTransaction[];
  achievementDefinitions: AchievementDefinition[];
  userAchievements: UserAchievementRecord[];
  rewardVouchers: RewardVoucher[];
  voucherRedemptions: VoucherRedemption[];
  challenges: GamificationChallenge[];
  challengeProgress: ChallengeProgressRecord[];
  leaderboardSnapshots: Record<string, LeaderboardEntry[]>;
  monthlyAwards: MonthlyAwardRecord[];
  notificationDedupKeys: string[];
  pasugoConfig: PasugoConfig;
  pasugoStores: PasugoStore[];
  pasugoRequests: PasugoRequest[];
  pasugoMessages: PasugoMessage[];
  messengerConfig: MessengerConfig;
  conversations: ChatConversation[];
  chatMessages: ChatMessage[];
  messageReports: MessageReport[];
  // Schema v3 — Tagoloan Rush Community Operations, Directories & Policies
  barangays: BarangayRecord[];
  terminals: TerminalRecord[];
  serviceAreas: ServiceAreaRecord[];
  farePolicies: FarePolicyRecord[];
  farePolicyHistory: FarePolicyHistoryEntry[];
  announcements: AnnouncementRecord[];
  verificationSources: VerificationSourceRecord[];
  serviceRequests: ServiceRequestRecord[];
  riderResponses: RiderResponseRecord[];
  bookingEvents: BookingEventRecord[];
  // Schema v4 — Backend-Synchronized Interactive Onboarding & Tutorial System
  onboardingConfig: OnboardingConfigRecord;
  userOnboardingProgress: UserOnboardingProgressRecord[];
  // Schema v5 — Mobile App Release & Force Update Configuration
  appRelease: AppReleaseConfig;
  // Schema v6 — In-App Customer Service, Comments & App Upgrade Data Gathering (Authenticated Users Only)
  userFeedback: UserFeedbackRecord[];
}

export function createDefaultAppRelease(now: string): AppReleaseConfig {
  return {
    latestVersion: process.env.APP_LATEST_VERSION || '1.0.7',
    minSupportedVersion: process.env.APP_MIN_SUPPORTED_VERSION || '1.0.7',
    buildNumber: Math.max(1, Number(process.env.APP_BUILD_NUMBER ?? 8) || 8),
    minBuildNumber: Math.max(1, Number(process.env.APP_MIN_BUILD_NUMBER ?? 8) || 8),
    forceUpdate: process.env.APP_FORCE_UPDATE !== 'false',
    releaseNotes:
      'v1.0.7: Continuous automatic real-time Rider GPS streaming (no manual ping needed) and automatic Security Dispatch & Passenger Drop-Off GPS pinning on Admin Live Map.',
    apkFileName: 'TagoloanRides-latest.apk',
    apkDownloadUrl: '/downloads/TagoloanRides-latest.apk',
    updatedBy: 'system',
    updatedAt: now,
  };
}

function tagoloanPoint(
  name: string,
  district: string,
  address: string,
  lat: number,
  lng: number,
): GeoPoint {
  const { mapX, mapY } = projectTagoloanLatLngToPercent(lat, lng);
  return { name, district, address, lat, lng, mapX, mapY };
}

export const TAGOLOAN_LOCATIONS: GeoPoint[] = [
  tagoloanPoint(
    'Tagoloan Municipal Hall',
    'Poblacion, Tagoloan',
    'National Highway, Brgy. Poblacion, Tagoloan, Misamis Oriental',
    8.5394,
    124.7538,
  ),
  tagoloanPoint(
    'Tagoloan Community College',
    'Baluarte, Tagoloan',
    'Brgy. Baluarte, Tagoloan, Misamis Oriental',
    8.5407,
    124.7478,
  ),
  tagoloanPoint(
    'Tagoloan Polymedic Hospital',
    'Santa Cruz, Tagoloan',
    'PHIVIDEC Compound, Brgy. Santa Cruz, Tagoloan, Misamis Oriental',
    8.5504,
    124.7659,
  ),
  tagoloanPoint(
    'Mindanao Container Terminal',
    'PHIVIDEC, Tagoloan',
    'PHIVIDEC Industrial Estate, Macajalar Bay Coast, Tagoloan',
    8.5565,
    124.7592,
  ),
  tagoloanPoint(
    'St. Mary’s Academy of Tagoloan',
    'Poblacion, Tagoloan',
    'Poblacion Town Proper, Tagoloan, Misamis Oriental',
    8.5378,
    124.7518,
  ),
  tagoloanPoint(
    'Casinglot Public Market',
    'Casinglot, Tagoloan',
    'Butuan–Cagayan de Oro–Iligan Rd, Brgy. Casinglot, Tagoloan',
    8.5178,
    124.755,
  ),
  tagoloanPoint(
    'Natumolan National Highway Hub',
    'Natumolan, Tagoloan',
    'Brgy. Natumolan, Tagoloan, Misamis Oriental',
    8.5355,
    124.7674,
  ),
  tagoloanPoint(
    'Baluarte Coastal Crossing',
    'Baluarte, Tagoloan',
    'Macajalar Bay Front, Brgy. Baluarte, Tagoloan, Misamis Oriental',
    8.528,
    124.75,
  ),
  tagoloanPoint(
    'Santa Ana Highway Stop',
    'Santa Ana, Tagoloan',
    'Brgy. Santa Ana, Tagoloan, Misamis Oriental',
    8.55,
    124.78,
  ),
  tagoloanPoint(
    'Mohon Barangay Center',
    'Mohon, Tagoloan',
    'Brgy. Mohon, Tagoloan, Misamis Oriental',
    8.535,
    124.79,
  ),
];

export const METRO_LOCATIONS = TAGOLOAN_LOCATIONS;

function createSeedState(): DatabaseState {
  const now = new Date().toISOString();
  const earlier = new Date(Date.now() - 1000 * 60 * 60 * 5).toISOString();

  const passengerId = 'usr_passenger_muhammad';
  const carlosId = 'usr_rider_carlos';
  const lucasId = 'usr_rider_lucas';
  const marcoId = 'usr_rider_marco';
  const elenaId = 'usr_rider_elena';

  const fareRule: FareRule = {
    id: 'fare_default',
    baseFare: 3.5,
    perKmRate: 1.45,
    perMinuteRate: 0.2,
    minimumFare: 6.0,
    waitingChargePerMin: 0.35,
    cancellationFee: 3.0,
    freeCancelWindowSec: 120,
    platformCommissionPct: 18,
    currency: 'PHP',
    updatedAt: now,
  };

  const rideCategories: RideCategory[] = [
    {
      id: 'cat_car',
      name: 'Standard Car',
      slug: 'car',
      description: 'Everyday air-conditioned city sedan',
      baseFareMultiplier: 1.0,
      perKmMultiplier: 1.0,
      maxPassengers: 4,
      active: true,
      etaOffsetMin: 0,
      defaultImageUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
    },
    {
      id: 'cat_premium',
      name: 'Premium Ride',
      slug: 'premium',
      description: 'Executive electric sports sedan',
      baseFareMultiplier: 1.45,
      perKmMultiplier: 1.35,
      maxPassengers: 4,
      active: true,
      etaOffsetMin: 1,
      defaultImageUrl: '/src/assets/images/vehicle_porsche_blue_1796355008487.jpg',
    },
    {
      id: 'cat_motorcycle',
      name: 'Motorcycle Ride',
      slug: 'motorcycle',
      description: 'Express single-rider urban commuter',
      baseFareMultiplier: 0.65,
      perKmMultiplier: 0.65,
      maxPassengers: 1,
      active: true,
      etaOffsetMin: -2,
      defaultImageUrl: '/src/assets/images/vehicle_motorcycle_sport_1796355007968.jpg',
    },
    {
      id: 'cat_tricycle',
      name: 'Tricycle Ride',
      slug: 'tricycle',
      description: 'Short-hop neighborhood transit',
      baseFareMultiplier: 0.55,
      perKmMultiplier: 0.55,
      maxPassengers: 2,
      active: true,
      etaOffsetMin: -1,
      defaultImageUrl: '/src/assets/images/vehicle_motorcycle_sport_1796355007968.jpg',
    },
  ];

  const users: User[] = [
    {
      id: passengerId,
      role: 'passenger',
      fullName: 'Muhammad Ali',
      email: 'muhammad@rider.app',
      phone: '+639171000001',
      passwordHash: hashPassword('Passenger123!'),
      avatarUrl: '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg',
      status: 'active',
      verified: true,
      permissions: ['book_ride', 'rate_rider', 'wallet_pay'],
      createdAt: earlier,
      updatedAt: now,
    },
    {
      id: carlosId,
      role: 'rider',
      fullName: 'Carlos Santos',
      email: 'carlos@rider.app',
      phone: '+639172000001',
      passwordHash: hashPassword('Rider123!'),
      avatarUrl: '/src/assets/images/avatar_driver_carlos_1796355008569.jpg',
      status: 'active',
      verified: true,
      permissions: ['accept_ride', 'complete_trip'],
      createdAt: earlier,
      updatedAt: now,
    },
    {
      id: lucasId,
      role: 'rider',
      fullName: 'Lucas Martinez',
      email: 'lucas@rider.app',
      phone: '+639172000002',
      passwordHash: hashPassword('Rider123!'),
      avatarUrl: '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg',
      status: 'active',
      verified: true,
      permissions: ['accept_ride', 'complete_trip'],
      createdAt: earlier,
      updatedAt: now,
    },
    {
      id: marcoId,
      role: 'rider',
      fullName: 'Marco Reyes',
      email: 'marco@rider.app',
      phone: '+639172000003',
      passwordHash: hashPassword('Rider123!'),
      avatarUrl: '/src/assets/images/avatar_driver_carlos_1796355008569.jpg',
      status: 'active',
      verified: true,
      permissions: ['accept_ride', 'complete_trip'],
      createdAt: earlier,
      updatedAt: now,
    },
    {
      id: elenaId,
      role: 'rider',
      fullName: 'Elena Cruz',
      email: 'elena@rider.app',
      phone: '+639172000004',
      passwordHash: hashPassword('Rider123!'),
      avatarUrl: '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg',
      status: 'pending_approval',
      verified: false,
      permissions: [],
      createdAt: earlier,
      updatedAt: now,
    },
  ];

  const passengers: PassengerProfile[] = [
    {
      userId: passengerId,
      walletBalance: 100.0,
      totalTrips: 1,
      rating: 4.95,
      savedLocations: [
        { ...TAGOLOAN_LOCATIONS[0], id: 'loc_home', label: 'Home' },
        { ...TAGOLOAN_LOCATIONS[2], id: 'loc_work', label: 'Work' },
        { ...TAGOLOAN_LOCATIONS[1], id: 'loc_fav_1', label: 'Favorite' },
      ],
    },
  ];

  const carlosCoords = { lat: 8.5325, lng: 124.7525 };
  const lucasCoords = { lat: 8.5432, lng: 124.7605 };
  const marcoCoords = { lat: 8.5262, lng: 124.7565 };
  const elenaCoords = { lat: 8.5482, lng: 124.772 };

  const riders: RiderProfile[] = [
    {
      userId: carlosId,
      verificationStatus: 'approved',
      isOnline: true,
      currentLocation: {
        ...carlosCoords,
        ...projectTagoloanLatLngToPercent(carlosCoords.lat, carlosCoords.lng),
        updatedAt: now,
      },
      rating: 4.96,
      smoothRideScore: 99,
      completedTrips: 142,
      licenseNumber: 'DL-K10-21-009841',
      govIdNumber: 'PH-PSA-8841-902',
      vehicleId: 'veh_carlos',
    },
    {
      userId: lucasId,
      verificationStatus: 'approved',
      isOnline: true,
      currentLocation: {
        ...lucasCoords,
        ...projectTagoloanLatLngToPercent(lucasCoords.lat, lucasCoords.lng),
        updatedAt: now,
      },
      rating: 4.88,
      smoothRideScore: 93,
      completedTrips: 98,
      licenseNumber: 'DL-K10-19-441203',
      govIdNumber: 'PH-PSA-3310-441',
      vehicleId: 'veh_lucas',
    },
    {
      userId: marcoId,
      verificationStatus: 'approved',
      isOnline: true,
      currentLocation: {
        ...marcoCoords,
        ...projectTagoloanLatLngToPercent(marcoCoords.lat, marcoCoords.lng),
        updatedAt: now,
      },
      rating: 4.92,
      smoothRideScore: 97,
      completedTrips: 215,
      licenseNumber: 'DL-K10-22-773120',
      govIdNumber: 'PH-PSA-5520-118',
      vehicleId: 'veh_marco',
    },
    {
      userId: elenaId,
      verificationStatus: 'pending',
      complianceDeadlineAt: new Date(Date.now() + RIDER_COMPLIANCE_WINDOW_MS).toISOString(),
      isOnline: false,
      currentLocation: {
        ...elenaCoords,
        ...projectTagoloanLatLngToPercent(elenaCoords.lat, elenaCoords.lng),
        updatedAt: now,
      },
      rating: 5.0,
      smoothRideScore: 100,
      completedTrips: 0,
      licenseNumber: 'DL-K10-24-552901',
      govIdNumber: 'PH-PSA-7712-665',
      vehicleId: 'veh_elena',
    },
  ];

  const vehicles: Vehicle[] = [
    {
      id: 'veh_carlos',
      riderId: carlosId,
      categoryId: 'cat_premium',
      makeModel: 'Porsche Taycan',
      plateNumber: 'RDR-901',
      color: 'Cobalt Blue',
      year: 2025,
      imageUrl: '/src/assets/images/vehicle_porsche_blue_1796355008487.jpg',
      seats: 4,
    },
    {
      id: 'veh_lucas',
      riderId: lucasId,
      categoryId: 'cat_car',
      makeModel: 'Pearl EV Sedan',
      plateNumber: 'RDR-402',
      color: 'Pearl Silver',
      year: 2025,
      imageUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
      seats: 4,
    },
    {
      id: 'veh_marco',
      riderId: marcoId,
      categoryId: 'cat_motorcycle',
      makeModel: 'Yamaha MT-07 Commuter',
      plateNumber: 'MC-774',
      color: 'Deep Navy',
      year: 2024,
      imageUrl: '/src/assets/images/vehicle_motorcycle_sport_1796355007968.jpg',
      seats: 1,
    },
    {
      id: 'veh_elena',
      riderId: elenaId,
      categoryId: 'cat_car',
      makeModel: 'Pearl City Sedan',
      plateNumber: 'KAX-318',
      color: 'Silver',
      year: 2024,
      imageUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
      seats: 4,
    },
  ];

  const riderDocuments: RiderDocument[] = [
    {
      id: 'doc_carlos_dl',
      riderId: carlosId,
      docType: 'drivers_license',
      documentNumber: 'DL-N02-21-009841',
      fileUrl: '/src/assets/images/avatar_driver_carlos_1796355008569.jpg',
      status: 'approved',
      uploadedAt: earlier,
    },
    {
      id: 'doc_elena_photo',
      riderId: elenaId,
      docType: 'profile_photo',
      documentNumber: 'CLEAR-FACE-PHOTO',
      fileUrl: '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg',
      status: 'pending',
      uploadedAt: earlier,
    },
    {
      id: 'doc_elena_dl',
      riderId: elenaId,
      docType: 'drivers_license',
      documentNumber: 'DL-N04-24-552901',
      fileUrl: '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg',
      status: 'pending',
      uploadedAt: earlier,
    },
    {
      id: 'doc_elena_gov',
      riderId: elenaId,
      docType: 'government_id',
      documentNumber: 'PH-PSA-7712-665',
      fileUrl: '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg',
      status: 'pending',
      uploadedAt: earlier,
    },
    {
      id: 'doc_elena_reg',
      riderId: elenaId,
      docType: 'vehicle_registration',
      documentNumber: 'LTO-ORCR-2025-318',
      fileUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
      status: 'pending',
      uploadedAt: earlier,
    },
    {
      id: 'doc_elena_veh_photo',
      riderId: elenaId,
      docType: 'vehicle_photo',
      documentNumber: 'VEH-PHOTO-318',
      fileUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
      status: 'pending',
      uploadedAt: earlier,
    },
    {
      id: 'doc_elena_franchise',
      riderId: elenaId,
      docType: 'franchise_permit',
      documentNumber: 'TAG-FRANCHISE-2025-318',
      fileUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
      status: 'pending',
      uploadedAt: earlier,
    },
  ];

  const pickup = TAGOLOAN_LOCATIONS[0];
  const destination = TAGOLOAN_LOCATIONS[2];
  const distKm = haversineDistanceKm(pickup, destination);
  const estMin = estimateTravelMinutes(distKm, 'premium');
  const fareBreakdown = calculateFareBreakdown({
    distanceKm: distKm,
    durationMinutes: estMin,
    category: rideCategories[1],
    fareRule,
  });

  const sampleBookingId = 'bk_seed_001';
  const samplePaymentId = 'pay_seed_001';

  const bookings: Booking[] = [
    {
      id: sampleBookingId,
      passengerId,
      riderId: carlosId,
      categoryId: 'cat_premium',
      rideMode: 'single',
      passengerCount: 1,
      scheduledFor: earlier,
      pickup,
      destination,
      distanceKm: distKm,
      estimatedMinutes: estMin,
      waitingMinutes: 0,
      fareBreakdown,
      finalFare: fareBreakdown.totalFare,
      status: 'completed',
      paymentMethod: 'ewallet',
      paymentStatus: 'paid',
      rejectedByRiderIds: [],
      passengerRating: {
        stars: 5,
        comment: 'Smooth ride and prompt pickup at Tagoloan Municipal Hall.',
        createdAt: earlier,
      },
      timeline: [
        { status: 'searching', timestamp: earlier, note: 'Booking requested' },
        { status: 'assigned', timestamp: earlier, note: 'Accepted by Carlos Santos' },
        { status: 'arrived', timestamp: earlier, note: 'Rider arrived at Tagoloan Municipal Hall' },
        { status: 'started', timestamp: earlier, note: 'Trip started' },
        { status: 'completed', timestamp: earlier, note: 'Dropped off at Tagoloan Polymedic Hospital' },
      ],
      createdAt: earlier,
      updatedAt: earlier,
    },
  ];

  const payments: PaymentRecord[] = [
    {
      id: samplePaymentId,
      bookingId: sampleBookingId,
      userId: passengerId,
      type: 'trip_payment',
      method: 'ewallet',
      amount: fareBreakdown.totalFare,
      status: 'paid',
      receiptNumber: 'RCP-2026-0001',
      createdAt: earlier,
      confirmedAt: earlier,
    },
  ];

  const transactions: TransactionRecord[] = [
    {
      id: 'tx_seed_001',
      paymentId: samplePaymentId,
      bookingId: sampleBookingId,
      userId: passengerId,
      riderId: carlosId,
      direction: 'debit',
      category: 'fare',
      amount: fareBreakdown.totalFare,
      description: 'Trip payment: Tagoloan Municipal Hall to Tagoloan Polymedic Hospital',
      createdAt: earlier,
    },
    {
      id: 'tx_seed_002',
      paymentId: samplePaymentId,
      bookingId: sampleBookingId,
      userId: carlosId,
      riderId: carlosId,
      direction: 'credit',
      category: 'rider_payout',
      amount: fareBreakdown.riderNetEarnings,
      description: 'Net rider payout (after 18% platform commission)',
      createdAt: earlier,
    },
    {
      id: 'tx_seed_003',
      paymentId: samplePaymentId,
      bookingId: sampleBookingId,
      userId: carlosId,
      riderId: carlosId,
      direction: 'debit',
      category: 'commission',
      amount: fareBreakdown.platformCommission,
      description: 'Platform commission deduction (18%)',
      createdAt: earlier,
    },
  ];

  const notifications: NotificationRecord[] = [
    {
      id: 'notif_seed_1',
      userId: passengerId,
      title: 'Welcome to Tagoloan Ride',
      message: 'Your ₱100.00 wallet credit is active and ready for instant bookings.',
      kind: 'payment',
      read: false,
      createdAt: now,
    },
    {
      id: 'notif_seed_2',
      userId: elenaId,
      title: 'Application Under Review',
      message: 'Your driver documents are queued for administrator verification.',
      kind: 'verification',
      read: false,
      createdAt: now,
    },
  ];

  const auditLogs: AuditLog[] = [
    {
      id: 'audit_seed_1',
      actorId: carlosId,
      actorName: 'Carlos Santos',
      actorRole: 'rider',
      action: 'TRIP_COMPLETED',
      targetType: 'booking',
      targetId: sampleBookingId,
      details: `Completed trip from Tagoloan Municipal Hall to Tagoloan Polymedic Hospital (₱${fareBreakdown.totalFare.toFixed(2)})`,
      createdAt: earlier,
    },
  ];

  const systemSettings: SystemSettings = {
    platformName: 'Tagoloan Ride',
    operatingAreas: [
      'Tagoloan, Misamis Oriental',
      'Poblacion',
      'Baluarte',
      'Casinglot',
      'Natumolan',
      'Santa Cruz',
      'Santa Ana',
      'Mohon',
      'Sugbongcogon',
      'Gracia',
      'Rosario',
    ],
    supportEmail: 'support@tagoloanride.ph',
    supportPhone: '+63 88 890 7433',
    emergencyHotline: '911 / Tagoloan MDRRMO +63 88 890 1406',
    notificationsEnabled: true,
    autoAssignEnabled: false,
    gcashMerchant: {
      accountName: 'Tagoloan Rides Official',
      mobileNumber: '',
      qrImageUrl: '',
      instructions:
        'Send the exact amount via your GCash app to the official Tagoloan Rides GCash account, then enter the GCash Reference Number and upload a clear receipt screenshot. Your wallet will update in real time once verified.',
    },
    updatedAt: now,
  };

  const isRealProd =
    process.env.NODE_ENV === 'production' && process.env.SEED_DEMO_DATA !== 'true';

  const finalUsers = isRealProd ? [] : users;
  const finalPassengers = isRealProd ? [] : passengers;
  const finalRiders = isRealProd ? [] : riders;
  const finalVehicles = isRealProd ? [] : vehicles;
  const finalRiderDocs = isRealProd ? [] : riderDocuments;
  const finalBookings = isRealProd ? [] : bookings;
  const finalPayments = isRealProd ? [] : payments;
  const finalTransactions = isRealProd ? [] : transactions;
  const finalNotifications = isRealProd ? [] : notifications;
  const finalAuditLogs = isRealProd ? [] : auditLogs;

  return {
    schemaVersion: 6,
    users: finalUsers,
    passengers: finalPassengers,
    riders: finalRiders,
    vehicles: finalVehicles,
    riderDocuments: finalRiderDocs,
    rideCategories,
    fareRule,
    bookings: finalBookings,
    payments: finalPayments,
    transactions: finalTransactions,
    notifications: finalNotifications,
    supportTickets: [],
    auditLogs: finalAuditLogs,
    systemSettings,
    presetsLocations: TAGOLOAN_LOCATIONS,
    bannedIdentifiers: [],
    ...createDefaultGamificationSeed(finalUsers, now),
    ...createDefaultPasugoSeed(now),
    ...createDefaultMessengerSeed(finalBookings, now),
    ...createDefaultTagoloanRushSeed(now),
    ...createDefaultOnboardingSeed(now),
    appRelease: createDefaultAppRelease(now),
    userFeedback: [],
  };
}

export function createDefaultTagoloanRushSeed(now: string) {
  const verifiedDate = '2026-12-10';
  const philAtlasSource = 'PhilAtlas — Tagoloan, Misamis Oriental (2020 Census & barangay coordinates)';

  const barangays: BarangayRecord[] = [
    { id: 'brgy_baluarte', name: 'Baluarte', lat: 8.5438, lng: 124.7411, population2020: 10860, source: philAtlasSource, verifiedDate },
    { id: 'brgy_casinglot', name: 'Casinglot', lat: 8.5178, lng: 124.755, population2020: 10207, source: philAtlasSource, verifiedDate },
    { id: 'brgy_gracia', name: 'Gracia', lat: 8.5316, lng: 124.7487, population2020: 2935, source: philAtlasSource, verifiedDate },
    { id: 'brgy_mohon', name: 'Mohon', lat: 8.5417, lng: 124.7798, population2020: 4349, source: philAtlasSource, verifiedDate },
    { id: 'brgy_natumolan', name: 'Natumolan', lat: 8.5354, lng: 124.7672, population2020: 10878, source: philAtlasSource, verifiedDate },
    { id: 'brgy_poblacion', name: 'Poblacion', lat: 8.5385, lng: 124.754, population2020: 10326, source: philAtlasSource, verifiedDate },
    { id: 'brgy_rosario', name: 'Rosario', lat: 8.5368, lng: 124.8305, population2020: 1130, source: philAtlasSource, verifiedDate },
    { id: 'brgy_santa_ana', name: 'Santa Ana', lat: 8.5366, lng: 124.7999, population2020: 9010, source: philAtlasSource, verifiedDate },
    { id: 'brgy_santa_cruz', name: 'Santa Cruz', lat: 8.5461, lng: 124.7684, population2020: 16022, source: philAtlasSource, verifiedDate },
    { id: 'brgy_sugbongcogon', name: 'Sugbongcogon', lat: 8.5278, lng: 124.7477, population2020: 4602, source: philAtlasSource, verifiedDate },
  ];

  // Do NOT activate all 10 barangays automatically — every service defaults to pending_confirmation
  const serviceAreas: ServiceAreaRecord[] = barangays.map((b) => ({
    barangayId: b.id,
    barangayName: b.name,
    overallStatus: 'pending_confirmation',
    services: {
      pasakay: 'pending_confirmation',
      pasugo: 'pending_confirmation',
      pabili: 'pending_confirmation',
      pickup: 'pending_confirmation',
    },
    terminalIds: [],
    notes: 'Pending Tagoloan Rush administrator confirmation of active coverage.',
    updatedAt: now,
  }));

  // Researched leads only — unverified coordinates intentionally left null; no auto-affiliation with Tagoloan Rush
  const terminals: TerminalRecord[] = [
    {
      id: 'term_public_market_area',
      name: 'Tagoloan Public Market Transport Area',
      category: 'public_transport',
      address: 'New Tagoloan Public Market, Brgy. Poblacion, Tagoloan, Misamis Oriental',
      barangayId: 'brgy_poblacion',
      barangayName: 'Poblacion',
      landmark: 'New Tagoloan Public Market',
      lat: null,
      lng: null,
      transportType: 'Multi-modal / Habal-habal trading hub',
      isMotorcycleTerminal: true,
      rushAffiliation: 'unconfirmed',
      serviceTypes: [],
      operatingHours: 'Pending confirmation',
      status: 'inactive',
      verificationStatus: 'PARTIALLY VERIFIED',
      source: 'PIA News (pia.gov.ph) & Vera Files — Market hub confirmed; exact habal-habal bay coordinates unverified',
      lastVerifiedDate: verifiedDate,
      assignedRiderIds: [],
      notes: 'Requires exact GPS pin and Tagoloan Rush affiliation confirmation before activation.',
      createdAt: now,
      updatedAt: now,
    },
    {
      id: 'term_market_habal_assoc',
      name: 'Tagoloan Market Habal-habal Operators/Drivers Association',
      category: 'habal_habal',
      address: 'Tagoloan Public Market vicinity, Brgy. Poblacion, Tagoloan, Misamis Oriental',
      barangayId: 'brgy_poblacion',
      barangayName: 'Poblacion',
      landmark: 'Tagoloan Public Market',
      lat: null,
      lng: null,
      transportType: 'Habal-habal (Motorcycle-for-hire)',
      isMotorcycleTerminal: true,
      rushAffiliation: 'unconfirmed',
      serviceTypes: [],
      operatingHours: 'Pending confirmation',
      status: 'inactive',
      verificationStatus: 'FOR ADMIN CONFIRMATION',
      source: 'EMB Region X public hearing records (emb.gov.ph) — Sectoral association confirmed; Tagoloan Rush partnership unconfirmed',
      lastVerifiedDate: verifiedDate,
      assignedRiderIds: [],
      notes: 'Research lead only. Do not mark as Tagoloan Rush partner without formal confirmation.',
      createdAt: now,
      updatedAt: now,
    },
    {
      id: 'term_gracia_united',
      name: 'Gracia United Association',
      category: 'habal_habal',
      address: 'Brgy. Gracia, Tagoloan, Misamis Oriental',
      barangayId: 'brgy_gracia',
      barangayName: 'Gracia',
      landmark: 'Barangay Gracia local transport point',
      lat: null,
      lng: null,
      transportType: '2- and 3-wheeled community transport',
      isMotorcycleTerminal: true,
      rushAffiliation: 'unconfirmed',
      serviceTypes: [],
      operatingHours: 'Pending confirmation',
      status: 'inactive',
      verificationStatus: 'PARTIALLY VERIFIED',
      source: 'Local Tagoloan socio-demographic & transport studies — 2/3-wheel association in Brgy. Gracia; exact pin & Rush affiliation unconfirmed',
      lastVerifiedDate: verifiedDate,
      assignedRiderIds: [],
      notes: 'Research lead only. Exact terminal coordinates and Tagoloan Rush affiliation pending.',
      createdAt: now,
      updatedAt: now,
    },
    {
      id: 'term_sta_ana_jeepney',
      name: 'Sta. Ana Jeepney Transport Service Cooperative',
      category: 'public_transport',
      address: 'Zone 2, Brgy. Santa Ana, Tagoloan, Misamis Oriental',
      barangayId: 'brgy_santa_ana',
      barangayName: 'Santa Ana',
      landmark: 'Zone 2, Sta. Ana',
      lat: null,
      lng: null,
      transportType: 'Public Utility Jeepney (PUJ) Cooperative',
      isMotorcycleTerminal: false,
      rushAffiliation: 'not_affiliated',
      serviceTypes: [],
      operatingHours: 'Pending confirmation',
      status: 'inactive',
      verificationStatus: 'VERIFIED',
      source: 'Region X Accredited Transport Cooperative Directory — Verified as PUJ cooperative (non-motorcycle, not affiliated with Tagoloan Rush)',
      lastVerifiedDate: verifiedDate,
      assignedRiderIds: [],
      notes: 'Documented public transport cooperative (jeepney, not habal-habal).',
      createdAt: now,
      updatedAt: now,
    },
  ];

  // Per-service fare policies — all start pending_configuration so unverified demo fares are never shown as official
  const farePolicies: FarePolicyRecord[] = [
    {
      serviceType: 'pasakay',
      label: 'Pasakay (Motorcycle Ride)',
      status: 'pending_configuration',
      baseFee: null,
      perKmRate: null,
      waitingChargePerMin: null,
      cancellationFee: null,
      commissionPct: null,
      paymentMethods: ['cash'],
      notes: 'Pending Tagoloan Rush administrator rate confirmation. Fare is agreed directly between customer and chosen rider until confirmed.',
      updatedAt: now,
    },
    {
      serviceType: 'pasugo',
      label: 'Pasugo (Send / Deliver Item)',
      status: 'pending_configuration',
      baseFee: null,
      perKmRate: null,
      waitingChargePerMin: null,
      cancellationFee: null,
      commissionPct: null,
      paymentMethods: ['cash'],
      notes: 'Pending Tagoloan Rush administrator service & delivery fee confirmation.',
      updatedAt: now,
    },
    {
      serviceType: 'pabili',
      label: 'Pasa-Buy (Buy & Deliver on Behalf)',
      status: 'pending_configuration',
      baseFee: null,
      perKmRate: null,
      waitingChargePerMin: null,
      cancellationFee: null,
      commissionPct: null,
      paymentMethods: ['cash'],
      notes: 'Pending Tagoloan Rush administrator Pasa-Buy fee & purchase cap confirmation.',
      updatedAt: now,
    },
    {
      serviceType: 'pickup',
      label: 'Pick-Up (Collect & Transport Item)',
      status: 'pending_configuration',
      baseFee: null,
      perKmRate: null,
      waitingChargePerMin: null,
      cancellationFee: null,
      commissionPct: null,
      paymentMethods: ['cash'],
      notes: 'Pending Tagoloan Rush administrator Pick-Up fee confirmation.',
      updatedAt: now,
    },
  ];

  const verificationSources: VerificationSourceRecord[] = [
    {
      id: 'vsrc_tagoloan_rush_ops',
      subject: 'Tagoloan Rush Organizational Workflow & Bugo Rush Extension',
      category: 'organization',
      status: 'PARTIALLY VERIFIED',
      summary: 'Community-based rider network in Tagoloan (extension of Bugo Rush) operating via customer posts, rider location comments, customer choice, private messaging, and BOOKED confirmation. Exact official rules, logo standard, and allowed services require direct Tagoloan Rush admin confirmation.',
      sourceRef: 'Public listings & community group leads (foodyas.com / Facebook group share link)',
      lastCheckedDate: verifiedDate,
      updatedAt: now,
    },
    {
      id: 'vsrc_barangays_philatlas',
      subject: 'Tagoloan 10 Official Barangays & Center Coordinates',
      category: 'barangay',
      status: 'VERIFIED',
      summary: 'Confirmed all 10 barangays (Baluarte, Casinglot, Gracia, Mohon, Natumolan, Poblacion, Rosario, Santa Ana, Santa Cruz, Sugbongcogon), 2020 Census population (80,319), and barangay center coordinates via PhilAtlas.',
      sourceRef: 'philatlas.com (Tagoloan, Misamis Oriental)',
      lastCheckedDate: verifiedDate,
      updatedAt: now,
    },
    {
      id: 'vsrc_slhbtc_excluded',
      subject: 'SLHBTC Tagoloan Terminal (Excluded Lead)',
      category: 'terminal',
      status: 'VERIFIED',
      summary: 'Verified as SL Harbor Bulk Terminal Corporation in Zone 4, Brgy. Gracia — an industrial bulk cargo port terminal, NOT a habal-habal passenger terminal. Excluded from motorcycle terminal directory.',
      sourceRef: 'ISM/ISPS port facility registry (ism-isps.com)',
      lastCheckedDate: verifiedDate,
      updatedAt: now,
    },
    {
      id: 'vsrc_public_market',
      subject: 'New Tagoloan Public Market & Habal-habal Associations',
      category: 'terminal',
      status: 'FOR ADMIN CONFIRMATION',
      summary: 'New Tagoloan Public Market (Poblacion), Tagoloan Market Habal-habal Operators/Drivers Association, and Gracia United Association exist in public records, but exact terminal pins and Tagoloan Rush affiliation are unconfirmed.',
      sourceRef: 'pia.gov.ph, emb.gov.ph, local transport records',
      lastCheckedDate: verifiedDate,
      updatedAt: now,
    },
    {
      id: 'vsrc_fare_policies',
      subject: 'Official Tagoloan Rush Fare & Fee Schedule',
      category: 'pricing',
      status: 'FOR ADMIN CONFIRMATION',
      summary: 'Official Pasakay, Pasugo, Pasa-Buy, and Pick-Up rates, waiting fees, cancellation rules, and payment methods are not yet confirmed. All service policies remain Pending Configuration until updated by Admin.',
      sourceRef: 'Awaiting Tagoloan Rush administrator confirmation',
      lastCheckedDate: verifiedDate,
      updatedAt: now,
    },
  ];

  const announcements: AnnouncementRecord[] = [
    {
      id: 'ann_welcome_rush',
      title: 'Welcome to Tagoloan Rush Community Booking',
      body: 'Post your Pasakay, Pasugo, Pasa-Buy, or Pick-Up request publicly or anonymously. Verified riders will respond with their current barangay/location so you can choose your preferred rider and confirm BOOKED safely.',
      audience: 'all',
      pinned: true,
      active: true,
      createdBy: 'system',
      createdByName: 'Tagoloan Rush Admin',
      createdAt: now,
      updatedAt: now,
    },
  ];

  return {
    barangays,
    terminals,
    serviceAreas,
    farePolicies,
    farePolicyHistory: [] as FarePolicyHistoryEntry[],
    announcements,
    verificationSources,
    serviceRequests: [] as ServiceRequestRecord[],
    riderResponses: [] as RiderResponseRecord[],
    bookingEvents: [] as BookingEventRecord[],
  };
}

export function createDefaultMessengerSeed(bookings: Booking[], now: string) {
  const messengerConfig: MessengerConfig = {
    photoSharingEnabled: true,
    maxPhotoSizeMb: 5,
    allowedMimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
    retentionDays: 180,
    rateLimitPerMinute: 25,
    updatedAt: now,
  };

  const conversations: ChatConversation[] = [];
  const chatMessages: ChatMessage[] = [];

  for (const b of bookings) {
    if (!b.riderId) continue;
    const convId = `conv_ride_${b.id}`;
    const convStatus: ChatConversation['status'] =
      b.status === 'completed'
        ? 'completed'
        : b.status === 'cancelled'
          ? 'cancelled'
          : 'active';
    conversations.push({
      id: convId,
      contextType: 'ride',
      contextId: b.id,
      passengerId: b.passengerId,
      riderId: b.riderId,
      title: `Pa-Ride · ${b.pickup.name} → ${b.destination.name}`,
      subtitle: `Booking ${b.id}`,
      status: convStatus,
      participants: [
        {
          userId: b.passengerId,
          role: 'passenger',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: now,
          joinedAt: b.createdAt,
        },
        {
          userId: b.riderId,
          role: 'rider',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: now,
          joinedAt: b.createdAt,
        },
      ],
      lastMessagePreview: 'Trip conversation activated. Text & photo messaging ready.',
      lastMessageAt: b.updatedAt,
      statusHistory: [
        {
          status: convStatus,
          note: 'Conversation linked to ride booking.',
          timestamp: b.createdAt,
        },
      ],
      createdAt: b.createdAt,
      updatedAt: b.updatedAt,
    });
    chatMessages.push({
      id: `msg_seed_${b.id}`,
      conversationId: convId,
      senderId: 'system',
      senderName: 'Tagoloan Ride',
      senderRole: 'system',
      messageType: 'system',
      body: 'Trip conversation activated. You can send text messages, emojis, and photos here (no voice or video calls).',
      attachment: null,
      reactions: [],
      deliveryStatus: 'read',
      deliveredAt: b.updatedAt,
      readAt: b.updatedAt,
      createdAt: b.createdAt,
    });
  }

  return {
    messengerConfig,
    conversations,
    chatMessages,
    messageReports: [] as MessageReport[],
  };
}

export function createDefaultPasugoSeed(now: string) {
  const mkStore = (
    id: string,
    name: string,
    category: string,
    barangay: string,
    address: string,
    lat: number,
    lng: number,
    openHours = '07:00 - 22:00',
  ): PasugoStore => {
    const { mapX, mapY } = projectTagoloanLatLngToPercent(lat, lng);
    return { id, name, category, barangay, address, lat, lng, mapX, mapY, openHours, active: true };
  };

  const pasugoStores: PasugoStore[] = [
    mkStore(
      'store_jollibee',
      'Jollibee Tagoloan',
      'Food & Drinks',
      'Poblacion',
      'National Highway, Brgy. Poblacion, Tagoloan',
      8.5389,
      124.7532,
      '06:00 - 22:00',
    ),
    mkStore(
      'store_7eleven',
      '7-Eleven Tagoloan Poblacion',
      'Convenience Store',
      'Poblacion',
      'Poblacion Town Proper, Tagoloan',
      8.5396,
      124.7544,
      '24 Hours',
    ),
    mkStore(
      'store_mercury',
      'Mercury Drug Tagoloan',
      'Pharmacy & Medicine',
      'Poblacion',
      'National Highway, Brgy. Poblacion, Tagoloan',
      8.5384,
      124.7528,
      '07:00 - 21:00',
    ),
    mkStore(
      'store_casinglot_mkt',
      'Casinglot Public Market & Groceries',
      'Groceries',
      'Casinglot',
      'Butuan–CDO Rd, Brgy. Casinglot, Tagoloan',
      8.5178,
      124.755,
      '05:00 - 19:00',
    ),
    mkStore(
      'store_chowking',
      'Chowking & Food Hub Sta. Cruz',
      'Food & Drinks',
      'Santa Cruz',
      'PHIVIDEC Commercial Strip, Brgy. Santa Cruz, Tagoloan',
      8.5501,
      124.7652,
      '08:00 - 21:00',
    ),
    mkStore(
      'store_bakeshop',
      "Julie's Bakeshop & Milk Tea Hub",
      'Bakery & Snacks',
      'Baluarte',
      'Brgy. Baluarte Junction, Tagoloan',
      8.5405,
      124.7484,
      '06:00 - 20:00',
    ),
    mkStore(
      'store_supermarket',
      'Tagoloan Fresh Mart Supermarket',
      'Groceries',
      'Natumolan',
      'National Highway, Brgy. Natumolan, Tagoloan',
      8.5358,
      124.7671,
      '07:00 - 21:00',
    ),
    mkStore(
      'store_rose_pharmacy',
      'Rose Pharmacy Santa Cruz',
      'Pharmacy & Medicine',
      'Santa Cruz',
      'Near Polymedic Hospital, Brgy. Santa Cruz, Tagoloan',
      8.5507,
      124.7662,
      '07:00 - 22:00',
    ),
  ];

  const pasugoConfig: PasugoConfig = {
    serviceFee: 35,
    baseDeliveryFee: 25,
    perKmDeliveryRate: 10,
    groupHandlingFee: 20,
    maxPurchaseLimit: 3000,
    riderCommissionPct: 15,
    permittedCategories: [
      'Food & Drinks',
      'Groceries',
      'Pharmacy & Medicine',
      'Bakery & Snacks',
      'Convenience Store',
      'Documents & Essentials',
    ],
    prohibitedKeywords: [
      'weapon',
      'gun',
      'firearm',
      'explosive',
      'ammunition',
      'shabu',
      'marijuana',
      'cocaine',
      'illegal',
      'stolen',
      'firecracker',
    ],
    updatedAt: now,
  };

  return {
    pasugoConfig,
    pasugoStores,
    pasugoRequests: [] as PasugoRequest[],
    pasugoMessages: [] as PasugoMessage[],
  };
}

export function createDefaultGamificationSeed(users: User[], now: string) {
  const nextMonthIso = new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString();
  const nextWeekIso = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString();

  const gamificationConfig: GamificationConfig = {
    passengerPointsPerRide: 50,
    riderPointsPerRide: 60,
    streakBonusPoints: 75,
    streakTargetDays: 3,
    referralBonusPoints: 120,
    birthdayBonusPoints: 200,
    fiveStarRatingBonus: 30,
    monthlyAwardBonusPoints: 500,
    riderScoreWeightRides: 4,
    riderScoreWeightRating: 18,
    riderScoreWeightReliability: 0.45,
    riderScoreWeightSafety: 0.55,
    promoCampaignName: 'Tagoloan Commuter Boost',
    promoCampaignMultiplier: 1.25,
    promoCampaignActive: true,
    updatedAt: now,
  };

  const membershipTiers: MembershipTier[] = [
    {
      id: 'tier_pas_bronze',
      role: 'passenger',
      slug: 'bronze',
      name: 'Bronze Passenger',
      description: 'Starting membership — earn reward points on every verified completed ride.',
      minPoints: 0,
      minRides: 0,
      minRating: 0,
      pointsMultiplier: 1.0,
      benefits: ['Earn 50 pts per completed ride', 'Access to daily & weekly challenges', 'Digital loyalty badge'],
      active: true,
    },
    {
      id: 'tier_pas_silver',
      role: 'passenger',
      slug: 'silver',
      name: 'Silver Passenger',
      description: 'Regular Tagoloan commuter — unlock exclusive promos and ride discounts.',
      minPoints: 250,
      minRides: 3,
      minRating: 4.2,
      pointsMultiplier: 1.2,
      benefits: ['1.2x ride points multiplier', 'Exclusive Silver ride discount vouchers', 'Streak bonus eligibility'],
      active: true,
    },
    {
      id: 'tier_pas_gold',
      role: 'passenger',
      slug: 'gold',
      name: 'Gold Passenger',
      description: 'Frequent passenger — higher rewards, special vouchers & priority offers.',
      minPoints: 700,
      minRides: 10,
      minRating: 4.5,
      pointsMultiplier: 1.5,
      benefits: ['1.5x ride points multiplier', 'Priority promotional vouchers', 'Birthday bonus points'],
      active: true,
    },
    {
      id: 'tier_pas_platinum',
      role: 'passenger',
      slug: 'platinum',
      name: 'Platinum Passenger',
      description: 'Premium Tagoloan loyalty tier — maximum perks and recognition events.',
      minPoints: 1500,
      minRides: 25,
      minRating: 4.7,
      pointsMultiplier: 2.0,
      benefits: ['2.0x ride points multiplier', 'VIP exclusive vouchers & zero-fee perks', 'Passenger of the Month spotlight'],
      active: true,
    },
    {
      id: 'tier_rdr_bronze',
      role: 'rider',
      slug: 'bronze',
      name: 'Bronze Rider',
      description: 'Developing Tagoloan rider establishing verified ride completion history.',
      minPoints: 0,
      minRides: 0,
      minRating: 0,
      pointsMultiplier: 1.0,
      benefits: ['Earn 60 pts per verified trip', 'Safety & service badge tracking', 'Monthly leaderboard entry'],
      active: true,
    },
    {
      id: 'tier_rdr_silver',
      role: 'rider',
      slug: 'silver',
      name: 'Silver Rider',
      description: 'Consistent rider recognized for reliable service and completed rides.',
      minPoints: 400,
      minRides: 10,
      minRating: 4.5,
      pointsMultiplier: 1.2,
      benefits: ['1.2x achievement points', 'Fuel & maintenance voucher access', 'Silver Rider profile emblem'],
      active: true,
    },
    {
      id: 'tier_rdr_gold',
      role: 'rider',
      slug: 'gold',
      name: 'Gold Rider',
      description: 'High-performing rider unlocking special incentives and recognition.',
      minPoints: 1200,
      minRides: 50,
      minRating: 4.75,
      pointsMultiplier: 1.5,
      benefits: ['1.5x achievement points', 'Reduced commission promo vouchers', 'Gold Rider priority badge'],
      active: true,
    },
    {
      id: 'tier_rdr_platinum',
      role: 'rider',
      slug: 'platinum',
      name: 'Platinum Rider',
      description: 'Outstanding Tagoloan rider with top safety, reliability & passenger ratings.',
      minPoints: 2500,
      minRides: 120,
      minRating: 4.88,
      pointsMultiplier: 2.0,
      benefits: ['2.0x achievement points', 'Exclusive Platinum cash & gear incentives', 'Rider of the Month Hall of Fame'],
      active: true,
    },
  ];

  const achievementDefinitions: AchievementDefinition[] = [
    {
      id: 'ach_rider_of_month',
      role: 'rider',
      slug: 'rider_of_the_month',
      name: 'Rider of the Month',
      description: 'Highest overall weighted monthly performance (rides, rating, reliability & safety).',
      iconKey: 'trophy',
      bonusPoints: 500,
      limitedTime: true,
      active: true,
    },
    {
      id: 'ach_most_rides',
      role: 'rider',
      slug: 'most_completed_rides',
      name: 'Most Completed Rides',
      description: 'Completed 100+ verified trips across Tagoloan.',
      iconKey: 'speed',
      bonusPoints: 200,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_passenger_favorite',
      role: 'rider',
      slug: 'passenger_favorite',
      name: 'Passenger Favorite',
      description: 'Maintains a 4.90+ qualifying passenger rating.',
      iconKey: 'favorite',
      bonusPoints: 180,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_safety_champion',
      role: 'rider',
      slug: 'safety_champion',
      name: 'Safety Champion',
      description: '97%+ smooth ride safety score with zero safety incidents.',
      iconKey: 'shield',
      bonusPoints: 160,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_most_reliable',
      role: 'rider',
      slug: 'most_reliable_rider',
      name: 'Most Reliable Rider',
      description: 'Consistent online availability and 95%+ trip completion rate.',
      iconKey: 'verified',
      bonusPoints: 150,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_rising_star',
      role: 'rider',
      slug: 'rising_star',
      name: 'Rising Star',
      description: 'Rapidly improving rider performance and strong passenger reviews.',
      iconKey: 'trending_up',
      bonusPoints: 120,
      limitedTime: true,
      active: true,
    },
    {
      id: 'ach_perfect_service',
      role: 'rider',
      slug: 'perfect_service',
      name: 'Perfect Service',
      description: 'Consistently earns 5-star passenger feedback.',
      iconKey: 'stars',
      bonusPoints: 150,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_pas_first_ride',
      role: 'passenger',
      slug: 'first_ride_explorer',
      name: 'Tagoloan Explorer',
      description: 'Completed your first verified Tagoloan Ride trip.',
      iconKey: 'explore',
      bonusPoints: 50,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_pas_streak',
      role: 'passenger',
      slug: 'streak_commuter',
      name: 'Streak Commuter',
      description: 'Booked and completed 3+ consecutive riding days.',
      iconKey: 'bolt',
      bonusPoints: 100,
      limitedTime: false,
      active: true,
    },
    {
      id: 'ach_pas_of_month',
      role: 'passenger',
      slug: 'passenger_of_the_month',
      name: 'Passenger of the Month',
      description: 'Recognized for top monthly loyalty, streaks, and verified trips.',
      iconKey: 'diamond',
      bonusPoints: 350,
      limitedTime: true,
      active: true,
    },
  ];

  const rewardVouchers: RewardVoucher[] = [
    {
      id: 'vch_pas_15',
      role: 'passenger',
      title: '₱15 Ride Discount Voucher',
      description: 'Save ₱15 on any Tagoloan motorcycle, tricycle, or sedan ride.',
      pointsCost: 120,
      discountPhp: 15,
      minTierSlug: 'bronze',
      expiresAt: nextMonthIso,
      active: true,
      stock: 200,
      campaignTag: 'Everyday Commuter',
    },
    {
      id: 'vch_pas_40',
      role: 'passenger',
      title: '₱40 Silver/Gold Commuter Pass',
      description: 'Exclusive loyalty discount for Silver, Gold & Platinum passengers.',
      pointsCost: 260,
      discountPhp: 40,
      minTierSlug: 'silver',
      expiresAt: nextMonthIso,
      active: true,
      stock: 100,
      campaignTag: 'Loyalty Promo',
    },
    {
      id: 'vch_pas_100',
      role: 'passenger',
      title: '₱100 VIP Executive Voucher',
      description: 'Premium ride discount unlocked for Gold & Platinum members.',
      pointsCost: 550,
      discountPhp: 100,
      minTierSlug: 'gold',
      expiresAt: nextMonthIso,
      active: true,
      stock: 50,
      campaignTag: 'VIP Exclusive',
    },
    {
      id: 'vch_rdr_fuel',
      role: 'rider',
      title: '₱100 Tagoloan Fuel Incentive',
      description: 'Redeem achievement points for a ₱100 local fuel partner voucher.',
      pointsCost: 300,
      discountPhp: 100,
      minTierSlug: 'bronze',
      expiresAt: nextMonthIso,
      active: true,
      stock: 120,
      campaignTag: 'Fuel Support',
    },
    {
      id: 'vch_rdr_comm',
      role: 'rider',
      title: 'Zero-Commission Shift Pass',
      description: 'Keep 100% of net fares on your next qualifying shift.',
      pointsCost: 500,
      discountPhp: 150,
      minTierSlug: 'silver',
      expiresAt: nextMonthIso,
      active: true,
      stock: 60,
      campaignTag: 'Rider Bonus',
    },
  ];

  const challenges: GamificationChallenge[] = [
    {
      id: 'chg_pas_weekly_5',
      role: 'passenger',
      cadence: 'weekly',
      title: 'Weekly Commuter Sprint',
      description: 'Complete 5 verified rides this week to unlock 150 bonus points.',
      metric: 'completed_rides',
      targetCount: 5,
      bonusPoints: 150,
      active: true,
      endsAt: nextWeekIso,
    },
    {
      id: 'chg_pas_daily_2',
      role: 'passenger',
      cadence: 'daily',
      title: 'Round-Trip Today',
      description: 'Complete 2 rides today for an instant 60-point reward.',
      metric: 'completed_rides',
      targetCount: 2,
      bonusPoints: 60,
      active: true,
      endsAt: nextWeekIso,
    },
    {
      id: 'chg_rdr_weekly_10',
      role: 'rider',
      cadence: 'weekly',
      title: 'Service Excellence Week',
      description: 'Complete 10 verified rides with high safety to earn 250 bonus points.',
      metric: 'completed_rides',
      targetCount: 10,
      bonusPoints: 250,
      active: true,
      endsAt: nextWeekIso,
    },
    {
      id: 'chg_rdr_5star',
      role: 'rider',
      cadence: 'weekly',
      title: 'Five-Star Service Streak',
      description: 'Receive 3 five-star passenger ratings this week for 200 bonus points.',
      metric: 'five_star_trips',
      targetCount: 3,
      bonusPoints: 200,
      active: true,
      endsAt: nextWeekIso,
    },
  ];

  const rewardAccounts: UserRewardAccount[] = [];
  const rewardTransactions: RewardTransaction[] = [];
  const userAchievements: UserAchievementRecord[] = [];

  for (const u of users) {
    if (u.role === 'admin') continue;
    const isSeedCarlos = u.id === 'usr_rider_carlos';
    const isSeedMarco = u.id === 'usr_rider_marco';
    const isSeedLucas = u.id === 'usr_rider_lucas';
    const isSeedMuhammad = u.id === 'usr_passenger_muhammad';

    const startPoints = isSeedCarlos
      ? 2680
      : isSeedMarco
        ? 1850
        : isSeedLucas
          ? 740
          : isSeedMuhammad
            ? 320
            : 0;
    const tierSlug =
      u.role === 'rider'
        ? startPoints >= 2500
          ? 'platinum'
          : startPoints >= 1200
            ? 'gold'
            : startPoints >= 400
              ? 'silver'
              : 'bronze'
        : startPoints >= 1500
          ? 'platinum'
          : startPoints >= 700
            ? 'gold'
            : startPoints >= 250
              ? 'silver'
              : 'bronze';
    const tierId = `tier_${u.role === 'passenger' ? 'pas' : 'rdr'}_${tierSlug}`;
    const codePrefix = u.fullName.replace(/[^A-Za-z]/g, '').slice(0, 4).toUpperCase() || 'TAGO';
    const referralCode = `${codePrefix}-${u.id.slice(-4).toUpperCase()}`;

    rewardAccounts.push({
      userId: u.id,
      role: u.role,
      currentTierId: tierId,
      currentTierSlug: tierSlug,
      availablePoints: startPoints,
      lifetimePoints: startPoints,
      redeemedPoints: 0,
      currentStreak: isSeedMuhammad ? 2 : 0,
      longestStreak: isSeedMuhammad ? 4 : 0,
      referralCode,
      referralRewarded: false,
      monthlyScore: isSeedCarlos ? 196.4 : isSeedMarco ? 178.2 : isSeedLucas ? 142.5 : 85,
      updatedAt: now,
    });

    if (startPoints > 0) {
      rewardTransactions.push({
        id: `rtx_seed_${u.id.slice(-6)}`,
        userId: u.id,
        txType: 'ride_earned',
        pointsDelta: startPoints,
        description: 'Historical verified rides loyalty balance',
        suspicious: false,
        reviewed: true,
        idempotencyKey: `seed_init:${u.id}`,
        createdAt: now,
      });
    }

    if (isSeedCarlos) {
      userAchievements.push(
        {
          id: 'uach_carlos_fav',
          userId: u.id,
          achievementId: 'ach_passenger_favorite',
          slug: 'passenger_favorite',
          name: 'Passenger Favorite',
          description: 'Maintains a 4.90+ qualifying passenger rating.',
          iconKey: 'favorite',
          periodKey: 'lifetime',
          limitedTime: false,
          unlockedAt: now,
        },
        {
          id: 'uach_carlos_safe',
          userId: u.id,
          achievementId: 'ach_safety_champion',
          slug: 'safety_champion',
          name: 'Safety Champion',
          description: '97%+ smooth ride safety score with zero safety incidents.',
          iconKey: 'shield',
          periodKey: 'lifetime',
          limitedTime: false,
          unlockedAt: now,
        },
        {
          id: 'uach_carlos_rides',
          userId: u.id,
          achievementId: 'ach_most_rides',
          slug: 'most_completed_rides',
          name: 'Most Completed Rides',
          description: 'Completed 100+ verified trips across Tagoloan.',
          iconKey: 'speed',
          periodKey: 'lifetime',
          limitedTime: false,
          unlockedAt: now,
        },
      );
    } else if (isSeedMuhammad) {
      userAchievements.push({
        id: 'uach_muhammad_first',
        userId: u.id,
        achievementId: 'ach_pas_first_ride',
        slug: 'first_ride_explorer',
        name: 'Tagoloan Explorer',
        description: 'Completed your first verified Tagoloan Ride trip.',
        iconKey: 'explore',
        periodKey: 'lifetime',
        limitedTime: false,
        unlockedAt: now,
      });
    }
  }

  return {
    gamificationConfig,
    membershipTiers,
    rewardAccounts,
    rewardTransactions,
    achievementDefinitions,
    userAchievements,
    rewardVouchers,
    voucherRedemptions: [] as VoucherRedemption[],
    challenges,
    challengeProgress: [] as ChallengeProgressRecord[],
    leaderboardSnapshots: {} as Record<string, LeaderboardEntry[]>,
    monthlyAwards: [] as MonthlyAwardRecord[],
    notificationDedupKeys: [] as string[],
  };
}

export function resolveDataDir(): string {
  const envDir =
    process.env.RAILWAY_VOLUME_MOUNT_PATH?.trim() ||
    process.env.DATA_DIR?.trim();
  if (envDir) return path.resolve(envDir);
  return path.resolve(process.cwd(), 'data');
}

export function resolveUploadsDir(): string {
  const envDir =
    process.env.RAILWAY_VOLUME_MOUNT_PATH?.trim() ||
    process.env.DATA_DIR?.trim();
  if (envDir) return path.resolve(envDir, 'uploads');
  return path.resolve(process.cwd(), 'uploads');
}

export class RiderStore {
  private filePath: string;
  private state: DatabaseState;
  private writePending = false;
  private liveTrails = new Map<
    string,
    Array<{ lat: number; lng: number; mapX: number; mapY: number }>
  >();

  constructor(filePath = path.resolve(resolveDataDir(), 'rider-db.json')) {
    this.filePath = filePath;
    this.state = this.loadOrInit();
    this.ensureConfiguredAdmin();
  }

  /**
   * Ensures that if ADMIN_EMAIL & ADMIN_PASSWORD are configured in environment
   * variables (e.g. Railway Variables), the single official Administrator account
   * is always present even after fresh container restarts — while strictly
   * preserving any existing single Administrator account without duplicating it.
   */
  private ensureConfiguredAdmin() {
    if (this.hasAdmin()) return;
    const envEmail = process.env.ADMIN_EMAIL?.trim().toLowerCase() ?? '';
    const envPass = process.env.ADMIN_PASSWORD?.trim() ?? '';
    if (!envEmail || !envEmail.includes('@') || envPass.length < 8) return;
    const envName =
      process.env.ADMIN_NAME?.trim() || 'Tagoloan Rides Administrator';
    const rawPhone = (process.env.ADMIN_PHONE?.trim() ?? '').replace(/[^\d]/g, '');
    const envPhone =
      rawPhone.length === 11
        ? rawPhone
        : rawPhone.length === 12 && rawPhone.startsWith('63')
          ? `0${rawPhone.slice(2)}`
          : '09170000000';
    const now = new Date().toISOString();
    const adminId = this.createId('usr_admin');
    this.state.users.push({
      id: adminId,
      role: 'admin',
      fullName: envName,
      email: envEmail,
      phone: envPhone,
      passwordHash: hashPassword(envPass),
      avatarUrl: '/src/assets/images/avatar_driver_carlos_1796355008569.jpg',
      status: 'active',
      verified: true,
      permissions: [
        'manage_users',
        'verify_riders',
        'configure_fares',
        'manage_finances',
        'view_audit_logs',
      ],
      createdAt: now,
      updatedAt: now,
    });
    this.persistSync(this.state);
  }

  private loadOrInit(): DatabaseState {
    try {
      if (fs.existsSync(this.filePath)) {
        const raw = fs.readFileSync(this.filePath, 'utf8');
        const parsed = JSON.parse(raw) as DatabaseState;
        if (parsed && Array.isArray(parsed.users)) {
          const needsTagoloanMigration =
            (parsed.schemaVersion ?? 1) < 2 ||
            parsed.presetsLocations?.[0]?.name === 'PITX Terminal';
          if (needsTagoloanMigration) {
            parsed.schemaVersion = 2;
            parsed.presetsLocations = TAGOLOAN_LOCATIONS;
            parsed.systemSettings = {
              ...parsed.systemSettings,
              operatingAreas: [
                'Tagoloan, Misamis Oriental',
                'Poblacion',
                'Baluarte',
                'Casinglot',
                'Natumolan',
                'Santa Cruz',
                'Santa Ana',
                'Mohon',
                'Sugbongcogon',
                'Gracia',
                'Rosario',
              ],
            };
            const defaults = [
              { lat: 8.5325, lng: 124.7525 },
              { lat: 8.5432, lng: 124.7605 },
              { lat: 8.5262, lng: 124.7565 },
              { lat: 8.5482, lng: 124.772 },
            ];
            parsed.riders.forEach((rider, idx) => {
              if (rider.currentLocation.lat > 10) {
                const target = defaults[idx % defaults.length];
                rider.currentLocation = {
                  ...target,
                  ...projectTagoloanLatLngToPercent(target.lat, target.lng),
                  updatedAt: new Date().toISOString(),
                };
              }
            });
            parsed.passengers.forEach((p) => {
              if (p.savedLocations.some((s) => s.lat > 10)) {
                p.savedLocations = [
                  { ...TAGOLOAN_LOCATIONS[0], id: 'loc_home', label: 'Home' },
                  { ...TAGOLOAN_LOCATIONS[2], id: 'loc_work', label: 'Work' },
                  { ...TAGOLOAN_LOCATIONS[1], id: 'loc_fav_1', label: 'Favorite' },
                ];
              }
            });
            this.persistSync(parsed);
          }
          if (!Array.isArray(parsed.bannedIdentifiers)) {
            parsed.bannedIdentifiers = [];
          }
          if (!parsed.gamificationConfig || !Array.isArray(parsed.membershipTiers)) {
            const defaults = createDefaultGamificationSeed(
              parsed.users ?? [],
              new Date().toISOString(),
            );
            Object.assign(parsed, defaults);
            this.persistSync(parsed);
          }
          if (!parsed.pasugoConfig || !Array.isArray(parsed.pasugoStores)) {
            const pasugoDefaults = createDefaultPasugoSeed(new Date().toISOString());
            Object.assign(parsed, pasugoDefaults);
            this.persistSync(parsed);
          }
          if (!parsed.messengerConfig || !Array.isArray(parsed.conversations)) {
            const messengerDefaults = createDefaultMessengerSeed(
              parsed.bookings ?? [],
              new Date().toISOString(),
            );
            Object.assign(parsed, messengerDefaults);
            this.persistSync(parsed);
          }
          if (
            (parsed.schemaVersion ?? 2) < 3 ||
            !Array.isArray(parsed.barangays) ||
            !Array.isArray(parsed.terminals) ||
            !Array.isArray(parsed.serviceAreas) ||
            !Array.isArray(parsed.farePolicies) ||
            !Array.isArray(parsed.serviceRequests)
          ) {
            const rushDefaults = createDefaultTagoloanRushSeed(new Date().toISOString());
            parsed.schemaVersion = 3;
            parsed.barangays = Array.isArray(parsed.barangays) && parsed.barangays.length > 0
              ? parsed.barangays
              : rushDefaults.barangays;
            parsed.terminals = Array.isArray(parsed.terminals)
              ? parsed.terminals
              : rushDefaults.terminals;
            parsed.serviceAreas = Array.isArray(parsed.serviceAreas) && parsed.serviceAreas.length > 0
              ? parsed.serviceAreas
              : rushDefaults.serviceAreas;
            parsed.farePolicies = Array.isArray(parsed.farePolicies) && parsed.farePolicies.length > 0
              ? parsed.farePolicies
              : rushDefaults.farePolicies;
            parsed.farePolicyHistory = Array.isArray(parsed.farePolicyHistory)
              ? parsed.farePolicyHistory
              : [];
            parsed.announcements = Array.isArray(parsed.announcements)
              ? parsed.announcements
              : rushDefaults.announcements;
            parsed.verificationSources = Array.isArray(parsed.verificationSources) && parsed.verificationSources.length > 0
              ? parsed.verificationSources
              : rushDefaults.verificationSources;
            parsed.serviceRequests = Array.isArray(parsed.serviceRequests)
              ? parsed.serviceRequests
              : [];
            parsed.riderResponses = Array.isArray(parsed.riderResponses)
              ? parsed.riderResponses
              : [];
            parsed.bookingEvents = Array.isArray(parsed.bookingEvents)
              ? parsed.bookingEvents
              : [];
            // Ensure seeded demo riders are explicitly tagged as demo locations rather than live GPS
            for (const r of parsed.riders ?? []) {
              if (!r.locationSource) {
                r.locationSource = r.userId.startsWith('usr_rider_') ? 'demo' : 'manual';
              }
              if (typeof r.officialLogoApproved !== 'boolean') {
                r.officialLogoApproved = r.verificationStatus === 'approved';
              }
            }
            this.persistSync(parsed);
          }
          if (
            (parsed.schemaVersion ?? 3) < 4 ||
            !parsed.onboardingConfig ||
            !Array.isArray(parsed.userOnboardingProgress)
          ) {
            const onbDefaults = createDefaultOnboardingSeed(new Date().toISOString());
            parsed.schemaVersion = 4;
            parsed.onboardingConfig =
              parsed.onboardingConfig ?? onbDefaults.onboardingConfig;
            parsed.userOnboardingProgress = Array.isArray(
              parsed.userOnboardingProgress,
            )
              ? parsed.userOnboardingProgress
              : [];
            this.persistSync(parsed);
          }
          if ((parsed.schemaVersion ?? 4) < 5 || !parsed.appRelease) {
            parsed.schemaVersion = 5;
            parsed.appRelease =
              parsed.appRelease ?? createDefaultAppRelease(new Date().toISOString());
            this.persistSync(parsed);
          } else {
            const bundledRelease = createDefaultAppRelease(new Date().toISOString());
            if ((parsed.appRelease.buildNumber ?? 0) < bundledRelease.buildNumber) {
              parsed.appRelease = bundledRelease;
              this.persistSync(parsed);
            }
          }
          if ((parsed.schemaVersion ?? 5) < 6 || !Array.isArray(parsed.userFeedback)) {
            parsed.schemaVersion = 6;
            parsed.userFeedback = Array.isArray(parsed.userFeedback)
              ? parsed.userFeedback
              : [];
            this.persistSync(parsed);
          }
          if (parsed.systemSettings && !parsed.systemSettings.gcashMerchant) {
            parsed.systemSettings.gcashMerchant = {
              accountName: 'Tagoloan Rides Official',
              mobileNumber: '',
              qrImageUrl: '',
              instructions:
                'Send the exact amount via your GCash app to the official Tagoloan Rides GCash account, then enter the GCash Reference Number and upload a clear receipt screenshot. The system scans and verifies your receipt automatically in real time.',
            };
            this.persistSync(parsed);
          }
          return parsed;
        }
      }
    } catch {
      // Fall back to fresh seed if corrupted
    }
    const seed = createSeedState();
    this.persistSync(seed);
    return seed;
  }

  private persistSync(snapshot: DatabaseState) {
    const dir = path.dirname(this.filePath);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    const tmp = `${this.filePath}.${process.pid}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(snapshot, null, 2), 'utf8');
    fs.renameSync(tmp, this.filePath);
  }

  save() {
    if (this.writePending) return;
    this.writePending = true;
    try {
      this.persistSync(this.state);
    } finally {
      this.writePending = false;
    }
  }

  getState(): DatabaseState {
    return this.state;
  }

  hasAdmin(): boolean {
    return this.state.users.some((u) => u.role === 'admin');
  }

  findUserByEmailOrPhone(identifier: string): User | undefined {
    const normalized = identifier.trim().toLowerCase();
    const toLocal11 = (raw: string) => {
      const compact = raw.trim().replace(/[\s\-()]/g, '');
      if (/^\+639\d{9}$/.test(compact)) return `0${compact.slice(3)}`;
      if (/^639\d{9}$/.test(compact)) return `0${compact.slice(2)}`;
      return compact.toLowerCase();
    };
    const normPhone = toLocal11(normalized);
    return this.state.users.find(
      (u) =>
        u.email.toLowerCase() === normalized ||
        u.phone.toLowerCase() === normalized ||
        toLocal11(u.phone) === normPhone,
    );
  }

  findUserById(id: string): User | undefined {
    return this.state.users.find((u) => u.id === id);
  }

  isIdentifierBanned(identifier: string): BannedIdentifierRecord | undefined {
    const normalized = identifier.trim().toLowerCase();
    return this.state.bannedIdentifiers.find(
      (b) => b.identifier.toLowerCase() === normalized,
    );
  }

  getRiderComplianceStatus(riderId: string, nowMs = Date.now()): RiderComplianceSummary {
    const user = this.findUserById(riderId);
    const rider = this.state.riders.find((r) => r.userId === riderId);
    const docs = this.state.riderDocuments.filter(
      (d) => d.riderId === riderId && d.status !== 'rejected',
    );
    const submittedSet = new Set(docs.map((d) => d.docType));
    const submittedDocTypes = REQUIRED_RIDER_DOC_TYPES.filter((dt) => submittedSet.has(dt));
    const missingDocTypes = REQUIRED_RIDER_DOC_TYPES.filter((dt) => !submittedSet.has(dt));
    const allRequirementsMet = missingDocTypes.length === 0;

    const createdMs = user ? new Date(user.createdAt).getTime() : nowMs;
    const deadlineIso =
      rider?.complianceDeadlineAt ??
      new Date(createdMs + RIDER_COMPLIANCE_WINDOW_MS).toISOString();
    const deadlineMs = new Date(deadlineIso).getTime();
    const remainingMs = Math.max(0, deadlineMs - nowMs);
    const isExpired =
      rider?.verificationStatus !== 'approved' &&
      !allRequirementsMet &&
      nowMs >= deadlineMs;

    return {
      requiredDocTypes: [...REQUIRED_RIDER_DOC_TYPES],
      submittedDocTypes,
      missingDocTypes,
      allRequirementsMet,
      complianceDeadlineAt: deadlineIso,
      remainingMs,
      isExpired,
    };
  }

  banAndDeleteRider(
    riderId: string,
    reason: string,
    actor: { id: string; name: string; role: UserRole },
  ): boolean {
    const user = this.findUserById(riderId);
    if (!user || user.role !== 'rider') return false;
    const nowIso = new Date().toISOString();

    for (const idf of [user.email.toLowerCase(), user.phone.toLowerCase()]) {
      if (!this.isIdentifierBanned(idf)) {
        this.state.bannedIdentifiers.unshift({
          identifier: idf,
          reason,
          bannedAt: nowIso,
          riderName: user.fullName,
        });
      }
    }

    this.state.users = this.state.users.filter((u) => u.id !== riderId);
    this.state.riders = this.state.riders.filter((r) => r.userId !== riderId);
    this.state.vehicles = this.state.vehicles.filter((v) => v.riderId !== riderId);
    this.state.riderDocuments = this.state.riderDocuments.filter((d) => d.riderId !== riderId);
    this.state.notifications = this.state.notifications.filter((n) => n.userId !== riderId);

    this.addAuditLog({
      actorId: actor.id,
      actorName: actor.name,
      actorRole: actor.role,
      action: 'RIDER_AUTO_DELETED_EXPIRED',
      targetType: 'rider',
      targetId: riderId,
      details: `${user.fullName} (${user.email}) — ${reason}`,
    });
    this.save();
    return true;
  }

  purgeExpiredUnverifiedRiders(nowMs = Date.now()): string[] {
    const expiredIds: string[] = [];
    for (const rider of [...this.state.riders]) {
      if (rider.verificationStatus === 'approved') continue;
      const compliance = this.getRiderComplianceStatus(rider.userId, nowMs);
      if (compliance.isExpired) {
        const deleted = this.banAndDeleteRider(
          rider.userId,
          'Automatically banned and deleted after failing to submit required rider compliance documents within 4 days.',
          { id: 'system', name: 'Compliance Enforcer', role: 'admin' },
        );
        if (deleted) expiredIds.push(rider.userId);
      }
    }
    return expiredIds;
  }

  /**
   * True great-circle GPS distance in kilometers with ZERO artificial minimum floor.
   * Used strictly for real-user motion detection (stationary < 3 meters = 0 km/h).
   */
  private rawGpsDistanceKm(
    a: { lat: number; lng: number },
    b: { lat: number; lng: number },
  ): number {
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const R = 6371;
    const dLat = toRad(b.lat - a.lat);
    const dLng = toRad(b.lng - a.lng);
    const lat1 = toRad(a.lat);
    const lat2 = toRad(b.lat);
    const sinDLat = Math.sin(dLat / 2);
    const sinDLng = Math.sin(dLng / 2);
    const h =
      sinDLat * sinDLat + Math.cos(lat1) * Math.cos(lat2) * sinDLng * sinDLng;
    const c = 2 * Math.atan2(Math.sqrt(h), Math.sqrt(Math.max(0, 1 - h)));
    return R * c;
  }

  /**
   * Records a real GPS/location report from an authenticated rider.
   * Computes true movement distance, speed, and heading strictly from actual coordinates:
   * if the rider did NOT physically move (< 3 meters), speed stays 0 km/h and position does not drift.
   */
  recordRealRiderLocation(
    userId: string,
    lat: number,
    lng: number,
    mapX?: number,
    mapY?: number,
  ): RiderProfile['currentLocation'] | null {
    const rider = this.state.riders.find((r) => r.userId === userId);
    if (!rider) return null;

    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    const prev = rider.currentLocation;
    const prevMs = Date.parse(prev.updatedAt) || 0;
    const elapsedSec = prevMs > 0 ? Math.max(1, (nowMs - prevMs) / 1000) : 0;

    const movedKm = this.rawGpsDistanceKm(
      { lat: prev.lat, lng: prev.lng },
      { lat, lng },
    );

    const movedEnough = movedKm >= 0.003; // >= 3 meters real movement
    const headingDeg = movedEnough
      ? Number(
          computeLatLngHeadingDegrees(
            { lat: prev.lat, lng: prev.lng },
            { lat, lng },
            prev.headingDeg ?? 0,
          ).toFixed(1),
        )
      : (prev.headingDeg ?? 0);

    const speedKmh =
      movedEnough && elapsedSec > 0 && elapsedSec <= 300
        ? Math.min(110, Math.max(1, Math.round((movedKm / elapsedSec) * 3600)))
        : 0;

    const proj = projectTagoloanLatLngToPercent(lat, lng);
    const nextMapX =
      typeof mapX === 'number' && Number.isFinite(mapX)
        ? Math.max(5, Math.min(95, mapX))
        : proj.mapX;
    const nextMapY =
      typeof mapY === 'number' && Number.isFinite(mapY)
        ? Math.max(5, Math.min(95, mapY))
        : proj.mapY;

    rider.currentLocation = {
      lat: Number(lat.toFixed(6)),
      lng: Number(lng.toFixed(6)),
      mapX: nextMapX,
      mapY: nextMapY,
      headingDeg,
      speedKmh,
      updatedAt: nowIso,
    };
    rider.locationSource = 'gps';

    // Update real progress & real GPS trail on any active booking for this rider
    const activeBooking = this.state.bookings.find(
      (b) =>
        b.riderId === rider.userId &&
        ['assigned', 'arriving', 'arrived', 'started'].includes(b.status),
    );
    if (activeBooking) {
      activeBooking.liveHeadingDeg = headingDeg;
      activeBooking.liveSpeedKmh = speedKmh;
      const totalKm = Math.max(
        0.05,
        this.rawGpsDistanceKm(activeBooking.pickup, activeBooking.destination),
      );
      const remainingKm =
        activeBooking.status === 'started'
          ? this.rawGpsDistanceKm(
              { lat: rider.currentLocation.lat, lng: rider.currentLocation.lng },
              activeBooking.destination,
            )
          : this.rawGpsDistanceKm(
              { lat: rider.currentLocation.lat, lng: rider.currentLocation.lng },
              activeBooking.pickup,
            );
      activeBooking.liveProgress = Number(
        Math.max(0, Math.min(1, 1 - remainingKm / totalKm)).toFixed(3),
      );

      const trail = this.liveTrails.get(activeBooking.id) ?? [];
      const lastPoint = trail[trail.length - 1];
      if (
        !lastPoint ||
        this.rawGpsDistanceKm(lastPoint, {
          lat: rider.currentLocation.lat,
          lng: rider.currentLocation.lng,
        }) >= 0.003
      ) {
        trail.push({
          lat: rider.currentLocation.lat,
          lng: rider.currentLocation.lng,
          mapX: nextMapX,
          mapY: nextMapY,
        });
        if (trail.length > 64) trail.shift();
        this.liveTrails.set(activeBooking.id, trail);
      }
    }

    this.save();
    return rider.currentLocation;
  }

  /**
   * Produces a server-authoritative live fleet & transaction snapshot strictly from real reported GPS positions.
   * NEVER fabricates coordinates, NEVER interpolates fake movement, and automatically zeroes speed when stationary.
   */
  tickLiveFleet(): LiveFleetSnapshot {
    const nowMs = Date.now();
    const nowIso = new Date(nowMs).toISOString();
    const STATIONARY_TIMEOUT_MS = 12 * 1000;
    const activeStatuses = new Set(['searching', 'assigned', 'arriving', 'arrived', 'started']);
    const activeBookings = this.state.bookings.filter((b) => activeStatuses.has(b.status));

    // Decay speed to 0 km/h whenever a rider hasn't reported movement recently (stationary = zero motion on map)
    for (const rider of this.state.riders) {
      const updatedMs = Date.parse(rider.currentLocation.updatedAt) || 0;
      if (nowMs - updatedMs > STATIONARY_TIMEOUT_MS && (rider.currentLocation.speedKmh ?? 0) !== 0) {
        rider.currentLocation = {
          ...rider.currentLocation,
          speedKmh: 0,
        };
      }
    }

    for (const b of activeBookings) {
      const rider = b.riderId ? this.state.riders.find((r) => r.userId === b.riderId) : undefined;
      if (!rider) continue;
      const updatedMs = Date.parse(rider.currentLocation.updatedAt) || 0;
      const isStationary =
        b.status === 'arrived' || nowMs - updatedMs > STATIONARY_TIMEOUT_MS;
      b.liveSpeedKmh = isStationary ? 0 : (rider.currentLocation.speedKmh ?? 0);
      b.liveHeadingDeg = rider.currentLocation.headingDeg ?? b.liveHeadingDeg ?? 0;

      // Compute real progress strictly from current rider coordinates (no synthetic increment)
      const totalKm = Math.max(0.05, this.rawGpsDistanceKm(b.pickup, b.destination));
      const target = b.status === 'started' ? b.destination : b.pickup;
      const remainingKm = this.rawGpsDistanceKm(
        { lat: rider.currentLocation.lat, lng: rider.currentLocation.lng },
        target,
      );
      b.liveProgress = Number(
        Math.max(0, Math.min(1, 1 - remainingKm / totalKm)).toFixed(3),
      );
    }

    // Prune trails for finished bookings
    const activeIds = new Set(activeBookings.map((b) => b.id));
    for (const id of [...this.liveTrails.keys()]) {
      if (!activeIds.has(id)) this.liveTrails.delete(id);
    }

    return this.getLiveFleetSnapshot(nowIso);
  }

  getLiveFleetSnapshot(nowIso = new Date().toISOString()): LiveFleetSnapshot {
    const activeStatuses = new Set(['searching', 'assigned', 'arriving', 'arrived', 'started']);
    const activeBookings = this.state.bookings.filter((b) => activeStatuses.has(b.status));
    const activeByRider = new Map<string, Booking>();
    for (const b of activeBookings) {
      if (b.riderId) activeByRider.set(b.riderId, b);
    }

    const nowMs = Date.parse(nowIso) || Date.now();
    const STALE_THRESHOLD_MS = 15 * 60 * 1000; // 15 minutes

    const riders = this.state.riders.map((r) => {
      const user = this.findUserById(r.userId);
      const veh = this.state.vehicles.find((v) => v.riderId === r.userId);
      const cat = veh
        ? this.state.rideCategories.find((c) => c.id === veh.categoryId)
        : undefined;
      const activeBooking = activeByRider.get(r.userId);
      const updatedMs = Date.parse(r.currentLocation.updatedAt) || 0;
      const isStale = nowMs - updatedMs > STALE_THRESHOLD_MS;
      const effectiveSource: 'gps' | 'manual' | 'stale' | 'demo' =
        r.locationSource === 'demo'
          ? 'demo'
          : isStale
            ? 'stale'
            : (r.locationSource ?? 'manual');
      return {
        riderId: r.userId,
        fullName: user?.fullName ?? r.userId,
        isOnline: r.isOnline,
        verificationStatus: r.verificationStatus,
        vehicleSlug: cat?.slug ?? 'car',
        vehicleModel: veh?.makeModel ?? 'Unassigned',
        plateNumber: veh?.plateNumber ?? 'N/A',
        activeBookingId: activeBooking?.id ?? null,
        inTransaction: Boolean(activeBooking),
        currentLocation: r.currentLocation,
        locationSource: effectiveSource,
        locationStale: isStale,
        reportedBarangay: r.reportedBarangay ?? '',
        reportedLandmark: r.reportedLandmark ?? '',
        assignedTerminalId: r.assignedTerminalId ?? null,
        officialLogoApproved: Boolean(r.officialLogoApproved && r.verificationStatus === 'approved'),
        lastDispatchPin: r.lastDispatchPin ?? null,
        lastDropoffPin: r.lastDropoffPin ?? null,
      };
    });

    const activeTransactions: LiveTransactionSnapshot[] = activeBookings.map((b) => {
      const passenger = this.findUserById(b.passengerId);
      const riderUser = b.riderId ? this.findUserById(b.riderId) : undefined;
      const riderProfile = b.riderId
        ? this.state.riders.find((r) => r.userId === b.riderId)
        : undefined;
      const veh = b.riderId
        ? this.state.vehicles.find((v) => v.riderId === b.riderId)
        : undefined;
      const cat = this.state.rideCategories.find((c) => c.id === b.categoryId);

      const curLat = riderProfile?.currentLocation.lat ?? b.pickup.lat;
      const curLng = riderProfile?.currentLocation.lng ?? b.pickup.lng;
      const curMapX = riderProfile?.currentLocation.mapX ?? b.pickup.mapX;
      const curMapY = riderProfile?.currentLocation.mapY ?? b.pickup.mapY;

      return {
        bookingId: b.id,
        status: b.status,
        passengerId: b.passengerId,
        passengerName: passenger?.fullName ?? b.passengerId,
        passengerPhone: passenger?.phone ?? '',
        riderId: b.riderId,
        riderName: riderUser?.fullName ?? null,
        vehicleSlug: cat?.slug ?? 'car',
        vehicleModel: veh?.makeModel ?? (cat?.name ?? 'Tagoloan Ride'),
        plateNumber: veh?.plateNumber ?? 'Assigning...',
        pickup: b.pickup,
        destination: b.destination,
        currentLat: curLat,
        currentLng: curLng,
        currentMapX: curMapX,
        currentMapY: curMapY,
        headingDeg: b.liveHeadingDeg ?? riderProfile?.currentLocation.headingDeg ?? 0,
        speedKmh: b.liveSpeedKmh ?? riderProfile?.currentLocation.speedKmh ?? 0,
        progress: b.liveProgress ?? 0,
        finalFare: b.finalFare,
        paymentMethod: b.paymentMethod,
        paymentStatus: b.paymentStatus,
        trail: this.liveTrails.get(b.id) ?? [],
      };
    });

    return {
      serverTime: nowIso,
      riders,
      activeTransactions,
    };
  }

  createId(prefix: string): string {
    return `${prefix}_${crypto.randomBytes(6).toString('hex')}`;
  }

  addNotification(input: Omit<NotificationRecord, 'id' | 'read' | 'createdAt'>): NotificationRecord {
    const notif: NotificationRecord = {
      id: this.createId('ntf'),
      read: false,
      createdAt: new Date().toISOString(),
      ...input,
    };
    this.state.notifications.unshift(notif);
    this.save();
    return notif;
  }

  addAuditLog(input: {
    actorId: string;
    actorName: string;
    actorRole: UserRole;
    action: string;
    targetType: string;
    targetId: string;
    details: string;
  }): AuditLog {
    const entry: AuditLog = {
      id: this.createId('aud'),
      createdAt: new Date().toISOString(),
      ...input,
    };
    this.state.auditLogs.unshift(entry);
    this.save();
    return entry;
  }

  enrichBooking(booking: Booking): EnrichedBooking {
    const passengerUser = this.findUserById(booking.passengerId);
    const passengerProfile = this.state.passengers.find((p) => p.userId === booking.passengerId);
    const category = this.state.rideCategories.find((c) => c.id === booking.categoryId);

    let riderInfo: EnrichedBooking['rider'] = null;
    if (booking.riderId) {
      const riderUser = this.findUserById(booking.riderId);
      const riderProfile = this.state.riders.find((r) => r.userId === booking.riderId);
      const vehicle = this.state.vehicles.find((v) => v.riderId === booking.riderId);
      if (riderUser && riderProfile) {
        riderInfo = {
          id: riderUser.id,
          fullName: riderUser.fullName,
          phone: riderUser.phone,
          avatarUrl: riderUser.avatarUrl,
          rating: riderProfile.rating,
          smoothRideScore: riderProfile.smoothRideScore,
          currentLocation: riderProfile.currentLocation,
          vehicle,
        };
      }
    }

    return {
      ...booking,
      passenger: passengerUser
        ? {
            id: passengerUser.id,
            fullName: passengerUser.fullName,
            phone: passengerUser.phone,
            avatarUrl: passengerUser.avatarUrl,
            rating: passengerProfile?.rating ?? 5.0,
          }
        : undefined,
      rider: riderInfo,
      category,
    };
  }
}

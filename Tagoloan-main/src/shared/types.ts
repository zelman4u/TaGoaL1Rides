export type UserRole = 'passenger' | 'rider' | 'admin';

export type AccountStatus = 'active' | 'suspended' | 'pending_otp' | 'pending_approval' | 'banned';

export type RiderVerificationStatus =
  | 'pending'
  | 'approved'
  | 'rejected'
  | 'needs_documents'
  | 'suspended';

export type BookingStatus =
  | 'searching'
  | 'assigned'
  | 'arriving'
  | 'arrived'
  | 'started'
  | 'completed'
  | 'cancelled';

export type PaymentMethod = 'cash' | 'ewallet' | 'gateway';

export type PaymentStatus =
  | 'unpaid'
  | 'pending_gateway'
  | 'pending_verification'
  | 'paid'
  | 'rejected'
  | 'cancelled'
  | 'refunded'
  | 'failed';

export interface GeoPoint {
  name: string;
  district: string;
  address: string;
  lat: number;
  lng: number;
  // Normalized 0..100 coordinates on the Tagoloan, Misamis Oriental map bounds
  mapX: number;
  mapY: number;
}

export interface SavedLocation extends GeoPoint {
  id: string;
  label: 'Home' | 'Work' | 'Favorite';
}

export interface User {
  id: string;
  role: UserRole;
  fullName: string;
  email: string;
  phone: string;
  passwordHash: string;
  avatarUrl: string;
  status: AccountStatus;
  verified: boolean;
  emailVerified?: boolean;
  twoFactorEnabled?: boolean;
  permissions: string[];
  createdAt: string;
  updatedAt: string;
}

export interface PublicUser {
  id: string;
  role: UserRole;
  fullName: string;
  email: string;
  phone: string;
  avatarUrl: string;
  status: AccountStatus;
  verified: boolean;
  emailVerified: boolean;
  twoFactorEnabled: boolean;
  permissions: string[];
  createdAt: string;
}

export interface PassengerProfile {
  userId: string;
  walletBalance: number;
  savedLocations: SavedLocation[];
  totalTrips: number;
  rating: number;
  validIdNumber?: string;
  validIdImageUrl?: string;
  validIdStatus?: 'none' | 'submitted' | 'verified';
}

export interface RiderDocument {
  id: string;
  riderId: string;
  docType:
    | 'profile_photo'
    | 'drivers_license'
    | 'government_id'
    | 'vehicle_registration'
    | 'vehicle_photo'
    | 'franchise_permit';
  documentNumber: string;
  fileUrl: string;
  status: 'pending' | 'approved' | 'rejected';
  notes?: string;
  uploadedAt: string;
}

export interface Vehicle {
  id: string;
  riderId: string;
  categoryId: string;
  makeModel: string;
  plateNumber: string;
  color: string;
  year: number;
  imageUrl: string;
  seats: number;
}

export interface RiderVerificationHistoryEntry {
  status: RiderVerificationStatus;
  notes?: string;
  actorId: string;
  actorName: string;
  timestamp: string;
}

export type LocationSource = 'gps' | 'manual' | 'stale' | 'demo';

export interface SecurityLocationPin {
  lat: number;
  lng: number;
  mapX: number;
  mapY: number;
  bookingId?: string | null;
  passengerId?: string | null;
  passengerName?: string;
  address?: string;
  pinnedAt: string;
}

export interface RiderProfile {
  userId: string;
  verificationStatus: RiderVerificationStatus;
  verificationNotes?: string;
  isOnline: boolean;
  currentLocation: {
    lat: number;
    lng: number;
    mapX: number;
    mapY: number;
    headingDeg?: number;
    speedKmh?: number;
    updatedAt: string;
  };
  lastDispatchPin?: SecurityLocationPin | null;
  lastDropoffPin?: SecurityLocationPin | null;
  assignedTerminalId?: string | null;
  reportedBarangay?: string;
  reportedLandmark?: string;
  locationSource?: LocationSource;
  officialLogoApproved?: boolean;
  officialLogoUrl?: string | null;
  verificationHistory?: RiderVerificationHistoryEntry[];
  rating: number;
  smoothRideScore: number;
  completedTrips: number;
  licenseNumber: string;
  govIdNumber: string;
  vehicleId: string;
  complianceDeadlineAt?: string;
  requirementsSubmittedAt?: string;
  availabilityRulesAcceptedAt?: string | null;
  cooldownUntil?: string | null;
  lastCompletedServiceAt?: string | null;
}

export interface RiderComplianceSummary {
  requiredDocTypes: RiderDocument['docType'][];
  submittedDocTypes: RiderDocument['docType'][];
  missingDocTypes: RiderDocument['docType'][];
  allRequirementsMet: boolean;
  complianceDeadlineAt: string;
  remainingMs: number;
  isExpired: boolean;
}

export interface BannedIdentifierRecord {
  identifier: string;
  reason: string;
  bannedAt: string;
  riderName?: string;
}

export interface RideCategory {
  id: string;
  name: string;
  slug: 'motorcycle' | 'car' | 'tricycle' | 'premium';
  description: string;
  baseFareMultiplier: number;
  perKmMultiplier: number;
  maxPassengers: number;
  active: boolean;
  etaOffsetMin: number;
  defaultImageUrl: string;
}

export interface FareRule {
  id: string;
  baseFare: number;
  perKmRate: number;
  perMinuteRate: number;
  minimumFare: number;
  waitingChargePerMin: number;
  cancellationFee: number;
  freeCancelWindowSec: number;
  platformCommissionPct: number;
  currency: string;
  updatedAt: string;
}

export interface FareBreakdown {
  baseFare: number;
  distanceFare: number;
  timeFare: number;
  waitingFare: number;
  subtotal: number;
  minimumApplied: boolean;
  totalFare: number;
  platformCommission: number;
  riderNetEarnings: number;
}

export interface Booking {
  id: string;
  passengerId: string;
  riderId: string | null;
  preferredRiderId?: string | null;
  categoryId: string;
  rideMode: 'single' | 'group';
  passengerCount: number;
  scheduledFor: string;
  pickup: GeoPoint;
  destination: GeoPoint;
  distanceKm: number;
  estimatedMinutes: number;
  waitingMinutes: number;
  fareBreakdown: FareBreakdown;
  finalFare: number;
  status: BookingStatus;
  paymentMethod: PaymentMethod;
  paymentStatus: PaymentStatus;
  cancellationReason?: string;
  cancellationFeeCharged?: number;
  cancelledBy?: UserRole;
  rejectedByRiderIds: string[];
  passengerRating?: {
    stars: number;
    comment: string;
    createdAt: string;
  };
  timeline: Array<{
    status: BookingStatus;
    timestamp: string;
    note?: string;
  }>;
  liveProgress?: number;
  liveHeadingDeg?: number;
  liveSpeedKmh?: number;
  dispatchPin?: SecurityLocationPin | null;
  dropoffPin?: SecurityLocationPin | null;
  createdAt: string;
  updatedAt: string;
}

export interface LiveTransactionSnapshot {
  bookingId: string;
  status: BookingStatus;
  passengerId: string;
  passengerName: string;
  passengerPhone: string;
  riderId: string | null;
  riderName: string | null;
  vehicleSlug: string;
  vehicleModel: string;
  plateNumber: string;
  pickup: GeoPoint;
  destination: GeoPoint;
  currentLat: number;
  currentLng: number;
  currentMapX: number;
  currentMapY: number;
  headingDeg: number;
  speedKmh: number;
  progress: number;
  finalFare: number;
  paymentMethod: PaymentMethod;
  paymentStatus: PaymentStatus;
  trail: Array<{ lat: number; lng: number; mapX: number; mapY: number }>;
}

export interface LiveFleetSnapshot {
  serverTime: string;
  riders: Array<{
    riderId: string;
    fullName: string;
    isOnline: boolean;
    verificationStatus: RiderVerificationStatus;
    vehicleSlug: string;
    vehicleModel: string;
    plateNumber: string;
    activeBookingId: string | null;
    inTransaction: boolean;
    currentLocation: RiderProfile['currentLocation'];
    locationSource?: LocationSource;
    locationStale?: boolean;
    reportedBarangay?: string;
    reportedLandmark?: string;
    assignedTerminalId?: string | null;
    officialLogoApproved?: boolean;
    lastDispatchPin?: SecurityLocationPin | null;
    lastDropoffPin?: SecurityLocationPin | null;
  }>;
  activeTransactions: LiveTransactionSnapshot[];
}

export interface EnrichedBooking extends Booking {
  passenger?: {
    id: string;
    fullName: string;
    phone: string;
    avatarUrl: string;
    rating: number;
  };
  rider?: {
    id: string;
    fullName: string;
    phone: string;
    avatarUrl: string;
    rating: number;
    smoothRideScore: number;
    currentLocation: RiderProfile['currentLocation'];
    vehicle?: Vehicle;
  } | null;
  category?: RideCategory;
}

export interface PaymentRecord {
  id: string;
  bookingId: string | null;
  userId: string;
  type: 'trip_payment' | 'wallet_topup' | 'refund';
  method: PaymentMethod;
  amount: number;
  status: PaymentStatus;
  gatewaySessionId?: string;
  gatewayReference?: string;
  gcashReferenceNumber?: string;
  gcashSenderName?: string;
  gcashSenderNumber?: string;
  checkoutUrl?: string;
  failureCode?: string;
  proofImageUrl?: string;
  proofImageHash?: string;
  verificationMethod?: 'paymongo_gcash' | 'auto_vision' | 'auto_ocr' | 'admin_manual';
  verificationSummary?: string;
  verifiedAmount?: number;
  verifiedBy?: string;
  rejectionReason?: string;
  receiptNumber: string;
  createdAt: string;
  confirmedAt?: string;
}

export interface TransactionRecord {
  id: string;
  paymentId: string;
  bookingId: string | null;
  userId: string;
  riderId: string | null;
  direction: 'debit' | 'credit';
  category: 'fare' | 'commission' | 'rider_payout' | 'topup' | 'refund' | 'cancellation_fee';
  amount: number;
  description: string;
  createdAt: string;
}

export interface NotificationRecord {
  id: string;
  userId: string;
  title: string;
  message: string;
  kind: 'booking' | 'payment' | 'verification' | 'safety' | 'system';
  read: boolean;
  relatedBookingId?: string;
  createdAt: string;
}

export interface SupportTicket {
  id: string;
  userId: string;
  userRole: UserRole;
  bookingId?: string;
  category: 'sos' | 'report_rider' | 'report_passenger' | 'lost_item' | 'payment_issue' | 'general';
  subject: string;
  description: string;
  status: 'open' | 'investigating' | 'resolved';
  resolutionNotes?: string;
  createdAt: string;
  updatedAt: string;
}

export interface AuditLog {
  id: string;
  actorId: string;
  actorName: string;
  actorRole: UserRole;
  action: string;
  targetType: string;
  targetId: string;
  details: string;
  createdAt: string;
}

export interface GcashMerchantConfig {
  accountName: string;
  mobileNumber: string;
  qrImageUrl: string;
  instructions: string;
}

export interface SystemSettings {
  platformName: string;
  operatingAreas: string[];
  supportEmail: string;
  supportPhone: string;
  emergencyHotline: string;
  notificationsEnabled: boolean;
  autoAssignEnabled: boolean;
  gcashMerchant?: GcashMerchantConfig;
  updatedAt: string;
}

export interface NearbyDriverOption {
  riderId: string;
  fullName: string;
  avatarUrl: string;
  rating: number;
  smoothRideScore: number;
  completedTrips: number;
  vehicle: Vehicle;
  category: RideCategory;
  etaMinutes: number;
  distanceToPickupKm: number;
  estimatedFare: number;
  fareBreakdown: FareBreakdown;
  currentLocation: RiderProfile['currentLocation'];
  recommendedNearest?: boolean;
  categoryMatched?: boolean;
}

// ==================== GAMIFIED REWARDS, TIERS, ACHIEVEMENTS & LEADERBOARDS ====================

export type MembershipTierSlug = 'bronze' | 'silver' | 'gold' | 'platinum';

export interface MembershipTier {
  id: string;
  role: 'passenger' | 'rider';
  slug: MembershipTierSlug;
  name: string;
  description: string;
  minPoints: number;
  minRides: number;
  minRating: number;
  pointsMultiplier: number;
  benefits: string[];
  active: boolean;
}

export interface GamificationConfig {
  passengerPointsPerRide: number;
  riderPointsPerRide: number;
  streakBonusPoints: number;
  streakTargetDays: number;
  referralBonusPoints: number;
  birthdayBonusPoints: number;
  fiveStarRatingBonus: number;
  monthlyAwardBonusPoints: number;
  riderScoreWeightRides: number;
  riderScoreWeightRating: number;
  riderScoreWeightReliability: number;
  riderScoreWeightSafety: number;
  promoCampaignName: string;
  promoCampaignMultiplier: number;
  promoCampaignActive: boolean;
  updatedAt: string;
}

export interface UserRewardAccount {
  userId: string;
  role: 'passenger' | 'rider';
  currentTierId: string;
  currentTierSlug: MembershipTierSlug;
  availablePoints: number;
  lifetimePoints: number;
  redeemedPoints: number;
  currentStreak: number;
  longestStreak: number;
  lastRideDate?: string;
  referralCode: string;
  referredByUserId?: string;
  referralRewarded: boolean;
  monthlyScore: number;
  updatedAt: string;
}

export interface RewardTransaction {
  id: string;
  userId: string;
  bookingId?: string;
  txType:
    | 'ride_earned'
    | 'streak_bonus'
    | 'referral_bonus'
    | 'tier_milestone'
    | 'challenge_bonus'
    | 'achievement_bonus'
    | 'promo_bonus'
    | 'monthly_award'
    | 'voucher_redemption'
    | 'admin_adjustment';
  pointsDelta: number;
  description: string;
  suspicious: boolean;
  reviewed: boolean;
  reviewNotes?: string;
  idempotencyKey?: string;
  createdAt: string;
}

export interface AchievementDefinition {
  id: string;
  role: 'passenger' | 'rider';
  slug: string;
  name: string;
  description: string;
  iconKey: string;
  bonusPoints: number;
  limitedTime: boolean;
  active: boolean;
}

export interface UserAchievementRecord {
  id: string;
  userId: string;
  achievementId: string;
  slug: string;
  name: string;
  description: string;
  iconKey: string;
  periodKey: string;
  limitedTime: boolean;
  unlockedAt: string;
}

export interface RewardVoucher {
  id: string;
  role: 'passenger' | 'rider';
  title: string;
  description: string;
  pointsCost: number;
  discountPhp: number;
  minTierSlug: MembershipTierSlug;
  expiresAt: string;
  active: boolean;
  stock: number;
  campaignTag?: string;
}

export interface VoucherRedemption {
  id: string;
  voucherId: string;
  voucherTitle: string;
  discountPhp: number;
  userId: string;
  code: string;
  status: 'available' | 'used' | 'expired';
  bookingId?: string;
  redeemedAt: string;
  expiresAt: string;
}

export interface GamificationChallenge {
  id: string;
  role: 'passenger' | 'rider';
  cadence: 'daily' | 'weekly' | 'monthly';
  title: string;
  description: string;
  metric: 'completed_rides' | 'five_star_trips' | 'streak_days' | 'online_reliability';
  targetCount: number;
  bonusPoints: number;
  active: boolean;
  endsAt: string;
}

export interface ChallengeProgressRecord {
  id: string;
  challengeId: string;
  userId: string;
  periodKey: string;
  currentCount: number;
  completed: boolean;
  rewarded: boolean;
  updatedAt: string;
}

export interface LeaderboardEntry {
  monthKey: string;
  role: 'passenger' | 'rider';
  category: string;
  userId: string;
  fullName: string;
  avatarUrl: string;
  tierSlug: MembershipTierSlug;
  rank: number;
  score: number;
  metricValue: number;
  metricLabel: string;
  verifiedRides: number;
  rating: number;
}

export interface MonthlyAwardRecord {
  id: string;
  monthKey: string;
  awardType: 'rider_of_the_month' | 'passenger_of_the_month';
  userId: string;
  fullName: string;
  avatarUrl: string;
  tierSlug: MembershipTierSlug;
  score: number;
  bonusPoints: number;
  summary: string;
  announcedAt: string;
}

// ==================== PA-SUGO (BUY & DELIVER) TYPES ====================

export type PasugoStatus =
  | 'pending_request'
  | 'searching_for_rider'
  | 'rider_assigned'
  | 'rider_heading_to_store'
  | 'arrived_at_store'
  | 'purchasing_items'
  | 'waiting_for_customer_approval'
  | 'purchase_completed'
  | 'heading_to_delivery'
  | 'arrived_at_customer'
  | 'delivered'
  | 'completed'
  | 'cancelled'
  | 'failed_purchase'
  | 'unable_to_complete'
  | 'refunded';

export interface PasugoStore {
  id: string;
  name: string;
  category: string;
  barangay: string;
  address: string;
  lat: number;
  lng: number;
  mapX: number;
  mapY: number;
  openHours: string;
  active: boolean;
}

export interface PasugoConfig {
  serviceFee: number;
  baseDeliveryFee: number;
  perKmDeliveryRate: number;
  groupHandlingFee: number;
  maxPurchaseLimit: number;
  riderCommissionPct: number;
  permittedCategories: string[];
  prohibitedKeywords: string[];
  updatedAt: string;
}

export interface PasugoItem {
  id: string;
  name: string;
  quantity: number;
  variantSize: string;
  estimatedPrice: number;
  actualPrice?: number;
  instructions: string;
  status: 'pending' | 'purchased' | 'unavailable' | 'substituted';
}

export interface PasugoSubstitution {
  id: string;
  itemId: string;
  originalItemName: string;
  proposedName: string;
  proposedPrice: number;
  notes: string;
  status: 'pending' | 'approved' | 'rejected';
  createdAt: string;
  respondedAt?: string;
}

export interface PasugoReceipt {
  id: string;
  requestId: string;
  riderId: string;
  storeName: string;
  receiptImageUrl: string;
  actualPurchaseAmount: number;
  itemBreakdown: Array<{ name: string; quantity: number; actualPrice: number }>;
  verifiedByAdmin: boolean;
  discrepancyFlagged: boolean;
  adminNotes?: string;
  uploadedAt: string;
}

export interface PasugoMessage {
  id: string;
  requestId: string;
  senderId: string;
  senderName: string;
  senderRole: UserRole;
  message: string;
  messageType: 'text' | 'substitution' | 'receipt' | 'system';
  createdAt: string;
}

export interface PasugoStatusEntry {
  status: PasugoStatus;
  timestamp: string;
  note: string;
  actorId?: string;
}

export interface PasugoRequest {
  id: string;
  customerId: string;
  riderId: string | null;
  serviceMode: 'standard' | 'group';
  category: string;
  storeId?: string;
  storeName: string;
  storeLocation: GeoPoint;
  deliveryLocation: GeoPoint;
  customerContact: string;
  deliveryInstructions: string;
  preferredDeliveryNotes: string;
  scheduledFor: string;
  maxBudget: number;
  allowRiderContact: boolean;
  allowSubstitutions: boolean;
  requireApprovalForSubs: boolean;
  distanceKm: number;
  estimatedItemsCost: number;
  actualItemsCost: number | null;
  serviceFee: number;
  deliveryFee: number;
  additionalFee: number;
  estimatedTotal: number;
  finalTotal: number | null;
  riderNetEarnings: number;
  paymentMethod: PaymentMethod;
  paymentStatus: PaymentStatus;
  status: PasugoStatus;
  cancellationReason?: string;
  declinedByRiderIds: string[];
  items: PasugoItem[];
  substitutions: PasugoSubstitution[];
  receipt: PasugoReceipt | null;
  timeline: PasugoStatusEntry[];
  createdAt: string;
  updatedAt: string;
}

// ==================== IN-APP MESSENGER TYPES (TEXT & PHOTO ONLY) ====================

export type ConversationContextType = 'ride' | 'pasugo' | 'service_request';
export type ConversationStatus = 'active' | 'completed' | 'cancelled' | 'archived' | 'reported';
export type ChatMessageType = 'text' | 'photo' | 'emoji' | 'system';
export type MessageDeliveryState = 'sent' | 'delivered' | 'read';
export type ReactionKey = 'like' | 'heart' | 'laugh' | 'surprised' | 'sad' | 'angry';

export interface MessengerConfig {
  photoSharingEnabled: boolean;
  maxPhotoSizeMb: number;
  allowedMimeTypes: string[];
  retentionDays: number;
  rateLimitPerMinute: number;
  updatedAt: string;
}

export interface ConversationParticipant {
  userId: string;
  role: 'passenger' | 'rider';
  muted: boolean;
  archived: boolean;
  notificationsEnabled: boolean;
  unreadCount: number;
  lastReadAt: string | null;
  joinedAt: string;
}

export interface MessageAttachment {
  id: string;
  conversationId: string;
  fileName: string;
  mimeType: 'image/jpeg' | 'image/png' | 'image/webp';
  sizeBytes: number;
  url: string;
  createdAt: string;
}

export interface MessageReaction {
  userId: string;
  userName: string;
  reactionKey: ReactionKey;
  emoji: string;
  createdAt: string;
}

export interface ChatMessage {
  id: string;
  conversationId: string;
  senderId: string;
  senderName: string;
  senderRole: 'passenger' | 'rider' | 'system';
  messageType: ChatMessageType;
  body: string;
  clientTempId?: string;
  attachment: MessageAttachment | null;
  reactions: MessageReaction[];
  deliveryStatus: MessageDeliveryState;
  deliveredAt: string | null;
  readAt: string | null;
  createdAt: string;
}

export interface ConversationStatusEntry {
  status: ConversationStatus;
  note: string;
  actorId?: string;
  timestamp: string;
}

export interface ChatConversation {
  id: string;
  contextType: ConversationContextType;
  contextId: string;
  passengerId: string;
  riderId: string;
  title: string;
  subtitle: string;
  status: ConversationStatus;
  anonymousMasked?: boolean;
  participants: ConversationParticipant[];
  lastMessagePreview: string;
  lastMessageAt: string | null;
  statusHistory: ConversationStatusEntry[];
  createdAt: string;
  updatedAt: string;
}

export interface MessageReport {
  id: string;
  conversationId: string;
  messageId: string | null;
  reporterId: string;
  reportedUserId: string;
  reason: string;
  details: string;
  status: 'open' | 'investigating' | 'resolved' | 'dismissed';
  resolutionNotes?: string;
  resolvedBy?: string;
  createdAt: string;
  updatedAt: string;
}

// ---------------------------------------------------------------------------
// Tagoloan Rush Community Operations, Terminals, Service Areas & Policy Types
// ---------------------------------------------------------------------------

export type RushServiceType = 'pasakay' | 'pasugo' | 'pabili' | 'pickup';

export type ResearchVerificationStatus =
  | 'VERIFIED'
  | 'PARTIALLY VERIFIED'
  | 'UNVERIFIED'
  | 'FOR ADMIN CONFIRMATION';

export type ServiceAreaStatus =
  | 'pending_confirmation'
  | 'active'
  | 'temporarily_unavailable';

export type FarePolicyStatus = 'pending_configuration' | 'confirmed';

export type TerminalRushAffiliation =
  | 'confirmed'
  | 'unconfirmed'
  | 'not_affiliated';

export interface BarangayRecord {
  id: string;
  name: string;
  lat: number;
  lng: number;
  population2020: number;
  source: string;
  verifiedDate: string;
}

export interface TerminalRecord {
  id: string;
  name: string;
  category: 'habal_habal' | 'public_transport' | 'rush_waiting_area' | 'other';
  address: string;
  barangayId: string;
  barangayName: string;
  landmark: string;
  lat: number | null;
  lng: number | null;
  transportType: string;
  isMotorcycleTerminal: boolean;
  rushAffiliation: TerminalRushAffiliation;
  serviceTypes: RushServiceType[];
  operatingHours: string;
  status: 'active' | 'inactive';
  verificationStatus: ResearchVerificationStatus;
  source: string;
  lastVerifiedDate: string;
  assignedRiderIds: string[];
  notes?: string;
  createdAt: string;
  updatedAt: string;
}

export interface ServiceAreaRecord {
  barangayId: string;
  barangayName: string;
  overallStatus: ServiceAreaStatus;
  services: Record<RushServiceType, ServiceAreaStatus>;
  terminalIds: string[];
  notes: string;
  updatedAt: string;
}

export interface FarePolicyRecord {
  serviceType: RushServiceType;
  label: string;
  status: FarePolicyStatus;
  baseFee: number | null;
  perKmRate: number | null;
  waitingChargePerMin: number | null;
  cancellationFee: number | null;
  commissionPct: number | null;
  paymentMethods: string[];
  notes: string;
  updatedBy?: string;
  updatedAt: string;
}

export interface FarePolicyHistoryEntry {
  id: string;
  serviceType: RushServiceType;
  previousStatus: FarePolicyStatus;
  nextStatus: FarePolicyStatus;
  previousSummary: string;
  nextSummary: string;
  actorId: string;
  actorName: string;
  timestamp: string;
}

export interface AnnouncementRecord {
  id: string;
  title: string;
  body: string;
  audience: 'all' | 'customers' | 'riders';
  pinned: boolean;
  active: boolean;
  createdBy: string;
  createdByName: string;
  createdAt: string;
  updatedAt: string;
}

export interface VerificationSourceRecord {
  id: string;
  subject: string;
  category: 'organization' | 'terminal' | 'barangay' | 'pricing' | 'policy';
  status: ResearchVerificationStatus;
  summary: string;
  sourceRef: string;
  lastCheckedDate: string;
  adminNotes?: string;
  updatedAt: string;
}

export type ServiceRequestStatus =
  | 'open'
  | 'booked'
  | 'in_progress'
  | 'completed'
  | 'cancelled';

export interface AgreedPricingSnapshot {
  serviceType: RushServiceType;
  policyStatus: FarePolicyStatus;
  label: string;
  baseFee: number | null;
  perKmRate: number | null;
  waitingChargePerMin: number | null;
  cancellationFee: number | null;
  notes: string;
  capturedAt: string;
}

export interface ServiceRequestRecord {
  id: string;
  customerId: string;
  serviceType: RushServiceType;
  title: string;
  description: string;
  pickupBarangay: string;
  pickupLocation: string;
  pickupLat?: number | null;
  pickupLng?: number | null;
  destinationBarangay: string;
  destinationLocation: string;
  destinationLat?: number | null;
  destinationLng?: number | null;
  storeName?: string;
  itemInstructions?: string;
  preferredTime?: string;
  contactPreference: 'in_app_chat' | 'phone' | 'both';
  notes?: string;
  photoUrls: string[];
  isAnonymous: boolean;
  status: ServiceRequestStatus;
  selectedRiderId: string | null;
  selectedResponseId: string | null;
  conversationId?: string | null;
  bookedAt: string | null;
  bookedCommentText: string | null;
  agreedPricingSnapshot: AgreedPricingSnapshot;
  cancelReason?: string;
  cancelledBy?: string;
  createdAt: string;
  updatedAt: string;
}

export interface RiderResponseRecord {
  id: string;
  requestId: string;
  riderId: string;
  riderName: string;
  riderAvatarUrl: string;
  officialLogoVerified: boolean;
  officialLogoUrl?: string | null;
  reportedBarangay: string;
  reportedLandmark: string;
  assignedTerminalName?: string | null;
  locationSource: LocationSource;
  locationUpdatedAt: string;
  availabilityStatus: 'available' | 'busy' | 'offline';
  etaNote?: string;
  message?: string;
  status: 'responded' | 'selected' | 'declined' | 'withdrawn';
  conversationId?: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface BookingEventRecord {
  id: string;
  requestId: string;
  actorId: string;
  actorName: string;
  actorRole: UserRole;
  eventType:
    | 'request_created'
    | 'rider_responded'
    | 'chat_initiated'
    | 'booked_confirmed'
    | 'status_updated'
    | 'cancelled'
    | 'completed';
  summary: string;
  metadata?: Record<string, unknown>;
  createdAt: string;
}

// ---------------------------------------------------------------------------
// Interactive First-Time User Onboarding & Role-Specific Tutorial System
// ---------------------------------------------------------------------------

export type OnboardingStatus = 'not_started' | 'in_progress' | 'completed' | 'skipped';
export type OnboardingLanguage = 'en' | 'ceb';

export interface OnboardingStepRecord {
  id: string;
  role: 'passenger' | 'rider';
  order: number;
  category:
    | 'getting_started'
    | 'dashboard'
    | 'services'
    | 'booking'
    | 'messenger'
    | 'location'
    | 'verification'
    | 'earnings'
    | 'safety'
    | 'completion';
  stepTag: string;
  titleEn: string;
  titleCeb: string;
  descriptionEn: string;
  descriptionCeb: string;
  bulletsEn: string[];
  bulletsCeb: string[];
  whereToGo: string;
  targetTabIndex: number;
  iconKey: string;
  accentHex: string;
  imageAsset?: string | null;
  enabled: boolean;
  minVersion: number;
}

export interface OnboardingFaqRecord {
  id: string;
  role: 'all' | 'passenger' | 'rider';
  category: string;
  questionEn: string;
  answerEn: string;
  questionCeb: string;
  answerCeb: string;
  enabled: boolean;
}

export interface OnboardingConfigRecord {
  version: number;
  enabled: boolean;
  passengerSteps: OnboardingStepRecord[];
  riderSteps: OnboardingStepRecord[];
  faqs: OnboardingFaqRecord[];
  safetyBannerEn: string;
  safetyBannerCeb: string;
  updatedBy?: string;
  updatedAt: string;
}

export interface UserOnboardingProgressRecord {
  userId: string;
  role: 'passenger' | 'rider';
  status: OnboardingStatus;
  completedVersion: number;
  currentStep: number;
  completedStepIds: string[];
  guidedTourCompleted: boolean;
  practiceCompleted: boolean;
  language: OnboardingLanguage;
  updatedAt: string;
}

export interface AppReleaseConfig {
  latestVersion: string;
  minSupportedVersion: string;
  buildNumber: number;
  minBuildNumber: number;
  forceUpdate: boolean;
  releaseNotes: string;
  apkFileName: string;
  apkDownloadUrl: string;
  updatedBy?: string;
  updatedAt: string;
}

export type UserFeedbackCategory =
  | 'app_upgrade'
  | 'customer_service'
  | 'bug_report'
  | 'service_feedback'
  | 'safety';

export type UserFeedbackStatus =
  | 'open'
  | 'reviewing'
  | 'planned'
  | 'implemented'
  | 'resolved';

export type UserFeedbackPriority = 'low' | 'normal' | 'high';

export interface UserFeedbackRecord {
  id: string;
  userId: string;
  userName: string;
  userEmail: string;
  userPhone: string;
  userRole: 'passenger' | 'rider';
  category: UserFeedbackCategory;
  rating: number;
  subject: string;
  comment: string;
  desiredFeature?: string;
  priority: UserFeedbackPriority;
  status: UserFeedbackStatus;
  adminReply?: string;
  repliedBy?: string;
  repliedAt?: string;
  appVersion?: string;
  createdAt: string;
  updatedAt: string;
}

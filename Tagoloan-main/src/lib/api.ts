import type {
  AuditLog,
  EnrichedBooking,
  FareRule,
  GeoPoint,
  NearbyDriverOption,
  NotificationRecord,
  PassengerProfile,
  PaymentMethod,
  PaymentRecord,
  PublicUser,
  RideCategory,
  RiderDocument,
  RiderProfile,
  SupportTicket,
  SystemSettings,
  TransactionRecord,
  Vehicle,
} from '../shared/types';

export interface AuthSession {
  token: string;
  user: PublicUser;
  passengerProfile: PassengerProfile | null;
  riderProfile: RiderProfile | null;
  vehicle: Vehicle | null;
  documents: RiderDocument[];
}

export interface BootstrapConfig {
  categories: RideCategory[];
  fareRule: FareRule;
  locations: GeoPoint[];
  settings: SystemSettings;
}

class ApiClient {
  private token: string | null = null;

  setToken(token: string | null) {
    this.token = token;
  }

  getToken(): string | null {
    return this.token;
  }

  async request<T>(path: string, options: RequestInit = {}): Promise<T> {
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      ...(options.headers as Record<string, string> | undefined),
    };
    if (this.token) {
      headers.Authorization = `Bearer ${this.token}`;
    }

    const res = await fetch(path, { ...options, headers });
    const contentType = res.headers.get('content-type') || '';
    if (contentType.includes('text/csv')) {
      const text = await res.text();
      if (!res.ok) throw new Error(text || 'Request failed');
      return text as unknown as T;
    }
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      throw new Error(data.error || `Request failed (${res.status})`);
    }
    return data as T;
  }

  // Auth
  authStatus() {
    return this.request<{ hasAdmin: boolean; envPasscodeConfigured: boolean }>('/api/auth/status');
  }

  bootstrapAdmin(body: {
    fullName: string;
    email: string;
    phone?: string;
    password: string;
    passcode?: string;
  }) {
    return this.request<AuthSession>('/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify(body),
    });
  }

  login(identifier: string, password: string) {
    return this.request<AuthSession>('/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier, password }),
    });
  }

  requestOtp(identifier: string, purpose: 'login' | 'verify' | 'reset') {
    return this.request<{ sent: boolean; message: string; devPreviewCode?: string }>(
      '/api/auth/request-otp',
      {
        method: 'POST',
        body: JSON.stringify({ identifier, purpose }),
      },
    );
  }

  verifyOtp(identifier: string, code: string, purpose: 'login' | 'verify' | 'reset' = 'login') {
    return this.request<AuthSession>('/api/auth/verify-otp', {
      method: 'POST',
      body: JSON.stringify({ identifier, code, purpose }),
    });
  }

  resetPassword(identifier: string, code: string, newPassword: string) {
    return this.request<{ success: boolean; message: string }>('/api/auth/reset-password', {
      method: 'POST',
      body: JSON.stringify({ identifier, code, newPassword }),
    });
  }

  register(body: Record<string, unknown>) {
    return this.request<AuthSession>('/api/auth/register', {
      method: 'POST',
      body: JSON.stringify(body),
    });
  }

  me() {
    return this.request<AuthSession>('/api/auth/me');
  }

  updateProfile(body: Record<string, unknown>) {
    return this.request<AuthSession>('/api/auth/profile', {
      method: 'PATCH',
      body: JSON.stringify(body),
    });
  }

  // Config & Discovery
  getBootstrapConfig() {
    return this.request<BootstrapConfig>('/api/config/bootstrap');
  }

  getNearbyDrivers(params: {
    categoryId?: string;
    pickupLat: number;
    pickupLng: number;
    destLat: number;
    destLng: number;
    rideMode: 'single' | 'group';
  }) {
    const qs = new URLSearchParams({
      categoryId: params.categoryId ?? '',
      pickupLat: String(params.pickupLat),
      pickupLng: String(params.pickupLng),
      destLat: String(params.destLat),
      destLng: String(params.destLng),
      rideMode: params.rideMode,
    });
    return this.request<{ distanceKm: number; options: NearbyDriverOption[] }>(
      `/api/drivers/nearby?${qs.toString()}`,
    );
  }

  // Passenger Bookings & Payments
  estimateFare(body: {
    pickup: GeoPoint;
    destination: GeoPoint;
    categoryId: string;
    rideMode: 'single' | 'group';
  }) {
    return this.request<{
      distanceKm: number;
      estimatedMinutes: number;
      fareBreakdown: EnrichedBooking['fareBreakdown'];
      category: RideCategory;
    }>('/api/bookings/estimate', {
      method: 'POST',
      body: JSON.stringify(body),
    });
  }

  createBooking(body: Record<string, unknown>) {
    return this.request<EnrichedBooking>('/api/bookings', {
      method: 'POST',
      body: JSON.stringify(body),
    });
  }

  getMyBookings() {
    return this.request<{ bookings: EnrichedBooking[] }>('/api/bookings/my');
  }

  cancelBooking(id: string, reason: string) {
    return this.request<EnrichedBooking>(`/api/bookings/${id}/cancel`, {
      method: 'POST',
      body: JSON.stringify({ reason }),
    });
  }

  payBooking(id: string, method: PaymentMethod) {
    return this.request<{
      requiresGatewayConfirmation?: boolean;
      payment?: PaymentRecord;
      booking: EnrichedBooking;
      walletBalance?: number;
    }>(`/api/bookings/${id}/pay`, {
      method: 'POST',
      body: JSON.stringify({ method }),
    });
  }

  topupWallet(amount: number) {
    return this.request<{ requiresGatewayConfirmation: boolean; payment: PaymentRecord }>(
      '/api/wallet/topup',
      {
        method: 'POST',
        body: JSON.stringify({ amount }),
      },
    );
  }

  confirmGatewayPayment(id: string, gatewayReference: string, authorizationCode: string) {
    return this.request<{
      payment: PaymentRecord;
      booking?: EnrichedBooking | null;
      walletBalance?: number;
    }>(`/api/payments/${id}/confirm-gateway`, {
      method: 'POST',
      body: JSON.stringify({ gatewayReference, authorizationCode }),
    });
  }

  getMyPayments() {
    return this.request<{ payments: PaymentRecord[]; transactions: TransactionRecord[] }>(
      '/api/payments/my',
    );
  }

  rateBooking(id: string, stars: number, comment: string) {
    return this.request<EnrichedBooking>(`/api/bookings/${id}/rate`, {
      method: 'POST',
      body: JSON.stringify({ stars, comment }),
    });
  }

  createSupportTicket(body: {
    bookingId?: string;
    category: SupportTicket['category'];
    subject: string;
    description: string;
  }) {
    return this.request<SupportTicket>('/api/support/tickets', {
      method: 'POST',
      body: JSON.stringify(body),
    });
  }

  getMyTickets() {
    return this.request<{ tickets: SupportTicket[] }>('/api/support/tickets/my');
  }

  // Rider
  setRiderAvailability(isOnline: boolean) {
    return this.request<{ isOnline: boolean; riderProfile: RiderProfile }>(
      '/api/rider/availability',
      {
        method: 'POST',
        body: JSON.stringify({ isOnline }),
      },
    );
  }

  updateRiderLocation(loc: { lat: number; lng: number; mapX: number; mapY: number }) {
    return this.request<{ currentLocation: RiderProfile['currentLocation'] }>('/api/rider/location', {
      method: 'POST',
      body: JSON.stringify(loc),
    });
  }

  getRiderRequests() {
    return this.request<{
      verificationBlocked: boolean;
      verificationStatus: RiderProfile['verificationStatus'];
      incomingRequests: EnrichedBooking[];
      myBookings: EnrichedBooking[];
    }>('/api/rider/requests');
  }

  acceptBooking(id: string) {
    return this.request<EnrichedBooking>(`/api/rider/bookings/${id}/accept`, {
      method: 'POST',
    });
  }

  rejectBooking(id: string) {
    return this.request<{ success: boolean }>(`/api/rider/bookings/${id}/reject`, {
      method: 'POST',
    });
  }

  updateTripStatus(
    id: string,
    body: {
      status: string;
      confirmCompletion?: boolean;
      cashCollected?: boolean;
      waitingMinutes?: number;
    },
  ) {
    return this.request<EnrichedBooking>(`/api/rider/bookings/${id}/status`, {
      method: 'POST',
      body: JSON.stringify(body),
    });
  }

  riderCancelBooking(id: string, reason: string) {
    return this.request<EnrichedBooking>(`/api/rider/bookings/${id}/cancel`, {
      method: 'POST',
      body: JSON.stringify({ reason }),
    });
  }

  getRiderEarnings() {
    return this.request<{
      dailyEarnings: number;
      weeklyEarnings: number;
      monthlyEarnings: number;
      totalGross: number;
      totalCommission: number;
      totalNet: number;
      completedTripCount: number;
      payoutRecords: TransactionRecord[];
    }>('/api/rider/earnings');
  }

  submitRiderDocument(docType: RiderDocument['docType'], documentNumber: string) {
    return this.request<{
      verificationStatus: RiderProfile['verificationStatus'];
      documents: RiderDocument[];
    }>('/api/rider/documents', {
      method: 'POST',
      body: JSON.stringify({ docType, documentNumber }),
    });
  }

  // Notifications
  getNotifications() {
    return this.request<{ notifications: NotificationRecord[] }>('/api/notifications');
  }

  markNotificationsRead() {
    return this.request<{ success: boolean }>('/api/notifications/read-all', { method: 'POST' });
  }

  // Admin
  adminOverview() {
    return this.request<{
      kpis: {
        totalPassengers: number;
        totalRiders: number;
        activeRiders: number;
        pendingApplications: number;
        totalBookings: number;
        completedTrips: number;
        cancelledTrips: number;
        totalRevenue: number;
        platformCommission: number;
        pendingPayments: number;
      };
      categoryStats: Array<{ categoryId: string; name: string; trips: number; revenue: number }>;
      riderLocations: Array<{
        riderId: string;
        fullName: string;
        isOnline: boolean;
        verificationStatus: string;
        currentLocation: RiderProfile['currentLocation'];
        vehicleModel: string;
        plateNumber: string;
      }>;
      fareRule: FareRule;
      categories: RideCategory[];
      settings: SystemSettings;
    }>('/api/admin/overview');
  }

  adminUsers() {
    return this.request<{
      users: Array<
        PublicUser & {
          passenger?: PassengerProfile;
          rider?: RiderProfile;
          vehicle?: Vehicle;
        }
      >;
    }>('/api/admin/users');
  }

  adminUpdateUser(id: string, body: Record<string, unknown>) {
    return this.request<{ user: PublicUser }>(`/api/admin/users/${id}`, {
      method: 'PATCH',
      body: JSON.stringify(body),
    });
  }

  adminRiderApplications() {
    return this.request<{
      applications: Array<{
        rider: RiderProfile;
        user: PublicUser | null;
        vehicle?: Vehicle;
        documents: RiderDocument[];
      }>;
    }>('/api/admin/riders/applications');
  }

  adminReviewRider(id: string, decision: string, notes: string) {
    return this.request<{ rider: RiderProfile; user: PublicUser }>(
      `/api/admin/riders/${id}/review`,
      {
        method: 'POST',
        body: JSON.stringify({ decision, notes }),
      },
    );
  }

  adminBookings() {
    return this.request<{ bookings: EnrichedBooking[] }>('/api/admin/bookings');
  }

  adminTransactions() {
    return this.request<{ payments: PaymentRecord[]; transactions: TransactionRecord[] }>(
      '/api/admin/transactions',
    );
  }

  adminRefundPayment(id: string) {
    return this.request<{ payment: PaymentRecord }>(`/api/admin/transactions/${id}/refund`, {
      method: 'POST',
    });
  }

  adminUpdateFareRules(body: Partial<FareRule>) {
    return this.request<{ fareRule: FareRule }>('/api/admin/fare-rules', {
      method: 'PUT',
      body: JSON.stringify(body),
    });
  }

  adminUpdateCategories(categories: RideCategory[]) {
    return this.request<{ categories: RideCategory[] }>('/api/admin/categories', {
      method: 'PUT',
      body: JSON.stringify({ categories }),
    });
  }

  adminUpdateSettings(settings: Partial<SystemSettings>) {
    return this.request<{ settings: SystemSettings }>('/api/admin/settings', {
      method: 'PUT',
      body: JSON.stringify(settings),
    });
  }

  adminTickets() {
    return this.request<{ tickets: SupportTicket[] }>('/api/admin/tickets');
  }

  adminUpdateTicket(id: string, body: { status?: string; resolutionNotes?: string }) {
    return this.request<{ ticket: SupportTicket }>(`/api/admin/tickets/${id}`, {
      method: 'PATCH',
      body: JSON.stringify(body),
    });
  }

  adminAuditLogs() {
    return this.request<{ auditLogs: AuditLog[] }>('/api/admin/audit-logs');
  }

  adminExportCsv() {
    return this.request<string>('/api/admin/reports/export');
  }
}

export const api = new ApiClient();

import type {
  AgreedPricingSnapshot,
  AnnouncementRecord,
  BarangayRecord,
  BookingEventRecord,
  FarePolicyHistoryEntry,
  FarePolicyRecord,
  FarePolicyStatus,
  LocationSource,
  ResearchVerificationStatus,
  RiderResponseRecord,
  RushServiceType,
  ServiceAreaRecord,
  ServiceAreaStatus,
  ServiceRequestRecord,
  ServiceRequestStatus,
  TerminalRecord,
  TerminalRushAffiliation,
  UserRole,
  VerificationSourceRecord,
} from '../src/shared/types';
import { projectTagoloanLatLngToPercent } from '../src/shared/mapTracker';
import type { MessengerEngine } from './messenger';
import type { RealtimeHub } from './realtime';
import type { RiderStore } from './store';

export class RushServiceError extends Error {
  constructor(
    message: string,
    public statusCode = 400,
    public code?: string,
  ) {
    super(message);
  }
}

const VALID_SERVICES: RushServiceType[] = ['pasakay', 'pasugo', 'pabili', 'pickup'];
const VALID_RESEARCH_STATUSES: ResearchVerificationStatus[] = [
  'VERIFIED',
  'PARTIALLY VERIFIED',
  'UNVERIFIED',
  'FOR ADMIN CONFIRMATION',
];
const VALID_AREA_STATUSES: ServiceAreaStatus[] = [
  'pending_confirmation',
  'active',
  'temporarily_unavailable',
];
const VALID_AFFILIATIONS: TerminalRushAffiliation[] = [
  'confirmed',
  'unconfirmed',
  'not_affiliated',
];

const STALE_LOCATION_MS = 15 * 60 * 1000; // 15 minutes

// Misamis Oriental / Tagoloan geographic coordinate sanity envelope
function validateOptionalCoords(
  lat: unknown,
  lng: unknown,
): { lat: number | null; lng: number | null } {
  const latEmpty = lat === null || lat === undefined || lat === '';
  const lngEmpty = lng === null || lng === undefined || lng === '';
  if (latEmpty && lngEmpty) {
    return { lat: null, lng: null };
  }
  if (latEmpty !== lngEmpty) {
    throw new RushServiceError(
      'Both latitude and longitude must be provided together, or leave both empty if unverified.',
      400,
      'INVALID_COORDINATES',
    );
  }
  const nLat = Number(lat);
  const nLng = Number(lng);
  if (
    !Number.isFinite(nLat) ||
    !Number.isFinite(nLng) ||
    nLat < 8.35 ||
    nLat > 8.75 ||
    nLng < 124.55 ||
    nLng > 125.05
  ) {
    throw new RushServiceError(
      'Invalid terminal coordinates. Coordinates must fall within Tagoloan / Misamis Oriental bounds (lat 8.35–8.75, lng 124.55–125.05) or be left empty until verified.',
      400,
      'INVALID_COORDINATES',
    );
  }
  return {
    lat: Number(nLat.toFixed(6)),
    lng: Number(nLng.toFixed(6)),
  };
}

export class TagoloanRushService {
  // Atomic in-memory guard preventing duplicate concurrent BOOKED confirmations
  private confirmingRequestIds = new Set<string>();

  constructor(
    private store: RiderStore,
    private hub: RealtimeHub,
  ) {}

  // ==================== DIRECTORIES & READ QUERIES ====================

  listBarangays(): BarangayRecord[] {
    return [...this.store.getState().barangays];
  }

  listServiceAreas(): ServiceAreaRecord[] {
    return [...this.store.getState().serviceAreas];
  }

  listTerminals(opts?: { onlyVerified?: boolean; onlyActive?: boolean }): TerminalRecord[] {
    let list = [...this.store.getState().terminals];
    if (opts?.onlyVerified) {
      list = list.filter((t) => t.verificationStatus === 'VERIFIED');
    }
    if (opts?.onlyActive) {
      list = list.filter((t) => t.status === 'active');
    }
    return list;
  }

  listFarePolicies(): FarePolicyRecord[] {
    return [...this.store.getState().farePolicies];
  }

  listFarePolicyHistory(): FarePolicyHistoryEntry[] {
    return [...this.store.getState().farePolicyHistory];
  }

  listAnnouncements(audience?: 'all' | 'customers' | 'riders', activeOnly = true): AnnouncementRecord[] {
    return this.store
      .getState()
      .announcements.filter((a) => {
        if (activeOnly && !a.active) return false;
        if (!audience || audience === 'all') return true;
        return a.audience === 'all' || a.audience === audience;
      })
      .sort((a, b) => Number(b.pinned) - Number(a.pinned) || b.createdAt.localeCompare(a.createdAt));
  }

  listVerificationSources(): VerificationSourceRecord[] {
    return [...this.store.getState().verificationSources];
  }

  // ==================== ADMIN DIRECTORY & POLICY CRUD ====================

  adminCreateTerminal(adminId: string, body: Record<string, unknown>): TerminalRecord {
    const admin = this.store.findUserById(adminId);
    const name = String(body.name ?? '').trim();
    if (name.length < 2) {
      throw new RushServiceError('Terminal name is required (min 2 characters).', 400);
    }
    const barangayId = String(body.barangayId ?? '').trim();
    const barangay = this.store.getState().barangays.find(
      (b) => b.id === barangayId || b.name.toLowerCase() === String(body.barangayName ?? '').trim().toLowerCase(),
    );
    if (!barangay) {
      throw new RushServiceError('Valid Tagoloan barangay assignment is required.', 400);
    }
    const coords = validateOptionalCoords(body.lat, body.lng);
    const verStatus = VALID_RESEARCH_STATUSES.includes(
      body.verificationStatus as ResearchVerificationStatus,
    )
      ? (body.verificationStatus as ResearchVerificationStatus)
      : 'UNVERIFIED';
    const rushAffiliation = VALID_AFFILIATIONS.includes(
      body.rushAffiliation as TerminalRushAffiliation,
    )
      ? (body.rushAffiliation as TerminalRushAffiliation)
      : 'unconfirmed';
    const serviceTypes = Array.isArray(body.serviceTypes)
      ? body.serviceTypes.filter((s): s is RushServiceType =>
          VALID_SERVICES.includes(s as RushServiceType),
        )
      : [];
    const category = ['habal_habal', 'public_transport', 'rush_waiting_area', 'other'].includes(
      String(body.category ?? ''),
    )
      ? (body.category as TerminalRecord['category'])
      : 'habal_habal';
    const now = new Date().toISOString();
    const term: TerminalRecord = {
      id: this.store.createId('term'),
      name,
      category,
      address: String(body.address ?? '').trim() || `Brgy. ${barangay.name}, Tagoloan, Misamis Oriental`,
      barangayId: barangay.id,
      barangayName: barangay.name,
      landmark: String(body.landmark ?? '').trim(),
      lat: coords.lat,
      lng: coords.lng,
      transportType: String(body.transportType ?? 'Habal-habal (Motorcycle)').trim(),
      isMotorcycleTerminal: body.isMotorcycleTerminal !== false,
      rushAffiliation,
      serviceTypes,
      operatingHours: String(body.operatingHours ?? 'Pending confirmation').trim(),
      status: body.status === 'active' ? 'active' : 'inactive',
      verificationStatus: verStatus,
      source: String(body.source ?? 'Admin entry').trim(),
      lastVerifiedDate: String(body.lastVerifiedDate ?? now.slice(0, 10)).trim(),
      assignedRiderIds: Array.isArray(body.assignedRiderIds)
        ? body.assignedRiderIds.map((id) => String(id))
        : [],
      notes: typeof body.notes === 'string' ? body.notes.trim() : '',
      createdAt: now,
      updatedAt: now,
    };

    this.store.getState().terminals.unshift(term);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'TERMINAL_CREATED',
      targetType: 'terminal',
      targetId: term.id,
      details: `Created terminal "${term.name}" (${term.barangayName}, ${term.verificationStatus}, affiliation=${term.rushAffiliation})`,
    });
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'terminals' });
    return term;
  }

  adminUpdateTerminal(
    adminId: string,
    terminalId: string,
    body: Record<string, unknown>,
  ): TerminalRecord {
    const admin = this.store.findUserById(adminId);
    const term = this.store.getState().terminals.find((t) => t.id === terminalId);
    if (!term) {
      throw new RushServiceError('Terminal not found.', 404);
    }
    if (body.lat !== undefined || body.lng !== undefined) {
      const coords = validateOptionalCoords(body.lat, body.lng);
      term.lat = coords.lat;
      term.lng = coords.lng;
    }
    if (typeof body.name === 'string' && body.name.trim().length >= 2) {
      term.name = body.name.trim();
    }
    if (typeof body.barangayId === 'string' || typeof body.barangayName === 'string') {
      const brgy = this.store.getState().barangays.find(
        (b) =>
          b.id === body.barangayId ||
          b.name.toLowerCase() === String(body.barangayName ?? '').trim().toLowerCase(),
      );
      if (brgy) {
        term.barangayId = brgy.id;
        term.barangayName = brgy.name;
      }
    }
    if (typeof body.address === 'string') term.address = body.address.trim();
    if (typeof body.landmark === 'string') term.landmark = body.landmark.trim();
    if (typeof body.transportType === 'string') term.transportType = body.transportType.trim();
    if (typeof body.isMotorcycleTerminal === 'boolean') {
      term.isMotorcycleTerminal = body.isMotorcycleTerminal;
    }
    if (
      typeof body.category === 'string' &&
      ['habal_habal', 'public_transport', 'rush_waiting_area', 'other'].includes(body.category)
    ) {
      term.category = body.category as TerminalRecord['category'];
    }
    if (VALID_AFFILIATIONS.includes(body.rushAffiliation as TerminalRushAffiliation)) {
      term.rushAffiliation = body.rushAffiliation as TerminalRushAffiliation;
    }
    if (VALID_RESEARCH_STATUSES.includes(body.verificationStatus as ResearchVerificationStatus)) {
      term.verificationStatus = body.verificationStatus as ResearchVerificationStatus;
    }
    if (Array.isArray(body.serviceTypes)) {
      term.serviceTypes = body.serviceTypes.filter((s): s is RushServiceType =>
        VALID_SERVICES.includes(s as RushServiceType),
      );
    }
    if (typeof body.operatingHours === 'string') term.operatingHours = body.operatingHours.trim();
    if (body.status === 'active' || body.status === 'inactive') term.status = body.status;
    if (typeof body.source === 'string') term.source = body.source.trim();
    if (typeof body.lastVerifiedDate === 'string' && body.lastVerifiedDate.trim()) {
      term.lastVerifiedDate = body.lastVerifiedDate.trim();
    }
    if (typeof body.notes === 'string') term.notes = body.notes.trim();
    if (Array.isArray(body.assignedRiderIds)) {
      term.assignedRiderIds = body.assignedRiderIds.map((x) => String(x));
    }
    term.updatedAt = new Date().toISOString();

    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'TERMINAL_UPDATED',
      targetType: 'terminal',
      targetId: term.id,
      details: `Updated terminal "${term.name}" (status=${term.status}, verification=${term.verificationStatus})`,
    });
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'terminals' });
    return term;
  }

  adminDeleteTerminal(adminId: string, terminalId: string): { deletedId: string } {
    const admin = this.store.findUserById(adminId);
    const state = this.store.getState();
    const idx = state.terminals.findIndex((t) => t.id === terminalId);
    if (idx < 0) {
      throw new RushServiceError('Terminal not found.', 404);
    }
    const [removed] = state.terminals.splice(idx, 1);
    for (const sa of state.serviceAreas) {
      sa.terminalIds = sa.terminalIds.filter((id) => id !== terminalId);
    }
    for (const r of state.riders) {
      if (r.assignedTerminalId === terminalId) r.assignedTerminalId = null;
    }
    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'TERMINAL_DELETED',
      targetType: 'terminal',
      targetId: terminalId,
      details: `Deleted terminal "${removed.name}"`,
    });
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'terminals' });
    return { deletedId: terminalId };
  }

  adminUpdateServiceArea(
    adminId: string,
    barangayId: string,
    body: Record<string, unknown>,
  ): ServiceAreaRecord {
    const admin = this.store.findUserById(adminId);
    const area = this.store.getState().serviceAreas.find((s) => s.barangayId === barangayId);
    if (!area) {
      throw new RushServiceError('Barangay service area not found.', 404);
    }
    if (VALID_AREA_STATUSES.includes(body.overallStatus as ServiceAreaStatus)) {
      area.overallStatus = body.overallStatus as ServiceAreaStatus;
    }
    if (body.services && typeof body.services === 'object') {
      const svcMap = body.services as Record<string, unknown>;
      for (const svc of VALID_SERVICES) {
        if (VALID_AREA_STATUSES.includes(svcMap[svc] as ServiceAreaStatus)) {
          area.services[svc] = svcMap[svc] as ServiceAreaStatus;
        }
      }
    }
    if (Array.isArray(body.terminalIds)) {
      const validIds = new Set(this.store.getState().terminals.map((t) => t.id));
      area.terminalIds = body.terminalIds
        .map((x) => String(x))
        .filter((id) => validIds.has(id));
    }
    if (typeof body.notes === 'string') {
      area.notes = body.notes.trim();
    }
    area.updatedAt = new Date().toISOString();

    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'SERVICE_AREA_UPDATED',
      targetType: 'service_area',
      targetId: barangayId,
      details: `Updated ${area.barangayName} coverage (${area.overallStatus}): ${JSON.stringify(area.services)}`,
    });
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'service_areas' });
    return area;
  }

  adminUpdateFarePolicy(
    adminId: string,
    serviceType: RushServiceType,
    body: Record<string, unknown>,
  ): FarePolicyRecord {
    if (!VALID_SERVICES.includes(serviceType)) {
      throw new RushServiceError('Invalid service type.', 400);
    }
    const admin = this.store.findUserById(adminId);
    const state = this.store.getState();
    const policy = state.farePolicies.find((p) => p.serviceType === serviceType);
    if (!policy) {
      throw new RushServiceError('Fare policy not found.', 404);
    }

    const previousStatus = policy.status;
    const previousSummary = `status=${policy.status}, base=${policy.baseFee ?? 'pending'}, perKm=${policy.perKmRate ?? 'pending'}`;

    const nextStatus: FarePolicyStatus =
      body.status === 'confirmed' ? 'confirmed' : 'pending_configuration';

    const parseNullableNum = (v: unknown, current: number | null): number | null => {
      if (v === undefined) return current;
      if (v === null || v === '') return null;
      const n = Number(v);
      if (!Number.isFinite(n) || n < 0) {
        throw new RushServiceError('Fare policy numeric amounts must be non-negative numbers.', 400);
      }
      return Number(n.toFixed(2));
    };

    const nextBase = parseNullableNum(body.baseFee, policy.baseFee);
    const nextPerKm = parseNullableNum(body.perKmRate, policy.perKmRate);
    const nextWaiting = parseNullableNum(body.waitingChargePerMin, policy.waitingChargePerMin);
    const nextCancel = parseNullableNum(body.cancellationFee, policy.cancellationFee);
    const nextComm = parseNullableNum(body.commissionPct, policy.commissionPct);

    if (nextStatus === 'confirmed' && nextBase === null) {
      throw new RushServiceError(
        'Cannot mark a fare policy as confirmed without configuring a base fee.',
        400,
      );
    }

    policy.status = nextStatus;
    policy.baseFee = nextBase;
    policy.perKmRate = nextPerKm;
    policy.waitingChargePerMin = nextWaiting;
    policy.cancellationFee = nextCancel;
    policy.commissionPct = nextComm;
    if (Array.isArray(body.paymentMethods)) {
      policy.paymentMethods = body.paymentMethods.map((m) => String(m).trim()).filter(Boolean);
    }
    if (typeof body.notes === 'string') {
      policy.notes = body.notes.trim();
    }
    policy.updatedBy = admin?.fullName ?? adminId;
    policy.updatedAt = new Date().toISOString();

    const nextSummary = `status=${policy.status}, base=${policy.baseFee ?? 'pending'}, perKm=${policy.perKmRate ?? 'pending'}`;
    const hist: FarePolicyHistoryEntry = {
      id: this.store.createId('fph'),
      serviceType,
      previousStatus,
      nextStatus: policy.status,
      previousSummary,
      nextSummary,
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      timestamp: policy.updatedAt,
    };
    state.farePolicyHistory.unshift(hist);

    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'FARE_POLICY_UPDATED',
      targetType: 'fare_policy',
      targetId: serviceType,
      details: `${serviceType}: ${previousSummary} -> ${nextSummary}`,
    });
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'fare_policies' });
    return policy;
  }

  adminCreateAnnouncement(adminId: string, body: Record<string, unknown>): AnnouncementRecord {
    const admin = this.store.findUserById(adminId);
    const title = String(body.title ?? '').trim();
    const content = String(body.body ?? '').trim();
    if (!title || !content) {
      throw new RushServiceError('Announcement title and message are required.', 400);
    }
    const audience = ['all', 'customers', 'riders'].includes(String(body.audience ?? ''))
      ? (body.audience as AnnouncementRecord['audience'])
      : 'all';
    const now = new Date().toISOString();
    const record: AnnouncementRecord = {
      id: this.store.createId('ann'),
      title,
      body: content,
      audience,
      pinned: Boolean(body.pinned),
      active: body.active !== false,
      createdBy: adminId,
      createdByName: admin?.fullName ?? 'Admin',
      createdAt: now,
      updatedAt: now,
    };
    this.store.getState().announcements.unshift(record);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'ANNOUNCEMENT_CREATED',
      targetType: 'announcement',
      targetId: record.id,
      details: `Published announcement "${record.title}" (${record.audience})`,
    });
    this.store.save();
    this.hub.broadcastAll('rush:announcement', record);
    return record;
  }

  adminUpdateAnnouncement(
    adminId: string,
    id: string,
    body: Record<string, unknown>,
  ): AnnouncementRecord {
    const ann = this.store.getState().announcements.find((a) => a.id === id);
    if (!ann) throw new RushServiceError('Announcement not found.', 404);
    if (typeof body.title === 'string' && body.title.trim()) ann.title = body.title.trim();
    if (typeof body.body === 'string' && body.body.trim()) ann.body = body.body.trim();
    if (['all', 'customers', 'riders'].includes(String(body.audience ?? ''))) {
      ann.audience = body.audience as AnnouncementRecord['audience'];
    }
    if (typeof body.pinned === 'boolean') ann.pinned = body.pinned;
    if (typeof body.active === 'boolean') ann.active = body.active;
    ann.updatedAt = new Date().toISOString();
    this.store.save();
    this.hub.broadcastAll('config:updated', { scope: 'announcements' });
    return ann;
  }

  adminDeleteAnnouncement(adminId: string, id: string): { deletedId: string } {
    const state = this.store.getState();
    const idx = state.announcements.findIndex((a) => a.id === id);
    if (idx < 0) throw new RushServiceError('Announcement not found.', 404);
    const [removed] = state.announcements.splice(idx, 1);
    const admin = this.store.findUserById(adminId);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'ANNOUNCEMENT_DELETED',
      targetType: 'announcement',
      targetId: id,
      details: `Deleted announcement "${removed.title}"`,
    });
    this.store.save();
    return { deletedId: id };
  }

  adminUpsertVerificationSource(
    adminId: string,
    body: Record<string, unknown>,
    existingId?: string,
  ): VerificationSourceRecord {
    const admin = this.store.findUserById(adminId);
    const state = this.store.getState();
    const now = new Date().toISOString();
    const status = VALID_RESEARCH_STATUSES.includes(
      body.status as ResearchVerificationStatus,
    )
      ? (body.status as ResearchVerificationStatus)
      : 'FOR ADMIN CONFIRMATION';
    const category = ['organization', 'terminal', 'barangay', 'pricing', 'policy'].includes(
      String(body.category ?? ''),
    )
      ? (body.category as VerificationSourceRecord['category'])
      : 'organization';

    if (existingId) {
      const existing = state.verificationSources.find((v) => v.id === existingId);
      if (!existing) throw new RushServiceError('Verification record not found.', 404);
      if (typeof body.subject === 'string' && body.subject.trim()) existing.subject = body.subject.trim();
      if (typeof body.summary === 'string' && body.summary.trim()) existing.summary = body.summary.trim();
      if (typeof body.sourceRef === 'string') existing.sourceRef = body.sourceRef.trim();
      if (typeof body.adminNotes === 'string') existing.adminNotes = body.adminNotes.trim();
      existing.category = category;
      existing.status = status;
      existing.lastCheckedDate = String(body.lastCheckedDate ?? now.slice(0, 10)).trim();
      existing.updatedAt = now;
      this.store.addAuditLog({
        actorId: adminId,
        actorName: admin?.fullName ?? 'Admin',
        actorRole: 'admin',
        action: 'VERIFICATION_RECORD_UPDATED',
        targetType: 'verification_source',
        targetId: existing.id,
        details: `${existing.subject} -> ${existing.status}`,
      });
      this.store.save();
      return existing;
    }

    const subject = String(body.subject ?? '').trim();
    const summary = String(body.summary ?? '').trim();
    if (!subject || !summary) {
      throw new RushServiceError('Subject and summary are required.', 400);
    }
    const created: VerificationSourceRecord = {
      id: this.store.createId('vsrc'),
      subject,
      category,
      status,
      summary,
      sourceRef: String(body.sourceRef ?? 'Admin verification').trim(),
      lastCheckedDate: String(body.lastCheckedDate ?? now.slice(0, 10)).trim(),
      adminNotes: typeof body.adminNotes === 'string' ? body.adminNotes.trim() : '',
      updatedAt: now,
    };
    state.verificationSources.unshift(created);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'VERIFICATION_RECORD_CREATED',
      targetType: 'verification_source',
      targetId: created.id,
      details: `${created.subject} (${created.status})`,
    });
    this.store.save();
    return created;
  }

  // ==================== RIDER LOCATION & OFFICIAL LOGO / TERMINAL ====================

  /**
   * Separates dynamic current rider location (GPS or manual barangay/landmark)
   * from fixed admin-managed terminal assignments.
   */
  riderReportLocation(
    riderId: string,
    body: {
      reportedBarangay?: string;
      reportedLandmark?: string;
      lat?: number | null;
      lng?: number | null;
      locationSource?: LocationSource;
    },
  ) {
    const rider = this.store.getState().riders.find((r) => r.userId === riderId);
    if (!rider) throw new RushServiceError('Rider profile not found.', 404);
    const barangay = String(body.reportedBarangay ?? '').trim();
    const landmark = String(body.reportedLandmark ?? '').trim();
    if (!barangay && !landmark && (body.lat === undefined || body.lng === undefined)) {
      throw new RushServiceError('Provide a barangay, landmark, or GPS coordinates.', 400);
    }
    const now = new Date().toISOString();
    if (barangay) rider.reportedBarangay = barangay;
    if (landmark) rider.reportedLandmark = landmark;

    if (body.lat !== undefined && body.lng !== undefined && body.lat !== null && body.lng !== null) {
      const coords = validateOptionalCoords(body.lat, body.lng);
      if (coords.lat !== null && coords.lng !== null) {
        const proj = projectTagoloanLatLngToPercent(coords.lat, coords.lng);
        rider.currentLocation = {
          ...rider.currentLocation,
          lat: coords.lat,
          lng: coords.lng,
          mapX: proj.mapX,
          mapY: proj.mapY,
          updatedAt: now,
        };
      }
    } else if (barangay) {
      // Align map marker gently with selected barangay center if manually reporting location without GPS
      const matched = this.store
        .getState()
        .barangays.find((b) => b.name.toLowerCase() === barangay.toLowerCase());
      if (matched) {
        const proj = projectTagoloanLatLngToPercent(matched.lat, matched.lng);
        rider.currentLocation = {
          ...rider.currentLocation,
          lat: matched.lat,
          lng: matched.lng,
          mapX: proj.mapX,
          mapY: proj.mapY,
          updatedAt: now,
        };
      } else {
        rider.currentLocation.updatedAt = now;
      }
    }

    rider.locationSource = body.locationSource === 'gps' ? 'gps' : 'manual';
    this.store.save();
    this.hub.broadcastAll('rider:location', {
      riderId,
      reportedBarangay: rider.reportedBarangay ?? '',
      reportedLandmark: rider.reportedLandmark ?? '',
      locationSource: rider.locationSource,
      updatedAt: rider.currentLocation.updatedAt,
    });
    return {
      riderId,
      reportedBarangay: rider.reportedBarangay ?? '',
      reportedLandmark: rider.reportedLandmark ?? '',
      assignedTerminalId: rider.assignedTerminalId ?? null,
      locationSource: rider.locationSource,
      updatedAt: rider.currentLocation.updatedAt,
    };
  }

  /**
   * Admin-only mutation for official rider logo approval and terminal assignment.
   * Ensures a rider uploading their own image can NEVER grant themselves official status.
   */
  adminUpdateRiderCredentials(
    adminId: string,
    riderId: string,
    body: {
      officialLogoApproved?: boolean;
      officialLogoUrl?: string | null;
      assignedTerminalId?: string | null;
    },
  ) {
    const admin = this.store.findUserById(adminId);
    const state = this.store.getState();
    const rider = state.riders.find((r) => r.userId === riderId);
    if (!rider) throw new RushServiceError('Rider not found.', 404);

    if (typeof body.officialLogoApproved === 'boolean') {
      if (body.officialLogoApproved && rider.verificationStatus !== 'approved') {
        throw new RushServiceError(
          'Rider must be verified/approved before granting official Tagoloan Rush logo status.',
          400,
        );
      }
      rider.officialLogoApproved = body.officialLogoApproved;
    }
    if (body.officialLogoUrl !== undefined) {
      rider.officialLogoUrl = body.officialLogoUrl ? String(body.officialLogoUrl).trim() : null;
    }
    if (body.assignedTerminalId !== undefined) {
      if (body.assignedTerminalId === null || body.assignedTerminalId === '') {
        rider.assignedTerminalId = null;
      } else {
        const term = state.terminals.find((t) => t.id === body.assignedTerminalId);
        if (!term) throw new RushServiceError('Assigned terminal not found.', 404);
        rider.assignedTerminalId = term.id;
        if (!term.assignedRiderIds.includes(riderId)) {
          term.assignedRiderIds.push(riderId);
        }
      }
    }

    this.store.addAuditLog({
      actorId: adminId,
      actorName: admin?.fullName ?? 'Admin',
      actorRole: 'admin',
      action: 'RIDER_OFFICIAL_CREDENTIALS_UPDATED',
      targetType: 'rider',
      targetId: riderId,
      details: `officialLogoApproved=${Boolean(rider.officialLogoApproved)}, assignedTerminalId=${rider.assignedTerminalId ?? 'none'}`,
    });
    this.store.save();
    return rider;
  }

  // ==================== CUSTOMER-CHOICE SERVICE REQUEST BOARD (PHASE 3) ====================

  private buildPricingSnapshot(serviceType: RushServiceType): AgreedPricingSnapshot {
    const policy = this.store
      .getState()
      .farePolicies.find((p) => p.serviceType === serviceType);
    const now = new Date().toISOString();
    if (!policy || policy.status !== 'confirmed') {
      return {
        serviceType,
        policyStatus: 'pending_configuration',
        label: 'Rate Pending Admin Confirmation (Agree directly with chosen rider)',
        baseFee: null,
        perKmRate: null,
        waitingChargePerMin: null,
        cancellationFee: null,
        notes: policy?.notes ?? 'Official rate policy not yet confirmed by Tagoloan Rush admin.',
        capturedAt: now,
      };
    }
    return {
      serviceType,
      policyStatus: 'confirmed',
      label: policy.label,
      baseFee: policy.baseFee,
      perKmRate: policy.perKmRate,
      waitingChargePerMin: policy.waitingChargePerMin,
      cancellationFee: policy.cancellationFee,
      notes: policy.notes,
      capturedAt: now,
    };
  }

  private recordEvent(input: Omit<BookingEventRecord, 'id' | 'createdAt'>) {
    const ev: BookingEventRecord = {
      id: this.store.createId('bev'),
      createdAt: new Date().toISOString(),
      ...input,
    };
    this.store.getState().bookingEvents.unshift(ev);
    return ev;
  }

  private enrichRequestForViewer(
    req: ServiceRequestRecord,
    viewerId: string,
    viewerRole: UserRole,
  ) {
    const state = this.store.getState();
    const customer = this.store.findUserById(req.customerId);
    const isOwner = req.customerId === viewerId;
    const isSelectedRider = req.selectedRiderId === viewerId;
    const isAdmin = viewerRole === 'admin';
    const canSeeCustomerIdentity = !req.isAnonymous || isOwner || isSelectedRider || isAdmin;

    const responses = state.riderResponses
      .filter((r) => r.requestId === req.id)
      .sort((a, b) => a.createdAt.localeCompare(b.createdAt))
      .map((r) => {
        const updatedMs = Date.parse(r.locationUpdatedAt) || 0;
        const stale = Date.now() - updatedMs > STALE_LOCATION_MS;
        return {
          ...r,
          locationStale: stale,
        };
      });

    const events = state.bookingEvents
      .filter((e) => e.requestId === req.id)
      .slice(0, 20);

    const selectedRiderUser = req.selectedRiderId
      ? this.store.findUserById(req.selectedRiderId)
      : undefined;

    return {
      ...req,
      // Strict Anonymous Privacy Redaction for public / unselected riders
      customerId: canSeeCustomerIdentity ? req.customerId : 'anonymous',
      customerDisplayName: canSeeCustomerIdentity
        ? (customer?.fullName ?? 'Customer')
        : 'Anonymous Customer',
      customerPhone: canSeeCustomerIdentity ? (customer?.phone ?? '') : '',
      customerAvatarUrl: canSeeCustomerIdentity ? (customer?.avatarUrl ?? '') : '',
      customerIdentityHidden: !canSeeCustomerIdentity,
      selectedRiderName: selectedRiderUser?.fullName ?? null,
      responseCount: responses.length,
      responses,
      events,
    };
  }

  createServiceRequest(customerId: string, body: Record<string, unknown>) {
    const customer = this.store.findUserById(customerId);
    if (!customer || customer.status !== 'active') {
      throw new RushServiceError('Authenticated active customer account required.', 403);
    }
    const serviceType = String(body.serviceType ?? 'pasugo').toLowerCase() as RushServiceType;
    if (!VALID_SERVICES.includes(serviceType)) {
      throw new RushServiceError(
        'Invalid serviceType. Supported values: pasakay, pasugo, pabili, pickup.',
        400,
      );
    }
    const title = String(body.title ?? '').trim();
    const description = String(body.description ?? '').trim();
    const pickupLocation = String(body.pickupLocation ?? '').trim();
    const destinationLocation = String(body.destinationLocation ?? '').trim();
    if (!title || !description) {
      throw new RushServiceError('Request title and description are required.', 400);
    }
    if (!pickupLocation || !destinationLocation) {
      throw new RushServiceError('Pickup and destination/delivery locations are required.', 400);
    }

    const pickupCoords = validateOptionalCoords(body.pickupLat, body.pickupLng);
    const destCoords = validateOptionalCoords(body.destinationLat, body.destinationLng);
    const now = new Date().toISOString();

    const record: ServiceRequestRecord = {
      id: this.store.createId('req'),
      customerId,
      serviceType,
      title,
      description,
      pickupBarangay: String(body.pickupBarangay ?? 'Poblacion').trim(),
      pickupLocation,
      pickupLat: pickupCoords.lat,
      pickupLng: pickupCoords.lng,
      destinationBarangay: String(body.destinationBarangay ?? 'Poblacion').trim(),
      destinationLocation,
      destinationLat: destCoords.lat,
      destinationLng: destCoords.lng,
      storeName: typeof body.storeName === 'string' ? body.storeName.trim() : undefined,
      itemInstructions:
        typeof body.itemInstructions === 'string' ? body.itemInstructions.trim() : undefined,
      preferredTime:
        typeof body.preferredTime === 'string' ? body.preferredTime.trim() : 'As soon as possible',
      contactPreference: ['in_app_chat', 'phone', 'both'].includes(
        String(body.contactPreference ?? ''),
      )
        ? (body.contactPreference as ServiceRequestRecord['contactPreference'])
        : 'in_app_chat',
      notes: typeof body.notes === 'string' ? body.notes.trim() : undefined,
      photoUrls: Array.isArray(body.photoUrls)
        ? body.photoUrls.map((u) => String(u).trim()).filter(Boolean).slice(0, 5)
        : [],
      isAnonymous: Boolean(body.isAnonymous),
      status: 'open',
      selectedRiderId: null,
      selectedResponseId: null,
      conversationId: null,
      bookedAt: null,
      bookedCommentText: null,
      agreedPricingSnapshot: this.buildPricingSnapshot(serviceType),
      createdAt: now,
      updatedAt: now,
    };

    this.store.getState().serviceRequests.unshift(record);
    this.recordEvent({
      requestId: record.id,
      actorId: customerId,
      actorName: record.isAnonymous ? 'Anonymous Customer' : customer.fullName,
      actorRole: 'passenger',
      eventType: 'request_created',
      summary: `${record.isAnonymous ? 'Anonymous' : 'Public'} ${serviceType.toUpperCase()} request posted: "${record.title}"`,
    });
    this.store.save();

    // Notify verified online riders without leaking anonymous identity
    const riderView = this.enrichRequestForViewer(record, 'public_broadcast', 'rider');
    this.hub.sendToRole('rider', 'rush:request_created', riderView);
    this.hub.sendToRole('admin', 'rush:request_created', this.enrichRequestForViewer(record, 'admin', 'admin'));

    return this.enrichRequestForViewer(record, customerId, 'passenger');
  }

  listServiceRequestsForCustomer(customerId: string) {
    return this.store
      .getState()
      .serviceRequests.filter((r) => r.customerId === customerId)
      .map((r) => this.enrichRequestForViewer(r, customerId, 'passenger'));
  }

  listServiceRequestsForRider(riderId: string) {
    const state = this.store.getState();
    const myRespondedIds = new Set(
      state.riderResponses.filter((resp) => resp.riderId === riderId).map((resp) => resp.requestId),
    );
    return state.serviceRequests
      .filter(
        (r) =>
          r.status === 'open' ||
          r.selectedRiderId === riderId ||
          myRespondedIds.has(r.id),
      )
      .map((r) => this.enrichRequestForViewer(r, riderId, 'rider'));
  }

  listServiceRequestsForAdmin() {
    return this.store
      .getState()
      .serviceRequests.map((r) => this.enrichRequestForViewer(r, 'admin', 'admin'));
  }

  respondToServiceRequest(
    riderId: string,
    requestId: string,
    body: {
      reportedBarangay?: string;
      reportedLandmark?: string;
      etaNote?: string;
      message?: string;
    },
  ) {
    const state = this.store.getState();
    const riderUser = this.store.findUserById(riderId);
    const riderProfile = state.riders.find((r) => r.userId === riderId);

    // Strict Rider Verification Enforcement
    if (
      !riderUser ||
      !riderProfile ||
      riderUser.status !== 'active' ||
      riderProfile.verificationStatus !== 'approved'
    ) {
      throw new RushServiceError(
        'Only verified and approved Tagoloan Rush riders can respond to official service requests.',
        403,
        'RIDER_NOT_VERIFIED',
      );
    }

    const request = state.serviceRequests.find((r) => r.id === requestId);
    if (!request) {
      throw new RushServiceError('Service request not found.', 404);
    }
    if (request.status !== 'open') {
      throw new RushServiceError(
        `This request is already ${request.status.toUpperCase()} and no longer accepting new rider responses.`,
        409,
        'REQUEST_NOT_OPEN',
      );
    }

    const reportedBarangay =
      String(body.reportedBarangay ?? riderProfile.reportedBarangay ?? '').trim() ||
      'Poblacion';
    const reportedLandmark =
      String(body.reportedLandmark ?? riderProfile.reportedLandmark ?? '').trim() ||
      `Near ${reportedBarangay}`;
    const now = new Date().toISOString();

    // Sync rider's dynamic reported location
    riderProfile.reportedBarangay = reportedBarangay;
    riderProfile.reportedLandmark = reportedLandmark;
    riderProfile.currentLocation.updatedAt = now;
    if (!riderProfile.locationSource || riderProfile.locationSource === 'demo') {
      riderProfile.locationSource = 'manual';
    }

    const assignedTerminal = riderProfile.assignedTerminalId
      ? state.terminals.find((t) => t.id === riderProfile.assignedTerminalId)
      : undefined;

    const existing = state.riderResponses.find(
      (r) => r.requestId === requestId && r.riderId === riderId,
    );

    let responseRecord: RiderResponseRecord;
    if (existing) {
      existing.reportedBarangay = reportedBarangay;
      existing.reportedLandmark = reportedLandmark;
      existing.assignedTerminalName = assignedTerminal?.name ?? null;
      existing.locationSource = riderProfile.locationSource ?? 'manual';
      existing.locationUpdatedAt = now;
      existing.availabilityStatus = riderProfile.isOnline ? 'available' : 'offline';
      existing.etaNote = typeof body.etaNote === 'string' ? body.etaNote.trim() : existing.etaNote;
      existing.message = typeof body.message === 'string' ? body.message.trim() : existing.message;
      existing.status = 'responded';
      existing.updatedAt = now;
      responseRecord = existing;
    } else {
      responseRecord = {
        id: this.store.createId('resp'),
        requestId,
        riderId,
        riderName: riderUser.fullName,
        riderAvatarUrl: riderUser.avatarUrl,
        officialLogoVerified: Boolean(
          riderProfile.officialLogoApproved && riderProfile.verificationStatus === 'approved',
        ),
        officialLogoUrl: riderProfile.officialLogoApproved
          ? (riderProfile.officialLogoUrl ?? null)
          : null,
        reportedBarangay,
        reportedLandmark,
        assignedTerminalName: assignedTerminal?.name ?? null,
        locationSource: riderProfile.locationSource ?? 'manual',
        locationUpdatedAt: now,
        availabilityStatus: riderProfile.isOnline ? 'available' : 'offline',
        etaNote: typeof body.etaNote === 'string' ? body.etaNote.trim() : undefined,
        message: typeof body.message === 'string' ? body.message.trim() : undefined,
        status: 'responded',
        conversationId: null,
        createdAt: now,
        updatedAt: now,
      };
      state.riderResponses.push(responseRecord);
    }

    request.updatedAt = now;
    this.recordEvent({
      requestId,
      actorId: riderId,
      actorName: riderUser.fullName,
      actorRole: 'rider',
      eventType: 'rider_responded',
      summary: `${riderUser.fullName} responded from ${reportedBarangay} (${reportedLandmark})`,
    });

    this.store.addNotification({
      userId: request.customerId,
      title: 'Rider Responded to Your Request',
      message: `${riderUser.fullName} is available near ${reportedBarangay} (${reportedLandmark}). Review and choose your preferred rider.`,
      kind: 'booking',
    });
    this.store.save();

    const customerView = this.enrichRequestForViewer(request, request.customerId, 'passenger');
    this.hub.sendToUser(request.customerId, 'rush:rider_responded', customerView);
    this.hub.sendToRole('admin', 'rush:rider_responded', this.enrichRequestForViewer(request, 'admin', 'admin'));

    return {
      response: responseRecord,
      request: this.enrichRequestForViewer(request, riderId, 'rider'),
    };
  }

  openPrivateChatForResponse(
    actorId: string,
    actorRole: UserRole,
    requestId: string,
    responseId: string,
    messenger: MessengerEngine,
  ) {
    const state = this.store.getState();
    const request = state.serviceRequests.find((r) => r.id === requestId);
    if (!request) throw new RushServiceError('Service request not found.', 404);
    const resp = state.riderResponses.find(
      (r) => r.id === responseId && r.requestId === requestId,
    );
    if (!resp) throw new RushServiceError('Rider response not found.', 404);

    const isCustomer = actorId === request.customerId;
    const isRespondingRider = actorId === resp.riderId;
    if (!isCustomer && !isRespondingRider) {
      throw new RushServiceError(
        'Forbidden: only the request customer and this responding rider can open this private chat.',
        403,
        'CHAT_FORBIDDEN',
      );
    }

    // Anonymous Privacy Rule: if posted anonymously, ONLY the customer may initiate private chat first!
    if (
      request.isAnonymous &&
      !isCustomer &&
      request.selectedRiderId !== actorId &&
      !resp.conversationId
    ) {
      throw new RushServiceError(
        'Anonymous request: the customer must initiate private messaging with their chosen rider first.',
        403,
        'ANONYMOUS_CUSTOMER_INIT_REQUIRED',
      );
    }

    const conv = messenger.ensureConversationForServiceRequest({
      requestId: request.id,
      responseId: resp.id,
      customerId: request.customerId,
      riderId: resp.riderId,
      title: `${request.serviceType.toUpperCase()} · ${request.title}`,
      subtitle: `${request.pickupBarangay} → ${request.destinationBarangay}`,
      anonymousMasked: request.isAnonymous && request.selectedRiderId !== resp.riderId,
    });

    resp.conversationId = conv.id;
    this.recordEvent({
      requestId: request.id,
      actorId,
      actorName: isCustomer && request.isAnonymous
        ? 'Anonymous Customer'
        : (this.store.findUserById(actorId)?.fullName ?? actorId),
      actorRole,
      eventType: 'chat_initiated',
      summary: `Private chat opened with ${resp.riderName}`,
    });
    this.store.save();

    return messenger.enrichConversationForUser(conv, actorId);
  }

  /**
   * Customer-initiated, backend-validated, atomic BOOKED confirmation.
   * Locks the request against duplicate claims, reveals customer details ONLY to the
   * chosen rider, posts a visible BOOKED indicator & system chat confirmation.
   */
  confirmRiderSelection(
    customerId: string,
    requestId: string,
    responseId: string,
    messenger: MessengerEngine,
  ) {
    if (this.confirmingRequestIds.has(requestId)) {
      throw new RushServiceError(
        'Booking confirmation already in progress for this request.',
        409,
        'BOOKING_CONFIRM_IN_PROGRESS',
      );
    }
    this.confirmingRequestIds.add(requestId);
    try {
      const state = this.store.getState();
      const request = state.serviceRequests.find((r) => r.id === requestId);
      if (!request) throw new RushServiceError('Service request not found.', 404);
      if (request.customerId !== customerId) {
        throw new RushServiceError(
          'Only the customer who created this request can select and confirm a rider.',
          403,
          'NOT_REQUEST_OWNER',
        );
      }
      if (request.status !== 'open') {
        throw new RushServiceError(
          `Request is already ${request.status.toUpperCase()} and cannot be confirmed twice.`,
          409,
          'DUPLICATE_BOOKING_REJECTED',
        );
      }

      const chosen = state.riderResponses.find(
        (r) => r.id === responseId && r.requestId === requestId,
      );
      if (!chosen) {
        throw new RushServiceError('Selected rider response not found.', 404);
      }

      const riderUser = this.store.findUserById(chosen.riderId);
      const riderProfile = state.riders.find((r) => r.userId === chosen.riderId);
      if (
        !riderUser ||
        !riderProfile ||
        riderUser.status !== 'active' ||
        riderProfile.verificationStatus !== 'approved'
      ) {
        throw new RushServiceError(
          'Selected rider is no longer verified/active.',
          409,
          'RIDER_NOT_VERIFIED',
        );
      }

      const now = new Date().toISOString();
      request.status = 'booked';
      request.selectedRiderId = chosen.riderId;
      request.selectedResponseId = chosen.id;
      request.bookedAt = now;
      request.bookedCommentText = `BOOKED — Confirmed with ${riderUser.fullName} (${chosen.reportedBarangay})`;
      request.agreedPricingSnapshot = this.buildPricingSnapshot(request.serviceType);
      request.updatedAt = now;

      for (const resp of state.riderResponses) {
        if (resp.requestId !== requestId) continue;
        resp.status = resp.id === chosen.id ? 'selected' : 'declined';
        resp.updatedAt = now;
      }

      // Ensure private chat is active and reveal customer contact ONLY to this chosen rider
      const conv = messenger.ensureConversationForServiceRequest({
        requestId: request.id,
        responseId: chosen.id,
        customerId: request.customerId,
        riderId: chosen.riderId,
        title: `BOOKED · ${request.serviceType.toUpperCase()} — ${request.title}`,
        subtitle: `${request.pickupLocation} → ${request.destinationLocation}`,
        anonymousMasked: false,
      });
      request.conversationId = conv.id;
      chosen.conversationId = conv.id;

      messenger.postSystemMessage(
        conv.id,
        `✅ BOOKED! Customer confirmed ${riderUser.fullName} for "${request.title}" (${request.pickupBarangay} → ${request.destinationBarangay}).`,
      );

      this.recordEvent({
        requestId: request.id,
        actorId: customerId,
        actorName: request.isAnonymous
          ? 'Anonymous Customer'
          : (this.store.findUserById(customerId)?.fullName ?? 'Customer'),
        actorRole: 'passenger',
        eventType: 'booked_confirmed',
        summary: request.bookedCommentText,
        metadata: {
          selectedRiderId: chosen.riderId,
          selectedResponseId: chosen.id,
        },
      });

      this.store.addAuditLog({
        actorId: customerId,
        actorName: this.store.findUserById(customerId)?.fullName ?? customerId,
        actorRole: 'passenger',
        action: 'RUSH_REQUEST_BOOKED',
        targetType: 'service_request',
        targetId: request.id,
        details: `Confirmed rider ${riderUser.fullName} (${chosen.riderId}); anonymous=${request.isAnonymous}`,
      });

      this.store.addNotification({
        userId: chosen.riderId,
        title: 'BOOKED! You Were Selected by Customer',
        message: `You were selected for "${request.title}" (${request.pickupBarangay} → ${request.destinationBarangay}). Open private chat to coordinate.`,
        kind: 'booking',
      });
      this.store.addNotification({
        userId: customerId,
        title: 'BOOKED Confirmation Recorded',
        message: `${riderUser.fullName} is now confirmed for "${request.title}".`,
        kind: 'booking',
      });

      this.store.save();

      const customerView = this.enrichRequestForViewer(request, customerId, 'passenger');
      const riderView = this.enrichRequestForViewer(request, chosen.riderId, 'rider');
      this.hub.sendToUser(customerId, 'rush:request_booked', customerView);
      this.hub.sendToUser(chosen.riderId, 'rush:request_booked', riderView);
      this.hub.sendToRole('rider', 'rush:request_closed', {
        requestId: request.id,
        status: 'booked',
        bookedCommentText: request.bookedCommentText,
      });
      this.hub.sendToRole('admin', 'rush:request_booked', this.enrichRequestForViewer(request, 'admin', 'admin'));

      return customerView;
    } finally {
      this.confirmingRequestIds.delete(requestId);
    }
  }

  updateServiceRequestStatus(
    actorId: string,
    actorRole: UserRole,
    requestId: string,
    nextStatus: ServiceRequestStatus,
    note?: string,
  ) {
    const state = this.store.getState();
    const request = state.serviceRequests.find((r) => r.id === requestId);
    if (!request) throw new RushServiceError('Service request not found.', 404);

    const isOwner = request.customerId === actorId;
    const isSelectedRider = request.selectedRiderId === actorId;
    const isAdmin = actorRole === 'admin';

    if (nextStatus === 'cancelled') {
      if (!isOwner && !isSelectedRider && !isAdmin) {
        throw new RushServiceError('Not authorized to cancel this request.', 403);
      }
      if (request.status === 'completed' || request.status === 'cancelled') {
        throw new RushServiceError(`Cannot cancel a request already ${request.status}.`, 400);
      }
      request.status = 'cancelled';
      request.cancelReason = note?.trim() || 'Cancelled';
      request.cancelledBy = actorRole;
      request.updatedAt = new Date().toISOString();
    } else if (nextStatus === 'in_progress' || nextStatus === 'completed') {
      if (!isSelectedRider && !isAdmin) {
        throw new RushServiceError(
          'Forbidden: only the customer-selected rider can advance or complete this confirmed booking.',
          403,
          'NOT_ASSIGNED_RIDER',
        );
      }
      if (nextStatus === 'in_progress' && request.status !== 'booked') {
        throw new RushServiceError('Request must be BOOKED before starting.', 400);
      }
      if (nextStatus === 'completed' && !['booked', 'in_progress'].includes(request.status)) {
        throw new RushServiceError('Request must be BOOKED or IN PROGRESS to complete.', 400);
      }
      request.status = nextStatus;
      request.updatedAt = new Date().toISOString();
      if (nextStatus === 'completed' && request.selectedRiderId) {
        const riderProfile = state.riders.find((r) => r.userId === request.selectedRiderId);
        if (riderProfile) {
          riderProfile.completedTrips += 1;
          const nowIso = new Date().toISOString();
          const cooldownUntil = new Date(Date.now() + 60_000).toISOString();
          riderProfile.isOnline = false;
          riderProfile.lastCompletedServiceAt = nowIso;
          riderProfile.cooldownUntil = cooldownUntil;
          riderProfile.currentLocation.updatedAt = nowIso;
          this.hub.broadcastAll('rider:availability', {
            riderId: riderProfile.userId,
            isOnline: false,
            cooldownUntil,
            cooldownReason: 'post_service_break',
            currentLocation: riderProfile.currentLocation,
          });
          this.store.addNotification({
            userId: riderProfile.userId,
            title: 'Service Completed · 1-Min Break Started',
            message:
              'Great job completing this Tagoloan Rush service! Automatic 1-minute cooldown break started (you may turn Available early if you insist).',
            kind: 'booking',
          });
        }
        const paxProfile = state.passengers.find((p) => p.userId === request.customerId);
        if (paxProfile) paxProfile.totalTrips += 1;
      }
    } else {
      throw new RushServiceError('Unsupported status transition.', 400);
    }

    const actor = this.store.findUserById(actorId);
    this.recordEvent({
      requestId: request.id,
      actorId,
      actorName: isOwner && request.isAnonymous ? 'Anonymous Customer' : (actor?.fullName ?? actorRole),
      actorRole,
      eventType:
        nextStatus === 'cancelled'
          ? 'cancelled'
          : nextStatus === 'completed'
            ? 'completed'
            : 'status_updated',
      summary: `Status updated to ${nextStatus.toUpperCase()}${note ? `: ${note}` : ''}`,
    });

    this.store.save();

    this.hub.sendToUser(
      request.customerId,
      'rush:status_updated',
      this.enrichRequestForViewer(request, request.customerId, 'passenger'),
    );
    if (request.selectedRiderId) {
      this.hub.sendToUser(
        request.selectedRiderId,
        'rush:status_updated',
        this.enrichRequestForViewer(request, request.selectedRiderId, 'rider'),
      );
    }
    this.hub.sendToRole('admin', 'rush:status_updated', this.enrichRequestForViewer(request, 'admin', 'admin'));

    return this.enrichRequestForViewer(request, actorId, actorRole);
  }

  // ==================== ACCURATE ADMIN METRICS (PHASE 9) ====================

  getAdminDashboardMetrics() {
    const state = this.store.getState();
    const totalCustomers = state.users.filter((u) => u.role === 'passenger').length;
    const verifiedRiders = state.riders.filter((r) => r.verificationStatus === 'approved');
    const unverifiedRiders = state.riders.filter((r) => r.verificationStatus !== 'approved');

    const activeBookingRiderIds = new Set<string>();
    for (const b of state.bookings) {
      if (b.riderId && ['assigned', 'arriving', 'arrived', 'started'].includes(b.status)) {
        activeBookingRiderIds.add(b.riderId);
      }
    }
    for (const req of state.serviceRequests) {
      if (req.selectedRiderId && ['booked', 'in_progress'].includes(req.status)) {
        activeBookingRiderIds.add(req.selectedRiderId);
      }
    }

    // Strict Phase 9 rule: NEVER count unverified riders as available/authorized active riders
    const availableVerifiedRiders = verifiedRiders.filter(
      (r) => r.isOnline && !activeBookingRiderIds.has(r.userId),
    ).length;

    const ridersOnTransactions = verifiedRiders.filter((r) =>
      activeBookingRiderIds.has(r.userId),
    ).length;

    const pendingRequests = state.serviceRequests.filter((r) => r.status === 'open').length;
    const confirmedBookings = state.serviceRequests.filter((r) => r.status === 'booked').length;
    const activeTransactions =
      state.serviceRequests.filter((r) => ['booked', 'in_progress'].includes(r.status)).length +
      state.bookings.filter((b) => ['assigned', 'arriving', 'arrived', 'started'].includes(b.status))
        .length;
    const completedTransactions =
      state.serviceRequests.filter((r) => r.status === 'completed').length +
      state.bookings.filter((b) => b.status === 'completed').length;
    const cancelledTransactions =
      state.serviceRequests.filter((r) => r.status === 'cancelled').length +
      state.bookings.filter((b) => b.status === 'cancelled').length;

    const verifiedTerminals = state.terminals.filter(
      (t) => t.verificationStatus === 'VERIFIED' && t.status === 'active',
    ).length;
    const activeServiceAreas = state.serviceAreas.filter(
      (s) => s.overallStatus === 'active',
    ).length;

    return {
      totalCustomers,
      verifiedRiders: verifiedRiders.length,
      unverifiedRiders: unverifiedRiders.length,
      availableVerifiedRiders,
      ridersOnTransactions,
      pendingRequests,
      confirmedBookings,
      activeTransactions,
      completedTransactions,
      cancelledTransactions,
      verifiedTerminals,
      totalTerminals: state.terminals.length,
      activeServiceAreas,
      totalBarangays: state.barangays.length,
      confirmedFarePolicies: state.farePolicies.filter((p) => p.status === 'confirmed').length,
      pendingFarePolicies: state.farePolicies.filter((p) => p.status === 'pending_configuration')
        .length,
    };
  }
}

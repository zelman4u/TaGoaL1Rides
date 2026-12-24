import express from 'express';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import type { NextFunction, Request, Response } from 'express';
import {
  createRateLimiter,
  extractBearerToken,
  hashPassword,
  OtpStore,
  signChallengeToken,
  signToken,
  toPublicUser,
  verifyChallengeToken,
  verifyPassword,
  verifyToken,
  type AuthedRequest,
} from './auth';
import type { RealtimeHub } from './realtime';
import { GamificationEngine, currentMonthKey } from './gamification';
import { MailerService, maskEmailAddress } from './mailer';
import { MessengerEngine, MessengerError } from './messenger';
import { OnboardingError, OnboardingService } from './onboardingService';
import { PasugoEngine, PasugoError } from './pasugo';
import { RushServiceError, TagoloanRushService } from './rushService';
import { WeatherService } from './weather';
import {
  RIDER_COMPLIANCE_WINDOW_MS,
  REQUIRED_RIDER_DOC_TYPES,
  resolveUploadsDir,
  type RiderStore,
} from './store';
import { verifyGcashReceiptProof } from './gcashVerifier';
import {
  createGcashCheckoutSession,
  getPayMongoStatus,
  mapGcashFailureReason,
  retrieveGcashCheckoutSession,
  verifyPayMongoWebhookSignature,
  type PayMongoSessionVerification,
} from './paymongo';
import {
  calculateCancellationFee,
  calculateFareBreakdown,
  canTransitionBookingStatus,
  estimateTravelMinutes,
  haversineDistanceKm,
  roundCurrency,
} from '../src/shared/pricing';
import { projectTagoloanLatLngToPercent } from '../src/shared/mapTracker';
import type {
  Booking,
  BookingStatus,
  GeoPoint,
  NearbyDriverOption,
  PaymentMethod,
  PaymentRecord,
  RideCategory,
  RiderVerificationStatus,
  UserRole,
} from '../src/shared/types';

export function createApiRouter(store: RiderStore, hub: RealtimeHub) {
  const router = express.Router();
  const otpStore = new OtpStore();
  const authLimiter = createRateLimiter(30, 60 * 1000);
  const gamification = new GamificationEngine(store, hub);
  const pasugo = new PasugoEngine(store, hub);
  const messenger = new MessengerEngine(store, hub);
  const onboarding = new OnboardingService(store, hub);
  const rush = new TagoloanRushService(store, hub);
  const weather = new WeatherService(store, hub);
  const mailer = new MailerService();

  const shouldExposeDevOtp = () =>
    process.env.NODE_ENV !== 'production' && !mailer.isSmtpConfigured();

  interface PendingRegistrationRecord {
    id: string;
    role: 'passenger' | 'rider';
    fullName: string;
    email: string;
    phone: string;
    passwordHash: string;
    referralCode?: string;
    categoryId?: string;
    licenseNumber: string;
    govIdNumber: string;
    vehicleMakeModel: string;
    plateNumber: string;
    vehicleColor: string;
    vehiclePhotoRef: string;
    franchisePermitNumber: string;
    createdAtMs: number;
    expiresAtMs: number;
  }

  // Holds unverified registration attempts in memory ONLY until the 6-digit email OTP is verified.
  // Never writes to state.users until OTP verification succeeds!
  const pendingRegistrations = new Map<string, PendingRegistrationRecord>();
  const PENDING_REG_TTL_MS = 15 * 60 * 1000;

  function pruneExpiredPendingRegistrations() {
    const now = Date.now();
    for (const [k, rec] of pendingRegistrations.entries()) {
      if (now > rec.expiresAtMs) pendingRegistrations.delete(k);
    }
  }

  /**
   * Enforces an exact 11-digit mobile number (e.g. 09171234567).
   * Accepts legacy +639XXXXXXXXX format by normalizing to 09XXXXXXXXX (11 digits).
   */
  function normalizeElevenDigitPhone(raw: unknown): string | null {
    if (typeof raw !== 'string') return null;
    const compact = raw.trim().replace(/[\s\-()]/g, '');
    if (/^\+639\d{9}$/.test(compact)) {
      return `0${compact.slice(3)}`;
    }
    if (/^639\d{9}$/.test(compact)) {
      return `0${compact.slice(2)}`;
    }
    if (/^\d{11}$/.test(compact)) {
      return compact;
    }
    return null;
  }

  function phoneDigitsComparable(raw: string): string {
    return normalizeElevenDigitPhone(raw) ?? raw.trim().toLowerCase();
  }

  function commitAccountFromRegistration(
    rec: Omit<PendingRegistrationRecord, 'id' | 'createdAtMs' | 'expiresAtMs'>,
    emailVerified: boolean,
  ): string {
    const state = store.getState();
    const nowMs = Date.now();
    const now = new Date(nowMs).toISOString();
    const userId = store.createId(rec.role === 'passenger' ? 'usr_pas' : 'usr_rdr');
    const avatarUrl =
      rec.role === 'passenger'
        ? '/src/assets/images/avatar_passenger_muhammad_1796355008552.jpg'
        : '/src/assets/images/avatar_driver_carlos_1796355008569.jpg';

    state.users.push({
      id: userId,
      role: rec.role,
      fullName: rec.fullName,
      email: rec.email,
      phone: rec.phone,
      passwordHash: rec.passwordHash,
      avatarUrl,
      status: rec.role === 'passenger' ? 'active' : 'pending_approval',
      verified: rec.role === 'passenger',
      emailVerified,
      twoFactorEnabled: false,
      permissions: rec.role === 'passenger' ? ['book_ride', 'rate_rider', 'wallet_pay'] : [],
      createdAt: now,
      updatedAt: now,
    });

    if (rec.role === 'passenger') {
      state.passengers.push({
        userId,
        walletBalance: 0,
        totalTrips: 0,
        rating: 5.0,
        savedLocations: [],
      });
      store.addNotification({
        userId,
        title: 'Welcome to Tagoloan Rides',
        message: 'Your passenger account is verified and active. Set your pickup to book a ride.',
        kind: 'system',
      });
      gamification.ensureAccount(userId, rec.referralCode);
      store.save();
      return userId;
    }

    const cat =
      state.rideCategories.find((c) => c.id === rec.categoryId) ?? state.rideCategories[0];
    const vehicleId = store.createId('veh');
    const deadlineIso = new Date(nowMs + RIDER_COMPLIANCE_WINDOW_MS).toISOString();

    state.riders.push({
      userId,
      verificationStatus: 'pending',
      isOnline: false,
      currentLocation: {
        lat: 8.5394,
        lng: 124.7538,
        mapX: 25,
        mapY: 44,
        updatedAt: now,
      },
      rating: 5.0,
      smoothRideScore: 100,
      completedTrips: 0,
      licenseNumber: rec.licenseNumber,
      govIdNumber: rec.govIdNumber,
      vehicleId,
      complianceDeadlineAt: deadlineIso,
    });
    state.vehicles.push({
      id: vehicleId,
      riderId: userId,
      categoryId: cat.id,
      makeModel: rec.vehicleMakeModel,
      plateNumber: rec.plateNumber,
      color: rec.vehicleColor || 'Pearl White',
      year: 2025,
      imageUrl: cat.defaultImageUrl,
      seats: cat.maxPassengers,
    });
    if (rec.licenseNumber) {
      state.riderDocuments.push({
        id: store.createId('doc'),
        riderId: userId,
        docType: 'drivers_license',
        documentNumber: rec.licenseNumber,
        fileUrl: avatarUrl,
        status: 'pending',
        uploadedAt: now,
      });
    }
    if (rec.govIdNumber) {
      state.riderDocuments.push({
        id: store.createId('doc'),
        riderId: userId,
        docType: 'government_id',
        documentNumber: rec.govIdNumber,
        fileUrl: avatarUrl,
        status: 'pending',
        uploadedAt: now,
      });
    }
    if (rec.plateNumber) {
      state.riderDocuments.push({
        id: store.createId('doc'),
        riderId: userId,
        docType: 'vehicle_registration',
        documentNumber: rec.plateNumber,
        fileUrl: cat.defaultImageUrl,
        status: 'pending',
        uploadedAt: now,
      });
    }
    if (rec.vehiclePhotoRef) {
      state.riderDocuments.push({
        id: store.createId('doc'),
        riderId: userId,
        docType: 'vehicle_photo',
        documentNumber: rec.vehiclePhotoRef,
        fileUrl: cat.defaultImageUrl,
        status: 'pending',
        uploadedAt: now,
      });
    }
    if (rec.franchisePermitNumber) {
      state.riderDocuments.push({
        id: store.createId('doc'),
        riderId: userId,
        docType: 'franchise_permit',
        documentNumber: rec.franchisePermitNumber,
        fileUrl: cat.defaultImageUrl,
        status: 'pending',
        uploadedAt: now,
      });
    }

    const compliance = store.getRiderComplianceStatus(userId, nowMs);
    if (compliance.allRequirementsMet) {
      const r = state.riders.find((x) => x.userId === userId);
      if (r) r.requirementsSubmittedAt = now;
    }

    store.addNotification({
      userId,
      title: 'Application Pending Validation',
      message:
        'Your rider account is verified and temporarily locked pending administrator approval. Complete all required compliance documents inside your Rider Portal within 4 days.',
      kind: 'verification',
    });
    hub.sendToRole('admin', 'rider:application_created', { riderId: userId });
    onboarding.ensureProgressForUser(userId, 'rider');
    gamification.ensureAccount(userId);
    store.save();
    return userId;
  }

  async function issueEmailChallenge(
    user: { id: string; fullName: string; email: string },
    purpose: 'verify_email' | 'login_2fa',
    opts: { isPendingRegistration?: boolean } = {},
  ) {
    const code = otpStore.issue(user.email, purpose);
    const mailRes = await mailer.sendOtpEmail({
      to: user.email,
      fullName: user.fullName,
      code,
      purpose,
    });
    const challengeToken = signChallengeToken(user.id, purpose);
    const maskedEmail = maskEmailAddress(user.email);
    const liveDelivered =
      mailRes.delivered && (mailRes.channel === 'smtp' || mailRes.channel === 'https_api');
    const deliveredOk = liveDelivered || process.env.NODE_ENV !== 'production';
    const payload: Record<string, unknown> = {
      requiresOtp: true,
      accountCreated: !opts.isPendingRegistration,
      emailDelivered: liveDelivered,
      deliveryError: mailRes.error ?? null,
      challengeToken,
      purpose,
      maskedEmail,
      deliveryChannel: liveDelivered ? 'smtp' : mailRes.channel,
      resendCooldownSec: 30,
      message: liveDelivered
        ? opts.isPendingRegistration
          ? `Verification code sent to ${maskedEmail}. Your account is NOT created yet — enter the 6-digit code to finish creating your account.`
          : `A 6-digit security code has been emailed to ${maskedEmail}.`
        : mailRes.error
          ? `Email delivery failed (${mailRes.error}). Account was NOT created.`
          : opts.isPendingRegistration
            ? `6-digit verification code ready for ${maskedEmail}. Enter the code to create your account.`
            : `6-digit security code generated for ${maskedEmail} (configure SMTP or BREVO_API_KEY for live inbox delivery).`,
    };
    if (shouldExposeDevOtp()) {
      payload.devPreviewCode = code;
    }
    return { payload, deliveredOk, liveDelivered, error: mailRes.error };
  }
  // In-memory atomic lock guarding concurrent multi-rider accept clicks
  const claimingBookingIds = new Set<string>();

  function requireAuth(req: AuthedRequest, res: Response, next: NextFunction) {
    const token = extractBearerToken(req);
    if (!token) {
      res.status(401).json({ error: 'Authentication required.' });
      return;
    }
    const payload = verifyToken(token);
    if (!payload) {
      res.status(401).json({ error: 'Invalid or expired session token.' });
      return;
    }
    const user = store.findUserById(payload.sub);
    if (!user) {
      res.status(401).json({ error: 'Account not found.' });
      return;
    }
    if (user.status === 'suspended' || user.status === 'banned') {
      res.status(403).json({ error: 'This account has been suspended or banned by an administrator.' });
      return;
    }
    req.auth = { userId: user.id, role: user.role };
    next();
  }

  function requireRole(roles: UserRole[]) {
    return (req: AuthedRequest, res: Response, next: NextFunction) => {
      if (!req.auth) {
        res.status(401).json({ error: 'Authentication required.' });
        return;
      }
      if (!roles.includes(req.auth.role)) {
        res.status(403).json({
          error: `Forbidden: ${req.auth.role} role cannot access this resource.`,
        });
        return;
      }
      next();
    };
  }

  function buildAuthSessionPayload(userId: string) {
    const state = store.getState();
    const user = store.findUserById(userId)!;
    const token = signToken(user.id, user.role);
    const passengerProfile =
      user.role === 'passenger'
        ? state.passengers.find((p) => p.userId === user.id) ?? null
        : null;
    const riderProfile =
      user.role === 'rider'
        ? state.riders.find((r) => r.userId === user.id) ?? null
        : null;
    const vehicle =
      user.role === 'rider'
        ? state.vehicles.find((v) => v.riderId === user.id) ?? null
        : null;
    const documents =
      user.role === 'rider'
        ? state.riderDocuments.filter((d) => d.riderId === user.id)
        : [];
    const compliance =
      user.role === 'rider' ? store.getRiderComplianceStatus(user.id) : null;
    return {
      token,
      user: toPublicUser(user),
      passengerProfile,
      riderProfile,
      vehicle,
      documents,
      compliance,
    };
  }

  // ==================== AUTH ROUTES ====================

  router.get('/auth/status', (_req, res) => {
    const mailStatus = mailer.getStatusSummary();
    res.json({
      hasAdmin: store.hasAdmin(),
      envPasscodeConfigured: Boolean(
        process.env.ADMIN_BOOTSTRAP_PASSCODE &&
          process.env.ADMIN_BOOTSTRAP_PASSCODE.trim().length > 0,
      ),
      emailOtpLive: mailStatus.smtpConfigured,
      emailProvider: mailStatus.provider,
    });
  });

  router.post('/auth/bootstrap-admin', authLimiter, (req, res) => {
    const { fullName, email, phone, password, passcode } = req.body ?? {};
    const envPasscode = process.env.ADMIN_BOOTSTRAP_PASSCODE?.trim();

    // STRICT SINGLE-ADMIN RULE: Only 1 Administrator account may ever exist on the platform.
    if (store.hasAdmin()) {
      res.status(403).json({
        error:
          'An Administrator account already exists. Only 1 administrator account is permitted — please sign in with your existing admin account.',
      });
      return;
    }

    if (envPasscode && passcode !== envPasscode) {
      res.status(403).json({ error: 'Invalid administrator bootstrap passcode.' });
      return;
    }

    if (
      typeof fullName !== 'string' ||
      fullName.trim().length < 2 ||
      typeof email !== 'string' ||
      !email.includes('@') ||
      typeof password !== 'string' ||
      password.length < 8
    ) {
      res.status(400).json({
        error: 'Provide full name, valid email, and password (minimum 8 characters).',
      });
      return;
    }

    const existing = store.findUserByEmailOrPhone(email);
    if (existing) {
      res.status(409).json({ error: 'An account with this email already exists.' });
      return;
    }

    const normalizedPhone =
      typeof phone === 'string' && phone.trim()
        ? normalizeElevenDigitPhone(phone) ?? '09170000000'
        : '09170000000';

    const now = new Date().toISOString();
    const adminId = store.createId('usr_admin');
    store.getState().users.push({
      id: adminId,
      role: 'admin',
      fullName: fullName.trim(),
      email: email.trim().toLowerCase(),
      phone: normalizedPhone,
      passwordHash: hashPassword(password),
      avatarUrl: '/src/assets/images/avatar_driver_carlos_1796355008569.jpg',
      status: 'active',
      verified: true,
      permissions: ['manage_users', 'verify_riders', 'configure_fares', 'manage_finances', 'view_audit_logs'],
      createdAt: now,
      updatedAt: now,
    });
    store.addAuditLog({
      actorId: adminId,
      actorName: fullName.trim(),
      actorRole: 'admin',
      action: 'ADMIN_BOOTSTRAP',
      targetType: 'user',
      targetId: adminId,
      details: 'Primary single administrator account initialized and saved.',
    });
    store.save();

    res.status(201).json(buildAuthSessionPayload(adminId));
  });

  router.post('/auth/logout', requireAuth, (req: AuthedRequest, res) => {
    const user = store.findUserById(req.auth!.userId);
    if (user) {
      store.addAuditLog({
        actorId: user.id,
        actorName: user.fullName,
        actorRole: user.role,
        action: user.role === 'admin' ? 'ADMIN_LOGOUT' : 'USER_LOGOUT',
        targetType: 'user',
        targetId: user.id,
        details: `${user.role === 'admin' ? 'Administrator' : 'User'} signed out cleanly; account & platform data preserved on disk.`,
      });
    }
    store.save();
    res.json({ ok: true, preserved: true });
  });

  router.post('/auth/login', authLimiter, async (req, res) => {
    store.purgeExpiredUnverifiedRiders();
    const { identifier, password } = req.body ?? {};
    if (typeof identifier !== 'string' || typeof password !== 'string' || !identifier.trim() || !password) {
      res.status(400).json({ error: 'Email/phone and password are required.' });
      return;
    }
    const banned = store.isIdentifierBanned(identifier);
    if (banned) {
      res.status(403).json({
        error: banned.reason,
        code: 'RIDER_BANNED_EXPIRED',
        bannedAt: banned.bannedAt,
      });
      return;
    }
    const user = store.findUserByEmailOrPhone(identifier);
    if (!user || !verifyPassword(password, user.passwordHash)) {
      res.status(401).json({ error: 'Invalid credentials. Check your email/phone and password.' });
      return;
    }
    if (user.status === 'suspended' || user.status === 'banned') {
      res.status(403).json({
        error: 'Account suspended. Contact Tagoloan Ride support for review.',
      });
      return;
    }

    const needsEmailVerify = user.emailVerified === false;
    const needs2fa =
      user.twoFactorEnabled === true || process.env.REQUIRE_LOGIN_OTP === 'true';

    if (needsEmailVerify || needs2fa) {
      const purpose = needsEmailVerify ? 'verify_email' : 'login_2fa';
      const challengeResult = await issueEmailChallenge(user, purpose);
      if (!challengeResult.deliveredOk) {
        res.status(503).json({
          error:
            challengeResult.error
              ? `Could not send verification email (${challengeResult.error}). Please try again later.`
              : 'Email verification service is temporarily unavailable. Please try again later.',
          emailDelivered: false,
          code: 'EMAIL_OTP_DELIVERY_FAILED',
        });
        return;
      }
      res.json(challengeResult.payload);
      return;
    }

    res.json(buildAuthSessionPayload(user.id));
  });

  router.post('/auth/verify-challenge-otp', authLimiter, async (req, res) => {
    pruneExpiredPendingRegistrations();
    const { challengeToken, code } = req.body ?? {};
    if (typeof challengeToken !== 'string' || typeof code !== 'string') {
      res.status(400).json({ error: 'Verification challenge token and 6-digit code are required.' });
      return;
    }
    const challenge = verifyChallengeToken(challengeToken);
    if (!challenge) {
      res.status(401).json({
        error: 'Verification session expired. Please register or sign in again to request a new code.',
      });
      return;
    }

    // Case A: Deferred new account registration — commit the real account ONLY after valid OTP!
    if (challenge.sub.startsWith('pending_')) {
      const pending = pendingRegistrations.get(challenge.sub);
      if (!pending || Date.now() > pending.expiresAtMs) {
        pendingRegistrations.delete(challenge.sub);
        res.status(401).json({
          error: 'Registration session expired before verification. Your account was not created — please register again.',
          accountCreated: false,
        });
        return;
      }
      const ok = otpStore.verify(pending.email, 'verify_email', code);
      if (!ok) {
        res.status(401).json({
          error: 'Invalid or expired 6-digit OTP code. Account has not been created yet.',
          accountCreated: false,
        });
        return;
      }

      const state = store.getState();
      const dupEmail = state.users.find(
        (u) => u.email.toLowerCase() === pending.email && u.emailVerified !== false,
      );
      const dupPhone = state.users.find(
        (u) =>
          phoneDigitsComparable(u.phone) === pending.phone &&
          u.emailVerified !== false,
      );
      if (dupEmail || dupPhone) {
        pendingRegistrations.delete(challenge.sub);
        res.status(409).json({
          error: 'Email or mobile number was already registered by another verified account.',
          accountCreated: false,
        });
        return;
      }

      const userId = commitAccountFromRegistration(pending, true);
      pendingRegistrations.delete(challenge.sub);
      const createdUser = store.findUserById(userId)!;
      store.addAuditLog({
        actorId: createdUser.id,
        actorName: createdUser.fullName,
        actorRole: createdUser.role,
        action: 'ACCOUNT_CREATED_EMAIL_OTP_VERIFIED',
        targetType: 'user',
        targetId: createdUser.id,
        details: `Created & verified ${createdUser.role} account via 6-digit email OTP (${maskEmailAddress(createdUser.email)})`,
      });
      store.save();

      mailer
        .sendSecurityAlertEmail({
          to: createdUser.email,
          fullName: createdUser.fullName,
          eventTitle: 'Welcome! Account Created & Email Verified',
          details:
            'Your Tagoloan Rides account has been successfully created and verified. You can enable Email Two-Factor Authentication (2FA) anytime inside your Profile Security settings.',
        })
        .catch(() => {});

      res.json({
        ...buildAuthSessionPayload(userId),
        accountCreated: true,
        message: 'Email verified! Your Tagoloan Rides account has been created.',
      });
      return;
    }

    // Case B: Existing account email verification or Login 2FA
    const user = store.findUserById(challenge.sub);
    if (!user) {
      res.status(404).json({ error: 'Account not found.' });
      return;
    }
    if (user.status === 'suspended' || user.status === 'banned') {
      res.status(403).json({ error: 'This account is suspended.' });
      return;
    }
    const ok = otpStore.verify(user.email, challenge.purpose, code);
    if (!ok) {
      res.status(401).json({ error: 'Invalid or expired 6-digit OTP code.' });
      return;
    }

    const wasUnverified = user.emailVerified === false;
    user.emailVerified = true;
    if (user.role !== 'rider') {
      user.verified = true;
      user.status = 'active';
    }
    user.updatedAt = new Date().toISOString();
    store.addAuditLog({
      actorId: user.id,
      actorName: user.fullName,
      actorRole: user.role,
      action:
        challenge.purpose === 'verify_email'
          ? 'EMAIL_OTP_VERIFIED'
          : 'LOGIN_2FA_VERIFIED',
      targetType: 'user',
      targetId: user.id,
      details: `Verified via 6-digit email OTP (${maskEmailAddress(user.email)})`,
    });
    store.save();

    if (wasUnverified) {
      await mailer.sendSecurityAlertEmail({
        to: user.email,
        fullName: user.fullName,
        eventTitle: 'Email Address Verified',
        details:
          'Your Tagoloan Ride email is now verified. You can enable Email Two-Factor Authentication (2FA) anytime inside your Profile Security settings.',
      });
    }

    res.json(buildAuthSessionPayload(user.id));
  });

  router.post('/auth/resend-challenge-otp', authLimiter, async (req, res) => {
    pruneExpiredPendingRegistrations();
    const { challengeToken } = req.body ?? {};
    if (typeof challengeToken !== 'string' || !challengeToken.trim()) {
      res.status(400).json({ error: 'Verification challenge token is required.' });
      return;
    }
    const challenge = verifyChallengeToken(challengeToken);
    if (!challenge) {
      res.status(401).json({ error: 'Verification session expired. Please register or sign in again.' });
      return;
    }

    if (challenge.sub.startsWith('pending_')) {
      const pending = pendingRegistrations.get(challenge.sub);
      if (!pending || Date.now() > pending.expiresAtMs) {
        pendingRegistrations.delete(challenge.sub);
        res.status(401).json({
          error: 'Registration session expired. Your account was not created — please register again.',
          accountCreated: false,
        });
        return;
      }
      const waitSec = otpStore.cooldownRemainingSec(pending.email, 'verify_email');
      if (waitSec > 0) {
        res.status(429).json({
          error: `Please wait ${waitSec}s before requesting another code.`,
          retryAfterSec: waitSec,
        });
        return;
      }
      const nextRes = await issueEmailChallenge(
        { id: pending.id, fullName: pending.fullName, email: pending.email },
        'verify_email',
        { isPendingRegistration: true },
      );
      if (!nextRes.deliveredOk) {
        res.status(503).json({
          error: nextRes.error
            ? `Could not resend verification email (${nextRes.error}). Your account has not been created.`
            : 'Could not resend verification email right now. Please try again shortly.',
          accountCreated: false,
          emailDelivered: false,
        });
        return;
      }
      res.json({ sent: true, ...nextRes.payload });
      return;
    }

    const user = store.findUserById(challenge.sub);
    if (!user) {
      res.status(404).json({ error: 'Account not found.' });
      return;
    }
    const waitSec = otpStore.cooldownRemainingSec(user.email, challenge.purpose);
    if (waitSec > 0) {
      res.status(429).json({
        error: `Please wait ${waitSec}s before requesting another code.`,
        retryAfterSec: waitSec,
      });
      return;
    }
    const nextRes = await issueEmailChallenge(user, challenge.purpose);
    if (!nextRes.deliveredOk) {
      res.status(503).json({
        error: nextRes.error
          ? `Could not resend verification email (${nextRes.error}).`
          : 'Could not resend verification email right now.',
        emailDelivered: false,
      });
      return;
    }
    res.json({ sent: true, ...nextRes.payload });
  });

  router.post('/auth/request-otp', authLimiter, async (req, res) => {
    const { identifier, purpose = 'reset' } = req.body ?? {};
    if (typeof identifier !== 'string' || !identifier.trim()) {
      res.status(400).json({ error: 'Email address or mobile number is required.' });
      return;
    }
    const user = store.findUserByEmailOrPhone(identifier);
    if (!user) {
      res.status(404).json({ error: 'No account found matching that email or phone number.' });
      return;
    }
    if (user.status === 'suspended' || user.status === 'banned') {
      res.status(403).json({ error: 'This account is suspended.' });
      return;
    }
    const validPurpose = purpose === 'reset' || purpose === 'verify' ? purpose : 'login';
    const waitSec = otpStore.cooldownRemainingSec(identifier.trim(), validPurpose);
    if (waitSec > 0) {
      res.status(429).json({
        error: `Please wait ${waitSec}s before requesting another code.`,
        retryAfterSec: waitSec,
      });
      return;
    }
    const code = otpStore.issue(identifier.trim(), validPurpose);
    const mailPurpose = validPurpose === 'reset' ? 'reset' : validPurpose === 'verify' ? 'verify_email' : 'login_2fa';
    const mailRes = await mailer.sendOtpEmail({
      to: user.email,
      fullName: user.fullName,
      code,
      purpose: mailPurpose,
    });
    const maskedEmail = maskEmailAddress(user.email);

    const response: Record<string, unknown> = {
      sent: true,
      maskedEmail,
      deliveryChannel: mailRes.channel,
      resendCooldownSec: 30,
      message:
        mailRes.channel === 'smtp'
          ? `6-digit verification code sent to ${maskedEmail}.`
          : `6-digit verification code prepared for ${maskedEmail}.`,
    };
    if (shouldExposeDevOtp()) {
      response.devPreviewCode = code;
    }
    res.json(response);
  });

  router.post('/auth/verify-otp', authLimiter, (req, res) => {
    const { identifier, code, purpose = 'login' } = req.body ?? {};
    if (typeof identifier !== 'string' || typeof code !== 'string') {
      res.status(400).json({ error: 'Identifier and 6-digit OTP code are required.' });
      return;
    }
    const validPurpose = purpose === 'reset' || purpose === 'verify' ? purpose : 'login';
    const ok = otpStore.verify(identifier.trim(), validPurpose, code);
    if (!ok) {
      res.status(401).json({ error: 'Invalid or expired OTP code.' });
      return;
    }
    const user = store.findUserByEmailOrPhone(identifier);
    if (!user) {
      res.status(404).json({ error: 'Account not found.' });
      return;
    }
    if (user.status === 'suspended' || user.status === 'banned') {
      res.status(403).json({ error: 'This account is suspended.' });
      return;
    }
    if (user.role !== 'rider') {
      user.verified = true;
      user.status = 'active';
    }
    user.updatedAt = new Date().toISOString();
    store.save();
    res.json(buildAuthSessionPayload(user.id));
  });

  router.post('/auth/reset-password', authLimiter, async (req, res) => {
    const { identifier, code, newPassword } = req.body ?? {};
    if (
      typeof identifier !== 'string' ||
      typeof code !== 'string' ||
      typeof newPassword !== 'string' ||
      newPassword.length < 8
    ) {
      res.status(400).json({
        error: 'Identifier, OTP code, and new password (min 8 chars) are required.',
      });
      return;
    }
    const ok = otpStore.verify(identifier.trim(), 'reset', code);
    if (!ok) {
      res.status(401).json({ error: 'Invalid or expired reset code.' });
      return;
    }
    const user = store.findUserByEmailOrPhone(identifier);
    if (!user) {
      res.status(404).json({ error: 'Account not found.' });
      return;
    }
    user.passwordHash = hashPassword(newPassword);
    user.updatedAt = new Date().toISOString();
    store.save();
    await mailer.sendSecurityAlertEmail({
      to: user.email,
      fullName: user.fullName,
      eventTitle: 'Your Password Was Changed',
      details: 'Your Tagoloan Ride password was successfully reset using an email verification code.',
    });
    res.json({ success: true, message: 'Password updated. You may now sign in.' });
  });

  router.post('/auth/register', authLimiter, async (req, res) => {
    store.purgeExpiredUnverifiedRiders();
    const {
      role,
      fullName,
      email,
      phone,
      password,
      licenseNumber,
      govIdNumber,
      vehicleMakeModel,
      plateNumber,
      vehicleColor,
      categoryId,
      vehiclePhotoRef,
      franchisePermitNumber,
      referralCode,
    } = req.body ?? {};

    if (role !== 'passenger' && role !== 'rider') {
      res.status(403).json({
        error: 'Public registration is restricted to Passenger and Rider/Driver accounts.',
      });
      return;
    }

    if (
      typeof fullName !== 'string' ||
      fullName.trim().length < 2 ||
      typeof email !== 'string' ||
      !email.includes('@') ||
      typeof password !== 'string' ||
      password.length < 8
    ) {
      res.status(400).json({
        error: 'Full name, valid email, 11-digit mobile number, and password (8+ chars) are required.',
        accountCreated: false,
      });
      return;
    }

    const normalizedPhone = normalizeElevenDigitPhone(phone);
    if (!normalizedPhone) {
      res.status(400).json({
        error: 'Mobile number must be exactly 11 digits (e.g. 09171234567).',
        accountCreated: false,
      });
      return;
    }

    const normalizedEmail = email.trim().toLowerCase();
    const bannedEmail = store.isIdentifierBanned(normalizedEmail);
    const bannedPhone = store.isIdentifierBanned(normalizedPhone);
    if (bannedEmail || bannedPhone) {
      res.status(403).json({
        error: (bannedEmail ?? bannedPhone)!.reason,
        code: 'RIDER_BANNED_EXPIRED',
        accountCreated: false,
      });
      return;
    }

    pruneExpiredPendingRegistrations();
    const state = store.getState();

    // Clean up any stale unverified ghost record left over from an earlier failed OTP delivery
    // so the user's email/phone is NEVER falsely locked as "already registered".
    const staleUnverified = state.users.filter(
      (u) =>
        u.emailVerified === false &&
        (u.email.toLowerCase() === normalizedEmail ||
          phoneDigitsComparable(u.phone) === normalizedPhone),
    );
    if (staleUnverified.length > 0) {
      const ghostIds = new Set(staleUnverified.map((u) => u.id));
      state.users = state.users.filter((u) => !ghostIds.has(u.id));
      state.passengers = state.passengers.filter((p) => !ghostIds.has(p.userId));
      state.riders = state.riders.filter((r) => !ghostIds.has(r.userId));
      state.vehicles = state.vehicles.filter((v) => !ghostIds.has(v.riderId));
      state.riderDocuments = state.riderDocuments.filter((d) => !ghostIds.has(d.riderId));
      store.save();
    }

    const dupEmail = state.users.find((u) => u.email.toLowerCase() === normalizedEmail);
    const dupPhone = state.users.find(
      (u) => phoneDigitsComparable(u.phone) === normalizedPhone,
    );
    if (dupEmail || dupPhone) {
      res.status(409).json({
        error: dupEmail
          ? 'This email address is already registered to a verified account.'
          : 'This 11-digit mobile number is already registered to a verified account.',
        accountCreated: false,
      });
      return;
    }

    const registrationData = {
      role: role as 'passenger' | 'rider',
      fullName: fullName.trim(),
      email: normalizedEmail,
      phone: normalizedPhone,
      passwordHash: hashPassword(password),
      referralCode: typeof referralCode === 'string' && referralCode.trim() ? referralCode.trim() : undefined,
      categoryId: typeof categoryId === 'string' ? categoryId : undefined,
      licenseNumber: typeof licenseNumber === 'string' ? licenseNumber.trim() : '',
      govIdNumber: typeof govIdNumber === 'string' ? govIdNumber.trim() : '',
      vehicleMakeModel: typeof vehicleMakeModel === 'string' ? vehicleMakeModel.trim() : '',
      plateNumber: typeof plateNumber === 'string' ? plateNumber.trim().toUpperCase() : '',
      vehicleColor:
        typeof vehicleColor === 'string' && vehicleColor.trim()
          ? vehicleColor.trim()
          : 'Pearl White',
      vehiclePhotoRef: typeof vehiclePhotoRef === 'string' ? vehiclePhotoRef.trim() : '',
      franchisePermitNumber:
        typeof franchisePermitNumber === 'string' ? franchisePermitNumber.trim() : '',
    };

    const requireEmailOtp = req.body?.requireEmailOtp === true;

    if (requireEmailOtp) {
      // Do NOT save account to state.users yet! First deliver the verification OTP email.
      const pendingId = store.createId('pending');
      const challengeRes = await issueEmailChallenge(
        { id: pendingId, fullName: registrationData.fullName, email: registrationData.email },
        'verify_email',
        { isPendingRegistration: true },
      );

      if (!challengeRes.deliveredOk) {
        res.status(503).json({
          accountCreated: false,
          emailDelivered: false,
          code: 'EMAIL_OTP_DELIVERY_FAILED',
          error: challengeRes.error
            ? `Account was NOT created because the OTP verification email could not be sent (${challengeRes.error}). Your email and mobile number were NOT taken.`
            : 'Account was NOT created because the OTP email service is unavailable. Your email and mobile number were NOT taken.',
        });
        return;
      }

      const nowMs = Date.now();
      pendingRegistrations.set(pendingId, {
        id: pendingId,
        ...registrationData,
        createdAtMs: nowMs,
        expiresAtMs: nowMs + PENDING_REG_TTL_MS,
      });
      res.status(201).json(challengeRes.payload);
      return;
    }

    // Immediate registration path (non-OTP automated callers / tests)
    const userId = commitAccountFromRegistration(registrationData, true);
    res.status(201).json({
      ...buildAuthSessionPayload(userId),
      accountCreated: true,
    });
  });

  // Compliance status & document submission for temporarily locked riders (cannot access Rider Portal)
  router.post('/auth/rider-compliance/status', authLimiter, (req, res) => {
    store.purgeExpiredUnverifiedRiders();
    const { identifier, password } = req.body ?? {};
    if (typeof identifier !== 'string' || typeof password !== 'string') {
      res.status(400).json({ error: 'Email/phone and password are required.' });
      return;
    }
    const banned = store.isIdentifierBanned(identifier);
    if (banned) {
      res.status(403).json({ error: banned.reason, code: 'RIDER_BANNED_EXPIRED' });
      return;
    }
    const user = store.findUserByEmailOrPhone(identifier);
    if (!user || user.role !== 'rider' || !verifyPassword(password, user.passwordHash)) {
      res.status(401).json({ error: 'Invalid rider credentials.' });
      return;
    }
    const state = store.getState();
    const riderProfile = state.riders.find((r) => r.userId === user.id) ?? null;
    const vehicle = state.vehicles.find((v) => v.riderId === user.id) ?? null;
    const documents = state.riderDocuments.filter((d) => d.riderId === user.id);
    const compliance = store.getRiderComplianceStatus(user.id);
    res.json({
      approved: riderProfile?.verificationStatus === 'approved' && user.status === 'active',
      user: toPublicUser(user),
      riderProfile,
      vehicle,
      documents,
      compliance,
    });
  });

  router.post('/auth/rider-compliance/submit', authLimiter, (req, res) => {
    store.purgeExpiredUnverifiedRiders();
    const { identifier, password, docType, documentNumber } = req.body ?? {};
    if (
      typeof identifier !== 'string' ||
      typeof password !== 'string' ||
      typeof docType !== 'string' ||
      typeof documentNumber !== 'string' ||
      !documentNumber.trim()
    ) {
      res.status(400).json({
        error: 'Credentials, document type, and document number are required.',
      });
      return;
    }
    if (!REQUIRED_RIDER_DOC_TYPES.includes(docType as any)) {
      res.status(400).json({ error: 'Unsupported compliance document type.' });
      return;
    }
    const banned = store.isIdentifierBanned(identifier);
    if (banned) {
      res.status(403).json({ error: banned.reason, code: 'RIDER_BANNED_EXPIRED' });
      return;
    }
    const user = store.findUserByEmailOrPhone(identifier);
    if (!user || user.role !== 'rider' || !verifyPassword(password, user.passwordHash)) {
      res.status(401).json({ error: 'Invalid rider credentials.' });
      return;
    }
    const state = store.getState();
    const rider = state.riders.find((r) => r.userId === user.id);
    if (!rider) {
      res.status(404).json({ error: 'Rider profile not found.' });
      return;
    }
    const now = new Date().toISOString();
    const existing = state.riderDocuments.find(
      (d) => d.riderId === user.id && d.docType === docType,
    );
    if (existing) {
      existing.documentNumber = documentNumber.trim();
      existing.status = 'pending';
      existing.uploadedAt = now;
    } else {
      state.riderDocuments.push({
        id: store.createId('doc'),
        riderId: user.id,
        docType: docType as any,
        documentNumber: documentNumber.trim(),
        fileUrl: '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg',
        status: 'pending',
        uploadedAt: now,
      });
    }
    if (rider.verificationStatus === 'needs_documents') {
      rider.verificationStatus = 'pending';
    }
    const compliance = store.getRiderComplianceStatus(user.id);
    if (compliance.allRequirementsMet) {
      rider.requirementsSubmittedAt = now;
    }
    store.save();
    hub.sendToRole('admin', 'rider:application_created', { riderId: user.id });

    res.status(201).json({
      message: compliance.allRequirementsMet
        ? 'All required compliance documents submitted! Awaiting administrator validation.'
        : 'Compliance document submitted. Complete the remaining requirements before the 4-day deadline.',
      documents: state.riderDocuments.filter((d) => d.riderId === user.id),
      compliance,
    });
  });

  router.get('/auth/me', requireAuth, (req: AuthedRequest, res) => {
    res.json(buildAuthSessionPayload(req.auth!.userId));
  });

  // Upload clear profile photo / valid ID / compliance document image
  router.post('/uploads/image', requireAuth, (req: AuthedRequest, res) => {
    const { dataUrl, purpose = 'document' } = req.body ?? {};
    if (typeof dataUrl !== 'string' || !dataUrl.startsWith('data:image/')) {
      res.status(400).json({ error: 'A valid image file (JPG, PNG, or WebP) is required.' });
      return;
    }
    const match = /^data:image\/(jpeg|jpg|png|webp);base64,([A-Za-z0-9+/=]+)$/i.exec(
      dataUrl.trim(),
    );
    if (!match) {
      res.status(400).json({ error: 'Unsupported image format. Please upload a clear JPG, PNG, or WebP image.' });
      return;
    }
    const rawExt = match[1].toLowerCase();
    const ext = rawExt === 'jpeg' ? 'jpg' : rawExt;
    const buffer = Buffer.from(match[2], 'base64');
    if (buffer.length === 0 || buffer.length > 6 * 1024 * 1024) {
      res.status(400).json({ error: 'Image must be non-empty and under 6 MB.' });
      return;
    }
    const safePurpose = String(purpose).replace(/[^a-z0-9_-]/gi, '').slice(0, 20) || 'img';
    const uploadsDir = resolveUploadsDir();
    if (!fs.existsSync(uploadsDir)) {
      fs.mkdirSync(uploadsDir, { recursive: true });
    }
    const filename = `${safePurpose}_${req.auth!.userId}_${Date.now()}_${crypto.randomBytes(3).toString('hex')}.${ext}`;
    fs.writeFileSync(path.join(uploadsDir, filename), buffer);
    const url = `/uploads/${filename}`;
    res.status(201).json({ url, sizeBytes: buffer.length });
  });

  router.patch('/auth/profile', requireAuth, (req: AuthedRequest, res) => {
    const user = store.findUserById(req.auth!.userId)!;
    const { fullName, phone, savedLocations, avatarUrl, validIdNumber, validIdImageUrl } =
      req.body ?? {};
    if (typeof fullName === 'string' && fullName.trim().length >= 2) {
      user.fullName = fullName.trim();
    }
    if (typeof phone === 'string' && phone.trim().length > 0) {
      const normalized = normalizeElevenDigitPhone(phone);
      if (!normalized) {
        res.status(400).json({
          error: 'Mobile number must be exactly 11 digits (e.g. 09171234567).',
        });
        return;
      }
      user.phone = normalized;
    }
    // Passengers (and Admins) may freely customize their profile picture.
    // Riders' official profile pictures are ONLY updated automatically when Admin validates their submitted clear profile_photo!
    if (
      user.role !== 'rider' &&
      typeof avatarUrl === 'string' &&
      avatarUrl.trim().length > 0
    ) {
      user.avatarUrl = avatarUrl.trim();
    }
    user.updatedAt = new Date().toISOString();

    if (user.role === 'passenger') {
      const profile = store.getState().passengers.find((p) => p.userId === user.id);
      if (profile) {
        if (Array.isArray(savedLocations)) {
          profile.savedLocations = savedLocations;
        }
        if (typeof validIdNumber === 'string') {
          profile.validIdNumber = validIdNumber.trim();
        }
        if (typeof validIdImageUrl === 'string' && validIdImageUrl.trim().length > 0) {
          profile.validIdImageUrl = validIdImageUrl.trim();
          profile.validIdStatus = 'submitted';
        }
      }
    }
    store.save();
    res.json(buildAuthSessionPayload(user.id));
  });

  // ==================== SHARED CONFIG & DISCOVERY ====================

  router.get('/config/bootstrap', (_req, res) => {
    const state = store.getState();
    res.json({
      categories: state.rideCategories.filter((c) => c.active),
      fareRule: state.fareRule,
      locations: state.presetsLocations,
      settings: state.systemSettings,
      barangays: state.barangays,
      serviceAreas: state.serviceAreas,
      terminals: state.terminals,
      farePolicies: state.farePolicies,
      announcements: rush.listAnnouncements('all', true),
      appRelease: state.appRelease,
      gcashGateway: getPayMongoStatus(),
    });
  });

  // Public mobile app version & APK metadata endpoint for Force Update checks and Landing Page
  router.get('/app-version', (_req, res) => {
    const release = store.getState().appRelease;
    const apkPath = path.resolve(
      process.cwd(),
      'public',
      'downloads',
      release.apkFileName || 'TagoloanRides-latest.apk',
    );
    let apkAvailable = false;
    let apkSizeBytes = 0;
    try {
      if (fs.existsSync(apkPath)) {
        const stat = fs.statSync(apkPath);
        apkAvailable = stat.isFile() && stat.size > 0;
        apkSizeBytes = stat.size;
      }
    } catch {
      apkAvailable = false;
    }
    res.json({
      ...release,
      apkAvailable,
      apkSizeBytes,
      apkSizeMb: apkSizeBytes > 0 ? Number((apkSizeBytes / (1024 * 1024)).toFixed(2)) : 0,
      serverTime: new Date().toISOString(),
    });
  });

  router.patch(
    '/admin/app-release',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const current = state.appRelease;
      const {
        latestVersion,
        minSupportedVersion,
        buildNumber,
        minBuildNumber,
        forceUpdate,
        releaseNotes,
        apkDownloadUrl,
        apkFileName,
      } = req.body ?? {};

      const nextBuild =
        typeof buildNumber === 'number' && Number.isFinite(buildNumber) && buildNumber >= 1
          ? Math.floor(buildNumber)
          : current.buildNumber;
      const nextMinBuild =
        typeof minBuildNumber === 'number' && Number.isFinite(minBuildNumber) && minBuildNumber >= 1
          ? Math.floor(minBuildNumber)
          : current.minBuildNumber;

      const actor = store.findUserById(req.auth!.userId);
      state.appRelease = {
        latestVersion:
          typeof latestVersion === 'string' && latestVersion.trim()
            ? latestVersion.trim()
            : current.latestVersion,
        minSupportedVersion:
          typeof minSupportedVersion === 'string' && minSupportedVersion.trim()
            ? minSupportedVersion.trim()
            : current.minSupportedVersion,
        buildNumber: nextBuild,
        minBuildNumber: Math.min(nextBuild, nextMinBuild),
        forceUpdate:
          typeof forceUpdate === 'boolean' ? forceUpdate : current.forceUpdate,
        releaseNotes:
          typeof releaseNotes === 'string' && releaseNotes.trim()
            ? releaseNotes.trim()
            : current.releaseNotes,
        apkFileName:
          typeof apkFileName === 'string' && apkFileName.trim()
            ? path.basename(apkFileName.trim())
            : current.apkFileName,
        apkDownloadUrl:
          typeof apkDownloadUrl === 'string' && apkDownloadUrl.trim()
            ? apkDownloadUrl.trim()
            : current.apkDownloadUrl,
        updatedBy: actor?.fullName ?? req.auth!.userId,
        updatedAt: new Date().toISOString(),
      };

      store.addAuditLog({
        actorId: req.auth!.userId,
        actorName: actor?.fullName ?? 'Admin',
        actorRole: 'admin',
        action: 'APP_RELEASE_UPDATED',
        targetType: 'app_release',
        targetId: `v${state.appRelease.latestVersion}+${state.appRelease.buildNumber}`,
        details: `Updated mobile release to v${state.appRelease.latestVersion} (build ${state.appRelease.buildNumber}, min build ${state.appRelease.minBuildNumber}, forceUpdate=${state.appRelease.forceUpdate}).`,
      });
      store.save();
      hub.broadcastAll('app:update_required', state.appRelease);
      hub.broadcastAll('config:updated', { appRelease: state.appRelease });
      res.json({ appRelease: state.appRelease });
    },
  );

  router.get('/drivers/nearby', requireAuth, (req, res) => {
    const state = store.getState();
    const categoryId = typeof req.query.categoryId === 'string' ? req.query.categoryId : '';
    const pickupLat = Number(req.query.pickupLat ?? 8.5394);
    const pickupLng = Number(req.query.pickupLng ?? 124.7538);
    const destLat = Number(req.query.destLat ?? 8.5504);
    const destLng = Number(req.query.destLng ?? 124.7659);
    const rideMode = req.query.rideMode === 'group' ? 'group' : 'single';
    const includeFallback = req.query.includeFallback !== 'false';

    const distanceKm = haversineDistanceKm(
      { lat: pickupLat, lng: pickupLng },
      { lat: destLat, lng: destLng },
    );

    const busyRiderIds = new Set(
      state.bookings
        .filter(
          (b) =>
            b.riderId &&
            ['assigned', 'arriving', 'arrived', 'started'].includes(b.status),
        )
        .map((b) => b.riderId as string),
    );

    const allAvailable: NearbyDriverOption[] = [];
    for (const rider of state.riders) {
      if (rider.verificationStatus !== 'approved' || !rider.isOnline) continue;
      if (busyRiderIds.has(rider.userId)) continue;
      const riderUser = store.findUserById(rider.userId);
      if (!riderUser || riderUser.status !== 'active') continue;
      const vehicle = state.vehicles.find((v) => v.riderId === rider.userId);
      if (!vehicle) continue;
      const category = state.rideCategories.find((c) => c.id === vehicle.categoryId);
      if (!category || !category.active) continue;

      const distToPickup = haversineDistanceKm(rider.currentLocation, {
        lat: pickupLat,
        lng: pickupLng,
      });
      const etaMinutes = Math.max(2, Math.round((distToPickup / 28) * 60) + category.etaOffsetMin);
      const durationMinutes = estimateTravelMinutes(distanceKm, category.slug);
      const fareBreakdown = calculateFareBreakdown({
        distanceKm,
        durationMinutes,
        category,
        fareRule: state.fareRule,
        rideMode,
      });

      const categoryMatched = !categoryId || vehicle.categoryId === categoryId;
      allAvailable.push({
        riderId: rider.userId,
        fullName: riderUser.fullName,
        avatarUrl: riderUser.avatarUrl,
        rating: rider.rating,
        smoothRideScore: rider.smoothRideScore,
        completedTrips: rider.completedTrips,
        vehicle,
        category,
        etaMinutes,
        distanceToPickupKm: distToPickup,
        estimatedFare: fareBreakdown.totalFare,
        fareBreakdown,
        currentLocation: rider.currentLocation,
        recommendedNearest: distToPickup <= 3.0 && categoryMatched,
        categoryMatched,
      });
    }

    // Sort by category match first, then nearest distance / ETA
    allAvailable.sort((a, b) => {
      if ((a.categoryMatched ? 1 : 0) !== (b.categoryMatched ? 1 : 0)) {
        return a.categoryMatched ? -1 : 1;
      }
      if (a.distanceToPickupKm !== b.distanceToPickupKm) {
        return a.distanceToPickupKm - b.distanceToPickupKm;
      }
      return a.etaMinutes - b.etaMinutes;
    });

    const nearestMatched = allAvailable.filter((o) => o.recommendedNearest);
    const matchingCategory = allAvailable.filter((o) => o.categoryMatched);

    // If nearest matching riders exist, show them first (and include remaining available riders);
    // if none match the exact category or radius, automatically fall back to showing all available riders!
    const options =
      matchingCategory.length > 0 && !includeFallback
        ? matchingCategory
        : allAvailable;
    const fallbackUsed = nearestMatched.length === 0 && options.length > 0;

    res.json({
      distanceKm,
      options,
      nearestCount: nearestMatched.length,
      fallbackUsed,
    });
  });

  // ==================== PASSENGER BOOKING & PAYMENT ====================

  router.post('/bookings/estimate', requireAuth, (req, res) => {
    const { pickup, destination, categoryId, rideMode = 'single' } = req.body ?? {};
    if (!pickup?.lat || !destination?.lat || !categoryId) {
      res.status(400).json({ error: 'Pickup, destination, and ride category are required.' });
      return;
    }
    const state = store.getState();
    const category = state.rideCategories.find((c) => c.id === categoryId && c.active);
    if (!category) {
      res.status(404).json({ error: 'Selected ride category is unavailable.' });
      return;
    }
    const distanceKm = haversineDistanceKm(pickup, destination);
    const estimatedMinutes = estimateTravelMinutes(distanceKm, category.slug);
    const fareBreakdown = calculateFareBreakdown({
      distanceKm,
      durationMinutes: estimatedMinutes,
      category,
      fareRule: state.fareRule,
      rideMode: rideMode === 'group' ? 'group' : 'single',
    });
    res.json({ distanceKm, estimatedMinutes, fareBreakdown, category });
  });

  router.post('/bookings', requireAuth, requireRole(['passenger']), (req: AuthedRequest, res) => {
    const {
      pickup,
      destination,
      categoryId,
      rideMode = 'single',
      passengerCount = 1,
      scheduledFor,
      paymentMethod = 'cash',
      preferredRiderId,
    } = req.body ?? {};

    if (!pickup?.name || !destination?.name || !categoryId) {
      res.status(400).json({ error: 'Pickup, destination, and ride category are required.' });
      return;
    }
    if (pickup.name === destination.name) {
      res.status(400).json({ error: 'Pickup and destination must be different locations.' });
      return;
    }

    const state = store.getState();
    const category = state.rideCategories.find((c) => c.id === categoryId && c.active);
    if (!category) {
      res.status(404).json({ error: 'Ride category not found or disabled.' });
      return;
    }

    const method: PaymentMethod =
      paymentMethod === 'ewallet' || paymentMethod === 'gateway' ? paymentMethod : 'cash';

    const distanceKm = haversineDistanceKm(pickup as GeoPoint, destination as GeoPoint);
    const estimatedMinutes = estimateTravelMinutes(distanceKm, category.slug);
    const fareBreakdown = calculateFareBreakdown({
      distanceKm,
      durationMinutes: estimatedMinutes,
      category,
      fareRule: state.fareRule,
      rideMode: rideMode === 'group' ? 'group' : 'single',
    });

    if (method === 'ewallet') {
      const passenger = state.passengers.find((p) => p.userId === req.auth!.userId);
      if (!passenger || passenger.walletBalance < fareBreakdown.totalFare) {
        res.status(400).json({
          error: `Insufficient wallet balance (₱${(passenger?.walletBalance ?? 0).toFixed(2)}) for estimated fare (₱${fareBreakdown.totalFare.toFixed(2)}). Top up or choose Cash/Online Gateway.`,
        });
        return;
      }
    }

    const now = new Date().toISOString();
    const cleanPreferredId =
      typeof preferredRiderId === 'string' && preferredRiderId.trim()
        ? preferredRiderId.trim()
        : null;
    const cleanScheduledFor =
      typeof scheduledFor === 'string' && scheduledFor.trim()
        ? scheduledFor.trim()
        : now;

    const booking: Booking = {
      id: store.createId('bk'),
      passengerId: req.auth!.userId,
      riderId: null,
      preferredRiderId: cleanPreferredId,
      categoryId: category.id,
      rideMode: rideMode === 'group' ? 'group' : 'single',
      passengerCount: Math.max(1, Math.min(category.maxPassengers, Number(passengerCount) || 1)),
      scheduledFor: cleanScheduledFor,
      pickup,
      destination,
      distanceKm,
      estimatedMinutes,
      waitingMinutes: 0,
      fareBreakdown,
      finalFare: fareBreakdown.totalFare,
      status: 'searching',
      paymentMethod: method,
      paymentStatus: 'unpaid',
      rejectedByRiderIds: [],
      timeline: [
        {
          status: 'searching',
          timestamp: now,
          note: cleanPreferredId
            ? 'Requested ride dispatch (preferred nearest rider & available riders notified)'
            : 'Searching for nearby approved riders',
        },
      ],
      createdAt: now,
      updatedAt: now,
    };

    state.bookings.unshift(booking);
    const enriched = store.enrichBooking(booking);

    const scheduleHint =
      Math.abs(new Date(cleanScheduledFor).getTime() - Date.now()) > 3 * 60 * 1000
        ? ` · Scheduled: ${cleanScheduledFor.slice(0, 16).replace('T', ' ')}`
        : ' · Immediate Pickup';

    // Notify preferred rider with priority AND notify all other available online riders so any available rider can accept
    for (const rider of state.riders) {
      if (rider.verificationStatus === 'approved' && rider.isOnline) {
        const isPreferred = cleanPreferredId === rider.userId;
        store.addNotification({
          userId: rider.userId,
          title: isPreferred ? 'Priority Ride Request For You!' : 'New Available Ride Request',
          message: `${pickup.name} → ${destination.name} (₱${fareBreakdown.totalFare.toFixed(2)})${scheduleHint}`,
          kind: 'booking',
          relatedBookingId: booking.id,
        });
      }
    }

    store.save();
    if (cleanPreferredId) {
      hub.sendToUser(cleanPreferredId, 'booking:priority_request', enriched);
    }
    hub.sendToRole('rider', 'booking:created', enriched);
    hub.sendToRole('admin', 'booking:created', enriched);
    hub.sendToUser(req.auth!.userId, 'booking:updated', enriched);

    res.status(201).json(enriched);
  });

  router.get('/bookings/my', requireAuth, requireRole(['passenger']), (req: AuthedRequest, res) => {
    const bookings = store
      .getState()
      .bookings.filter((b) => b.passengerId === req.auth!.userId)
      .map((b) => store.enrichBooking(b));
    res.json({ bookings });
  });

  router.post(
    '/bookings/:id/cancel',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }
      if (booking.passengerId !== req.auth!.userId) {
        res.status(403).json({ error: 'You cannot cancel another passenger booking.' });
        return;
      }

      const assignedEvent = booking.timeline.find((t) => t.status === 'assigned');
      const elapsedSinceAssignedSec = assignedEvent
        ? Math.floor((Date.now() - new Date(assignedEvent.timestamp).getTime()) / 1000)
        : 0;

      const cancelCheck = calculateCancellationFee({
        status: booking.status,
        fareRule: state.fareRule,
        elapsedSinceAssignedSec,
        cancelledBy: 'passenger',
      });

      if (!cancelCheck.allowed) {
        res.status(400).json({ error: cancelCheck.reason });
        return;
      }

      const reason =
        typeof req.body?.reason === 'string' && req.body.reason.trim()
          ? req.body.reason.trim()
          : 'Cancelled by passenger';
      const now = new Date().toISOString();

      booking.status = 'cancelled';
      booking.cancellationReason = reason;
      booking.cancellationFeeCharged = cancelCheck.fee;
      booking.cancelledBy = 'passenger';
      booking.updatedAt = now;
      booking.timeline.push({
        status: 'cancelled',
        timestamp: now,
        note:
          cancelCheck.fee > 0
            ? `Cancelled by passenger (Fee: ₱${cancelCheck.fee.toFixed(2)})`
            : 'Cancelled by passenger (No fee)',
      });
      messenger.updateContextStatus(
        'ride',
        booking.id,
        'cancelled',
        `Booking cancelled by passenger (${reason}). Message history preserved.`,
        req.auth!.userId,
      );

      if (cancelCheck.fee > 0) {
        const passenger = state.passengers.find((p) => p.userId === booking.passengerId);
        if (passenger && passenger.walletBalance >= cancelCheck.fee) {
          passenger.walletBalance = roundCurrency(passenger.walletBalance - cancelCheck.fee);
          const payId = store.createId('pay');
          state.payments.unshift({
            id: payId,
            bookingId: booking.id,
            userId: booking.passengerId,
            type: 'trip_payment',
            method: 'ewallet',
            amount: cancelCheck.fee,
            status: 'paid',
            receiptNumber: `RCP-CXL-${crypto.randomInt(1000, 9999)}`,
            createdAt: now,
            confirmedAt: now,
          });
          state.transactions.unshift({
            id: store.createId('tx'),
            paymentId: payId,
            bookingId: booking.id,
            userId: booking.passengerId,
            riderId: booking.riderId,
            direction: 'debit',
            category: 'cancellation_fee',
            amount: cancelCheck.fee,
            description: `Cancellation fee for ${booking.pickup.name} → ${booking.destination.name}`,
            createdAt: now,
          });
        }
      }

      const enriched = store.enrichBooking(booking);
      if (booking.riderId) {
        store.addNotification({
          userId: booking.riderId,
          title: 'Booking Cancelled',
          message: `Passenger cancelled trip to ${booking.destination.name}.`,
          kind: 'booking',
          relatedBookingId: booking.id,
        });
        hub.sendToUser(booking.riderId, 'booking:updated', enriched);
      }
      store.save();
      hub.sendToUser(booking.passengerId, 'booking:updated', enriched);
      hub.sendToRole('rider', 'booking:updated', enriched);
      hub.sendToRole('admin', 'booking:updated', enriched);

      res.json(enriched);
    },
  );

  router.post(
    '/bookings/:id/pay',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking || booking.passengerId !== req.auth!.userId) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }
      if (booking.paymentStatus === 'paid') {
        res.status(400).json({ error: 'Booking is already paid.' });
        return;
      }
      if (booking.status === 'cancelled') {
        res.status(400).json({ error: 'Cannot pay for a cancelled booking.' });
        return;
      }

      const method: PaymentMethod =
        req.body?.method === 'ewallet' || req.body?.method === 'gateway'
          ? req.body.method
          : 'cash';
      const now = new Date().toISOString();
      const amount = booking.finalFare;

      if (method === 'ewallet') {
        const passenger = state.passengers.find((p) => p.userId === req.auth!.userId);
        if (!passenger || passenger.walletBalance < amount) {
          res.status(400).json({
            error: `Insufficient E-Wallet balance (₱${(passenger?.walletBalance ?? 0).toFixed(2)}).`,
          });
          return;
        }
        passenger.walletBalance = roundCurrency(passenger.walletBalance - amount);
        booking.paymentMethod = 'ewallet';
        booking.paymentStatus = 'paid';
        booking.updatedAt = now;

        const payment: PaymentRecord = {
          id: store.createId('pay'),
          bookingId: booking.id,
          userId: req.auth!.userId,
          type: 'trip_payment',
          method: 'ewallet',
          amount,
          status: 'paid',
          receiptNumber: `RCP-${crypto.randomInt(100000, 999999)}`,
          createdAt: now,
          confirmedAt: now,
        };
        state.payments.unshift(payment);
        state.transactions.unshift(
          {
            id: store.createId('tx'),
            paymentId: payment.id,
            bookingId: booking.id,
            userId: booking.passengerId,
            riderId: booking.riderId,
            direction: 'debit',
            category: 'fare',
            amount,
            description: `E-Wallet fare: ${booking.pickup.name} → ${booking.destination.name}`,
            createdAt: now,
          },
          {
            id: store.createId('tx'),
            paymentId: payment.id,
            bookingId: booking.id,
            userId: booking.riderId ?? booking.passengerId,
            riderId: booking.riderId,
            direction: 'credit',
            category: 'rider_payout',
            amount: booking.fareBreakdown.riderNetEarnings,
            description: `Net rider payout for ${booking.id}`,
            createdAt: now,
          },
          {
            id: store.createId('tx'),
            paymentId: payment.id,
            bookingId: booking.id,
            userId: booking.riderId ?? booking.passengerId,
            riderId: booking.riderId,
            direction: 'debit',
            category: 'commission',
            amount: booking.fareBreakdown.platformCommission,
            description: `Platform commission (${state.fareRule.platformCommissionPct}%)`,
            createdAt: now,
          },
        );
        store.save();
        const enriched = store.enrichBooking(booking);
        hub.sendToUser(booking.passengerId, 'booking:updated', enriched);
        hub.sendToRole('admin', 'booking:updated', enriched);
        res.json({ payment, booking: enriched, walletBalance: passenger.walletBalance });
        return;
      }

      if (method === 'gateway') {
        const sessionId = `gw_sess_${crypto.randomBytes(6).toString('hex')}`;
        booking.paymentMethod = 'gateway';
        booking.paymentStatus = 'pending_gateway';
        booking.updatedAt = now;

        const payment: PaymentRecord = {
          id: store.createId('pay'),
          bookingId: booking.id,
          userId: req.auth!.userId,
          type: 'trip_payment',
          method: 'gateway',
          amount,
          status: 'pending_gateway',
          gatewaySessionId: sessionId,
          receiptNumber: `RCP-${crypto.randomInt(100000, 999999)}`,
          createdAt: now,
        };
        state.payments.unshift(payment);
        store.save();
        res.status(202).json({
          requiresGatewayConfirmation: true,
          payment,
          booking: store.enrichBooking(booking),
        });
        return;
      }

      // Cash method: recorded as unpaid until rider confirms collection upon completion
      booking.paymentMethod = 'cash';
      booking.paymentStatus = 'unpaid';
      booking.updatedAt = now;
      store.save();
      res.json({ booking: store.enrichBooking(booking) });
    },
  );

  // ==================== 1-TAP PAYMONGO GCASH CHECKOUT (MOBILE-GAME STYLE) ====================

  function resolvePublicOrigin(req: Request): string {
    const envUrl = process.env.PUBLIC_APP_URL?.trim();
    if (envUrl) return envUrl.replace(/\/+$/, '');
    const proto =
      (req.headers['x-forwarded-proto'] as string | undefined)?.split(',')[0]?.trim() ||
      req.protocol ||
      'https';
    const host =
      (req.headers['x-forwarded-host'] as string | undefined)?.split(',')[0]?.trim() ||
      req.get('host') ||
      'tagoal1rides-production.up.railway.app';
    return `${proto}://${host}`;
  }

  /**
   * Atomically and idempotently applies a verified PayMongo GCash Checkout status
   * to a PaymentRecord & Passenger E-Wallet. Guarantees each paid GCash transaction
   * can NEVER be credited twice, and low-funds / failed / cancelled attempts credit ₱0.
   */
  function applyPayMongoVerification(
    payment: PaymentRecord,
    verification: PayMongoSessionVerification,
  ) {
    const state = store.getState();
    const passenger = state.passengers.find((p) => p.userId === payment.userId);
    const user = store.findUserById(payment.userId);
    const now = new Date().toISOString();

    if (payment.status === 'paid') {
      return {
        status: 'paid' as const,
        credited: true,
        alreadySettled: true,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
        message: `GCash payment of ₱${payment.amount.toFixed(2)} is already confirmed and credited.`,
      };
    }

    if (verification.status === 'paid') {
      const creditedAmount = roundCurrency(
        verification.paidAmountPhp && verification.paidAmountPhp > 0
          ? verification.paidAmountPhp
          : payment.amount,
      );
      payment.status = 'paid';
      payment.amount = creditedAmount;
      payment.verifiedAmount = creditedAmount;
      payment.gatewayReference =
        verification.gatewayPaymentId ?? payment.gatewaySessionId ?? payment.receiptNumber;
      payment.verificationMethod = 'paymongo_gcash';
      payment.verifiedBy = 'GCash Direct (PayMongo)';
      payment.verificationSummary = `Guaranteed real-time GCash payment confirmed (${payment.gatewayReference}).`;
      payment.rejectionReason = undefined;
      payment.failureCode = undefined;
      payment.confirmedAt = now;

      if (passenger) {
        passenger.walletBalance = roundCurrency(
          passenger.walletBalance + creditedAmount,
        );
      }

      state.transactions.unshift({
        id: store.createId('tx'),
        paymentId: payment.id,
        bookingId: null,
        userId: payment.userId,
        riderId: null,
        direction: 'credit',
        category: 'topup',
        amount: creditedAmount,
        description: `GCash Direct Top-Up (${payment.receiptNumber})`,
        createdAt: now,
      });

      store.addNotification({
        userId: payment.userId,
        title: 'GCash Top-Up Successful!',
        message: `Confirmed ₱${creditedAmount.toFixed(2)} via GCash. Your new wallet balance is ₱${(passenger?.walletBalance ?? 0).toFixed(2)}.`,
        kind: 'payment',
      });
      store.addAuditLog({
        actorId: payment.userId,
        actorName: user?.fullName ?? payment.userId,
        actorRole: 'passenger',
        action: 'GCASH_CHECKOUT_PAID',
        targetType: 'payment',
        targetId: payment.id,
        details: `Confirmed live GCash Checkout ₱${creditedAmount.toFixed(2)} (${payment.gatewayReference}) for ${user?.fullName ?? payment.userId}.`,
      });
      store.save();

      const livePayload = {
        userId: payment.userId,
        decision: 'approved',
        creditedAmount,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
      };
      hub.sendToUser(payment.userId, 'wallet:updated', livePayload);
      hub.sendToRole('admin', 'wallet:updated', livePayload);

      return {
        status: 'paid' as const,
        credited: true,
        alreadySettled: false,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
        message: `GCash payment successful! ₱${creditedAmount.toFixed(2)} has been added to your E-Wallet.`,
      };
    }

    if (verification.status === 'failed') {
      const reason =
        verification.failureReason ||
        mapGcashFailureReason(verification.failureCode);
      const changed = payment.status !== 'failed';
      payment.status = 'failed';
      payment.failureCode = verification.failureCode || 'insufficient_funds';
      payment.rejectionReason = reason;
      payment.verificationMethod = 'paymongo_gcash';
      payment.verifiedBy = 'GCash Direct (PayMongo)';
      payment.verificationSummary = reason;
      payment.confirmedAt = now;

      if (changed) {
        store.addNotification({
          userId: payment.userId,
          title: 'GCash Top-Up Failed',
          message: reason,
          kind: 'payment',
        });
        store.addAuditLog({
          actorId: payment.userId,
          actorName: user?.fullName ?? payment.userId,
          actorRole: 'passenger',
          action: 'GCASH_CHECKOUT_FAILED',
          targetType: 'payment',
          targetId: payment.id,
          details: `GCash Checkout ₱${payment.amount.toFixed(2)} failed (${payment.failureCode}): ${reason}`,
        });
        store.save();

        const failPayload = {
          userId: payment.userId,
          decision: 'failed',
          failureCode: payment.failureCode,
          rejectionReason: reason,
          walletBalance: passenger?.walletBalance ?? 0,
          payment,
        };
        hub.sendToUser(payment.userId, 'wallet:updated', failPayload);
        hub.sendToRole('admin', 'wallet:updated', failPayload);
      }

      return {
        status: 'failed' as const,
        credited: false,
        alreadySettled: !changed,
        failureCode: payment.failureCode,
        failureReason: reason,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
        message: reason,
      };
    }

    if (verification.status === 'cancelled') {
      const reason =
        verification.failureReason ||
        'GCash top-up was cancelled or not completed. No amount was added.';
      const changed = payment.status !== 'cancelled';
      payment.status = 'cancelled';
      payment.failureCode = 'cancelled';
      payment.rejectionReason = reason;
      payment.confirmedAt = now;

      if (changed) {
        store.save();
        const cancelPayload = {
          userId: payment.userId,
          decision: 'cancelled',
          rejectionReason: reason,
          walletBalance: passenger?.walletBalance ?? 0,
          payment,
        };
        hub.sendToUser(payment.userId, 'wallet:updated', cancelPayload);
      }

      return {
        status: 'cancelled' as const,
        credited: false,
        alreadySettled: !changed,
        failureReason: reason,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
        message: reason,
      };
    }

    return {
      status: 'pending_gateway' as const,
      credited: false,
      alreadySettled: false,
      walletBalance: passenger?.walletBalance ?? 0,
      payment,
      message: 'Waiting for you to confirm payment inside GCash...',
    };
  }

  function renderGcashReturnHtml(opts: {
    title: string;
    subtitle: string;
    badge: string;
    accent: string;
    amountText: string;
    receiptNumber: string;
  }) {
    const esc = (s: string) =>
      s
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
    return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>${esc(opts.title)} · Tagoloan Rides</title>
  <style>
    body { margin:0; font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif; background:#0F0626; color:#F8FAFC; min-height:100vh; display:flex; align-items:center; justify-content:center; padding:20px; }
    .card { width:100%; max-width:420px; background:#1A1038; border:1px solid rgba(255,255,255,0.12); border-radius:24px; padding:28px 22px; text-align:center; box-shadow:0 24px 60px rgba(0,0,0,0.45); }
    .pill { display:inline-block; padding:6px 14px; border-radius:999px; font-size:12px; font-weight:800; letter-spacing:0.6px; background:${opts.accent}22; color:${opts.accent}; border:1px solid ${opts.accent}55; margin-bottom:14px; }
    h1 { margin:0 0 8px; font-size:22px; }
    .amt { font-size:32px; font-weight:900; color:${opts.accent}; margin:10px 0; }
    p { margin:0 0 18px; color:#CBD5E1; font-size:14px; line-height:1.5; }
    .ref { font-family:ui-monospace,monospace; font-size:12px; color:#94A3B8; margin-bottom:20px; }
    .btn { display:block; width:100%; padding:14px; border-radius:14px; border:none; background:#007DFE; color:#fff; font-weight:800; font-size:15px; cursor:pointer; text-decoration:none; }
  </style>
</head>
<body>
  <div class="card">
    <div class="pill">${esc(opts.badge)}</div>
    <h1>${esc(opts.title)}</h1>
    <div class="amt">${esc(opts.amountText)}</div>
    <p>${esc(opts.subtitle)}</p>
    <div class="ref">Receipt: ${esc(opts.receiptNumber)}</div>
    <button class="btn" onclick="window.close();">Return to Tagoloan Rides App</button>
  </div>
</body>
</html>`;
  }

  router.get('/payments/gcash/status', requireAuth, (req, res) => {
    const status = getPayMongoStatus();
    res.json({
      ...status,
      webhookUrl: `${resolvePublicOrigin(req)}/api/webhooks/paymongo`,
    });
  });

  router.post(
    '/wallet/gcash-checkout',
    requireAuth,
    requireRole(['passenger']),
    async (req: AuthedRequest, res) => {
      const state = store.getState();
      const user = store.findUserById(req.auth!.userId);
      const amount = roundCurrency(Number(req.body?.amount));
      if (!Number.isFinite(amount) || amount < 20 || amount > 10000) {
        res.status(400).json({
          error: 'GCash top-up amount must be between ₱20.00 and ₱10,000.00.',
        });
        return;
      }

      const gatewayStatus = getPayMongoStatus();
      if (!gatewayStatus.configured) {
        res.status(503).json({
          error:
            'GCash online top-up is temporarily unavailable. Please try again shortly or use Cash for your ride.',
          gatewayConfigured: false,
        });
        return;
      }

      const paymentId = store.createId('pay');
      const receiptNumber = `RCP-GCASH-${crypto.randomInt(10000, 99999)}`;
      const now = new Date().toISOString();

      try {
        const session = await createGcashCheckoutSession({
          amountPhp: amount,
          receiptNumber,
          paymentId,
          userId: req.auth!.userId,
          customerName: user?.fullName ?? 'Tagoloan Rides Passenger',
          customerEmail: user?.email ?? '',
          customerPhone: user?.phone ?? '',
          publicBaseUrl: resolvePublicOrigin(req),
        });

        const payment: PaymentRecord = {
          id: paymentId,
          bookingId: null,
          userId: req.auth!.userId,
          type: 'wallet_topup',
          method: 'gateway',
          amount,
          status: 'pending_gateway',
          gatewaySessionId: session.checkoutSessionId,
          checkoutUrl: session.checkoutUrl,
          gcashSenderName: user?.fullName ?? 'Passenger',
          gcashSenderNumber: user?.phone ?? undefined,
          verificationMethod: 'paymongo_gcash',
          receiptNumber,
          createdAt: now,
        };
        state.payments.unshift(payment);
        store.addAuditLog({
          actorId: req.auth!.userId,
          actorName: user?.fullName ?? req.auth!.userId,
          actorRole: 'passenger',
          action: 'GCASH_CHECKOUT_STARTED',
          targetType: 'payment',
          targetId: payment.id,
          details: `Started 1-Tap GCash Checkout for ₱${amount.toFixed(2)} (mode=${session.mode}, session=${session.checkoutSessionId}).`,
        });
        store.save();

        res.status(201).json({
          payment,
          checkoutSessionId: session.checkoutSessionId,
          checkoutUrl: session.checkoutUrl,
          mode: session.mode,
          message:
            'Opening GCash Checkout... Confirm with your GCash MPIN & OTP to credit your wallet instantly.',
        });
      } catch (err) {
        res.status(502).json({
          error:
            err instanceof Error
              ? err.message
              : 'Unable to reach GCash Checkout right now. Please try again.',
        });
      }
    },
  );

  router.get('/wallet/topup/:id/verify', requireAuth, async (req: AuthedRequest, res) => {
    const state = store.getState();
    const payment = state.payments.find(
      (p) =>
        p.id === req.params.id &&
        p.type === 'wallet_topup' &&
        (p.userId === req.auth!.userId || req.auth!.role === 'admin'),
    );
    if (!payment) {
      res.status(404).json({ error: 'GCash top-up session not found.' });
      return;
    }

    if (
      payment.status === 'paid' ||
      payment.status === 'failed' ||
      payment.status === 'cancelled' ||
      payment.status === 'rejected'
    ) {
      const passenger = state.passengers.find((p) => p.userId === payment.userId);
      res.json({
        status: payment.status,
        credited: payment.status === 'paid',
        failureCode: payment.failureCode,
        failureReason: payment.rejectionReason,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
        message:
          payment.status === 'paid'
            ? `GCash payment confirmed! ₱${payment.amount.toFixed(2)} credited.`
            : payment.rejectionReason || `Top-up status: ${payment.status}`,
      });
      return;
    }

    if (!payment.gatewaySessionId) {
      res.status(400).json({ error: 'No active GCash checkout session found.' });
      return;
    }

    const verification = await retrieveGcashCheckoutSession(payment.gatewaySessionId);
    const settled = applyPayMongoVerification(payment, verification);
    res.json(settled);
  });

  router.post(
    '/wallet/topup/:id/cancel',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const payment = state.payments.find(
        (p) =>
          p.id === req.params.id &&
          p.type === 'wallet_topup' &&
          p.userId === req.auth!.userId,
      );
      if (!payment) {
        res.status(404).json({ error: 'GCash top-up session not found.' });
        return;
      }
      if (payment.status === 'paid') {
        res.status(400).json({ error: 'This top-up is already paid and credited.' });
        return;
      }
      const settled = applyPayMongoVerification(payment, {
        status: 'cancelled',
        failureCode: 'user_cancelled',
        failureReason: 'Top-up was cancelled before payment completed. No amount was added.',
      });
      res.json(settled);
    },
  );

  // Public GCash Checkout browser return URLs (verifies live status server-side immediately!)
  router.get('/payments/paymongo/return', async (req, res) => {
    const paymentId = typeof req.query.paymentId === 'string' ? req.query.paymentId : '';
    const payment = store
      .getState()
      .payments.find((p) => p.id === paymentId && p.type === 'wallet_topup');
    if (!payment) {
      res.status(404).send(
        renderGcashReturnHtml({
          title: 'Payment Session Not Found',
          subtitle: 'Return to Tagoloan Rides and check your Wallet balance.',
          badge: 'TAGOLOAN RIDES',
          accent: '#64748B',
          amountText: '₱0.00',
          receiptNumber: 'N/A',
        }),
      );
      return;
    }

    let settled =
      payment.status === 'paid'
        ? applyPayMongoVerification(payment, { status: 'paid', paidAmountPhp: payment.amount })
        : payment.gatewaySessionId
          ? applyPayMongoVerification(
              payment,
              await retrieveGcashCheckoutSession(payment.gatewaySessionId),
            )
          : applyPayMongoVerification(payment, { status: 'pending' });

    if (settled.status === 'paid') {
      res.send(
        renderGcashReturnHtml({
          title: 'GCash Payment Successful!',
          subtitle:
            'Your real GCash transaction is confirmed and your Tagoloan Rides E-Wallet has been updated automatically.',
          badge: 'VERIFIED & CREDITED',
          accent: '#10B981',
          amountText: `+₱${payment.amount.toFixed(2)}`,
          receiptNumber: payment.receiptNumber,
        }),
      );
      return;
    }

    if (settled.status === 'failed') {
      res.send(
        renderGcashReturnHtml({
          title: 'GCash Payment Failed',
          subtitle:
            settled.failureReason ||
            'Insufficient GCash funds or transaction declined. No amount was added to your wallet.',
          badge: 'PAYMENT FAILED · ₱0 ADDED',
          accent: '#EF4444',
          amountText: `₱${payment.amount.toFixed(2)}`,
          receiptNumber: payment.receiptNumber,
        }),
      );
      return;
    }

    res.send(
      renderGcashReturnHtml({
        title: 'Confirming GCash Transaction...',
        subtitle:
          'Return to the Tagoloan Rides app — your wallet will update automatically as soon as GCash confirms your payment.',
        badge: 'VERIFYING WITH GCASH',
        accent: '#007DFE',
        amountText: `₱${payment.amount.toFixed(2)}`,
        receiptNumber: payment.receiptNumber,
      }),
    );
  });

  router.get('/payments/paymongo/cancel', (req, res) => {
    const paymentId = typeof req.query.paymentId === 'string' ? req.query.paymentId : '';
    const payment = store
      .getState()
      .payments.find((p) => p.id === paymentId && p.type === 'wallet_topup');
    if (payment && payment.status !== 'paid') {
      applyPayMongoVerification(payment, {
        status: 'cancelled',
        failureCode: 'cancelled_in_gcash',
        failureReason: 'Top-up was cancelled inside GCash. No amount was deducted or added.',
      });
    }
    res.send(
      renderGcashReturnHtml({
        title: 'GCash Top-Up Cancelled',
        subtitle: 'You cancelled the payment before completing it. No amount was added to your wallet.',
        badge: 'CANCELLED · NOT REQUESTED',
        accent: '#F59E0B',
        amountText: payment ? `₱${payment.amount.toFixed(2)}` : '₱0.00',
        receiptNumber: payment?.receiptNumber ?? 'N/A',
      }),
    );
  });

  // Real-time Server-to-Server PayMongo Webhook (instant guaranteed settlement even if user closes browser!)
  router.post('/webhooks/paymongo', async (req, res) => {
    const rawBody =
      (req as Request & { rawBody?: string }).rawBody ?? JSON.stringify(req.body ?? {});
    const sigHeader = req.header('paymongo-signature') || req.header('Paymongo-Signature');
    if (!verifyPayMongoWebhookSignature(rawBody, sigHeader)) {
      res.status(401).json({ error: 'Invalid PayMongo webhook signature.' });
      return;
    }

    const eventAttrs = req.body?.data?.attributes;
    const eventType: string = String(eventAttrs?.type ?? '');
    const resource = eventAttrs?.data;
    const resAttrs = resource?.attributes ?? {};
    const meta = resAttrs?.metadata ?? {};

    const state = store.getState();
    const paymentId = typeof meta.paymentId === 'string' ? meta.paymentId : '';
    const sessionId = typeof resource?.id === 'string' ? resource.id : '';
    const payment = state.payments.find(
      (p) =>
        p.type === 'wallet_topup' &&
        ((paymentId && p.id === paymentId) ||
          (sessionId && p.gatewaySessionId === sessionId)),
    );

    if (!payment) {
      res.status(200).json({ received: true, matched: false });
      return;
    }

    if (eventType === 'checkout_session.payment.paid' || eventType === 'payment.paid') {
      // If PAYMONGO_WEBHOOK_SECRET is not set, double-verify live with PayMongo API so forged webhooks can NEVER credit!
      if (!getPayMongoStatus().webhookSecured && payment.gatewaySessionId) {
        const liveCheck = await retrieveGcashCheckoutSession(payment.gatewaySessionId);
        applyPayMongoVerification(payment, liveCheck);
      } else {
        const paymentsArr = Array.isArray(resAttrs.payments) ? resAttrs.payments : [];
        const centavos = Number(
          paymentsArr[0]?.attributes?.amount ?? resAttrs.amount ?? payment.amount * 100,
        );
        applyPayMongoVerification(payment, {
          status: 'paid',
          paidAmountPhp: Math.round((centavos / 100) * 100) / 100,
          gatewayPaymentId: paymentsArr[0]?.id ?? resource?.id,
        });
      }
      res.status(200).json({ received: true, matched: true, status: payment.status });
      return;
    }

    if (eventType === 'payment.failed' || eventType === 'checkout_session.payment.failed') {
      const code = String(
        resAttrs.failed_code ??
          resAttrs.last_payment_error?.sub_code ??
          resAttrs.last_payment_error?.code ??
          'insufficient_funds',
      );
      const msg = String(
        resAttrs.failed_message ??
          resAttrs.last_payment_error?.failed_message ??
          resAttrs.last_payment_error?.detail ??
          '',
      );
      applyPayMongoVerification(payment, {
        status: 'failed',
        failureCode: code,
        failureReason: mapGcashFailureReason(code, msg),
      });
      res.status(200).json({ received: true, matched: true, status: payment.status });
      return;
    }

    res.status(200).json({ received: true, eventType });
  });

  router.post(
    '/wallet/topup',
    requireAuth,
    requireRole(['passenger']),
    async (req: AuthedRequest, res) => {
      const state = store.getState();
      const passenger = state.passengers.find((p) => p.userId === req.auth!.userId);
      const user = store.findUserById(req.auth!.userId);
      const amount = roundCurrency(Number(req.body?.amount));
      if (!Number.isFinite(amount) || amount < 20 || amount > 10000) {
        res.status(400).json({
          error: 'GCash top-up amount must be between ₱20.00 and ₱10,000.00.',
        });
        return;
      }

      const rawRef =
        typeof req.body?.gcashReferenceNumber === 'string'
          ? req.body.gcashReferenceNumber.replace(/\s+/g, '').trim()
          : '';
      if (!/^\d{9,16}$/.test(rawRef)) {
        res.status(400).json({
          error:
            'Please enter the valid numeric GCash Reference Number (9–16 digits from your real GCash receipt).',
        });
        return;
      }

      const proofImageUrl =
        typeof req.body?.proofImageUrl === 'string' ? req.body.proofImageUrl.trim() : '';
      if (!proofImageUrl) {
        res.status(400).json({
          error:
            'A clear GCash receipt screenshot is required so the system can scan and verify your payment.',
        });
        return;
      }

      const senderName =
        typeof req.body?.gcashSenderName === 'string' && req.body.gcashSenderName.trim()
          ? req.body.gcashSenderName.trim().slice(0, 80)
          : (user?.fullName ?? 'Passenger');
      const rawSenderNum =
        typeof req.body?.gcashSenderNumber === 'string'
          ? req.body.gcashSenderNumber.trim()
          : '';
      const senderNumber = rawSenderNum
        ? normalizeElevenDigitPhone(rawSenderNum)
        : (user?.phone ?? '');
      if (rawSenderNum && !senderNumber) {
        res.status(400).json({
          error: 'Sender GCash mobile number must be exactly 11 digits (e.g. 09171234567).',
        });
        return;
      }

      // Automated real-time GCash receipt scanner (no Admin manual wait required!)
      const verification = await verifyGcashReceiptProof({
        proofImageUrl,
        claimedAmount: amount,
        claimedReferenceNumber: rawRef,
        officialMerchant: state.systemSettings.gcashMerchant,
        existingPayments: state.payments,
      });

      const now = new Date().toISOString();

      if (!verification.verified) {
        // Record failed automated audit entry without crediting a single centavo
        if (verification.httpStatus === 422) {
          const rejectedPayment: PaymentRecord = {
            id: store.createId('pay'),
            bookingId: null,
            userId: req.auth!.userId,
            type: 'wallet_topup',
            method: 'gateway',
            amount,
            status: 'rejected',
            gatewaySessionId: `gcash_auto_${crypto.randomBytes(6).toString('hex')}`,
            gatewayReference: `GCASH-${rawRef}`,
            gcashReferenceNumber: rawRef,
            gcashSenderName: senderName,
            gcashSenderNumber: senderNumber || undefined,
            proofImageUrl,
            proofImageHash: verification.proofImageHash,
            verificationMethod: verification.method,
            verificationSummary: verification.summary,
            verifiedBy: 'Automated GCash Verifier',
            rejectionReason: verification.reasons.join(' '),
            receiptNumber: `RCP-GCASH-${crypto.randomInt(10000, 99999)}`,
            createdAt: now,
            confirmedAt: now,
          };
          state.payments.unshift(rejectedPayment);
          store.addAuditLog({
            actorId: req.auth!.userId,
            actorName: user?.fullName ?? req.auth!.userId,
            actorRole: 'passenger',
            action: 'GCASH_TOPUP_AUTO_REJECTED',
            targetType: 'payment',
            targetId: rejectedPayment.id,
            details: `Auto-rejected ₱${amount.toFixed(2)} (Ref #${rawRef}): ${verification.reasons.join(' ')}`,
          });
          store.save();
          hub.sendToRole('admin', 'wallet:updated', {
            userId: req.auth!.userId,
            decision: 'rejected',
            payment: rejectedPayment,
          });
        }

        res.status(verification.httpStatus).json({
          error: verification.reasons.join(' '),
          reasons: verification.reasons,
          credited: false,
          pendingVerification: false,
          walletBalance: passenger?.walletBalance ?? 0,
        });
        return;
      }

      // ALL automated legitimacy checks passed -> credit immediately in real time!
      const verifiedAmount = roundCurrency(verification.extractedAmount ?? amount);
      const payment: PaymentRecord = {
        id: store.createId('pay'),
        bookingId: null,
        userId: req.auth!.userId,
        type: 'wallet_topup',
        method: 'gateway',
        amount: verifiedAmount,
        status: 'paid',
        gatewaySessionId: `gcash_auto_${crypto.randomBytes(6).toString('hex')}`,
        gatewayReference: `GCASH-${rawRef}`,
        gcashReferenceNumber: rawRef,
        gcashSenderName: senderName,
        gcashSenderNumber: senderNumber || undefined,
        proofImageUrl,
        proofImageHash: verification.proofImageHash,
        verificationMethod: verification.method,
        verificationSummary: verification.summary,
        verifiedAmount,
        verifiedBy: 'Automated GCash Verifier',
        receiptNumber: `RCP-GCASH-${crypto.randomInt(10000, 99999)}`,
        createdAt: now,
        confirmedAt: now,
      };
      state.payments.unshift(payment);

      if (passenger) {
        passenger.walletBalance = roundCurrency(
          passenger.walletBalance + verifiedAmount,
        );
      }

      state.transactions.unshift({
        id: store.createId('tx'),
        paymentId: payment.id,
        bookingId: null,
        userId: req.auth!.userId,
        riderId: null,
        direction: 'credit',
        category: 'topup',
        amount: verifiedAmount,
        description: `Auto-Verified GCash Top-Up (Ref #${rawRef})`,
        createdAt: now,
      });

      store.addNotification({
        userId: req.auth!.userId,
        title: 'GCash Top-Up Verified & Credited!',
        message: `System verified ₱${verifiedAmount.toFixed(2)} (GCash Ref #${rawRef}). Your new wallet balance is ₱${(passenger?.walletBalance ?? 0).toFixed(2)}.`,
        kind: 'payment',
      });
      store.addAuditLog({
        actorId: req.auth!.userId,
        actorName: user?.fullName ?? req.auth!.userId,
        actorRole: 'passenger',
        action: 'GCASH_TOPUP_AUTO_VERIFIED',
        targetType: 'payment',
        targetId: payment.id,
        details: `${verification.summary} Credited ₱${verifiedAmount.toFixed(2)} to ${user?.fullName ?? req.auth!.userId}.`,
      });
      store.save();

      const livePayload = {
        userId: req.auth!.userId,
        decision: 'approved',
        creditedAmount: verifiedAmount,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
      };
      hub.sendToUser(req.auth!.userId, 'wallet:updated', livePayload);
      hub.sendToRole('admin', 'wallet:updated', livePayload);

      res.status(201).json({
        requiresGatewayConfirmation: false,
        pendingVerification: false,
        credited: true,
        payment,
        walletBalance: passenger?.walletBalance ?? 0,
        verificationMethod: verification.method,
        message: `GCash receipt verified automatically! ₱${verifiedAmount.toFixed(2)} has been credited to your E-Wallet.`,
      });
    },
  );

  router.post(
    '/admin/wallet/topups/:id/review',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const payment = state.payments.find(
        (p) => p.id === req.params.id && p.type === 'wallet_topup',
      );
      if (!payment) {
        res.status(404).json({ error: 'GCash top-up request not found.' });
        return;
      }
      if (payment.status === 'paid') {
        res.status(400).json({ error: 'This GCash top-up has already been verified and credited.' });
        return;
      }
      if (payment.status === 'rejected') {
        res.status(400).json({ error: 'This GCash top-up was already rejected.' });
        return;
      }

      const decision = req.body?.decision === 'approved' ? 'approved' : req.body?.decision === 'rejected' ? 'rejected' : '';
      if (!decision) {
        res.status(400).json({ error: 'Decision must be "approved" or "rejected".' });
        return;
      }

      const admin = store.findUserById(req.auth!.userId)!;
      const passenger = state.passengers.find((p) => p.userId === payment.userId);
      const passengerUser = store.findUserById(payment.userId);
      const notes = typeof req.body?.notes === 'string' ? req.body.notes.trim() : '';
      const now = new Date().toISOString();

      if (decision === 'approved') {
        const verifiedAmtRaw = Number(req.body?.verifiedAmount);
        const creditedAmount =
          Number.isFinite(verifiedAmtRaw) && verifiedAmtRaw >= 1 && verifiedAmtRaw <= 10000
            ? roundCurrency(verifiedAmtRaw)
            : payment.amount;

        payment.status = 'paid';
        payment.amount = creditedAmount;
        payment.verifiedAmount = creditedAmount;
        payment.verifiedBy = admin.fullName;
        payment.confirmedAt = now;
        payment.rejectionReason = undefined;

        if (passenger) {
          passenger.walletBalance = roundCurrency(passenger.walletBalance + creditedAmount);
        }
        state.transactions.unshift({
          id: store.createId('tx'),
          paymentId: payment.id,
          bookingId: null,
          userId: payment.userId,
          riderId: null,
          direction: 'credit',
          category: 'topup',
          amount: creditedAmount,
          description: `Verified GCash Top-Up (Ref #${payment.gcashReferenceNumber ?? payment.gatewayReference ?? payment.receiptNumber})`,
          createdAt: now,
        });

        store.addNotification({
          userId: payment.userId,
          title: 'GCash Top-Up Verified & Credited!',
          message: `Confirmed ₱${creditedAmount.toFixed(2)} (GCash Ref #${payment.gcashReferenceNumber ?? payment.receiptNumber}). Your new wallet balance is ₱${(passenger?.walletBalance ?? 0).toFixed(2)}.`,
          kind: 'payment',
        });
        store.addAuditLog({
          actorId: admin.id,
          actorName: admin.fullName,
          actorRole: 'admin',
          action: 'GCASH_TOPUP_VERIFIED',
          targetType: 'payment',
          targetId: payment.id,
          details: `Verified real GCash receipt (Ref #${payment.gcashReferenceNumber ?? 'N/A'}) and credited ₱${creditedAmount.toFixed(2)} to ${passengerUser?.fullName ?? payment.userId}.`,
        });
        store.save();

        const livePayload = {
          userId: payment.userId,
          decision: 'approved',
          creditedAmount,
          walletBalance: passenger?.walletBalance ?? 0,
          payment,
        };
        hub.sendToUser(payment.userId, 'wallet:updated', livePayload);
        hub.sendToRole('admin', 'wallet:updated', livePayload);
        res.json(livePayload);
        return;
      }

      payment.status = 'rejected';
      payment.verifiedBy = admin.fullName;
      payment.rejectionReason =
        notes || 'Real GCash transfer could not be confirmed in the receiving account.';
      payment.confirmedAt = now;

      store.addNotification({
        userId: payment.userId,
        title: 'GCash Top-Up Not Confirmed',
        message: `Your ₱${payment.amount.toFixed(2)} GCash top-up (Ref #${payment.gcashReferenceNumber ?? payment.receiptNumber}) was rejected: ${payment.rejectionReason}`,
        kind: 'payment',
      });
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'GCASH_TOPUP_REJECTED',
        targetType: 'payment',
        targetId: payment.id,
        details: `Rejected GCash top-up ₱${payment.amount.toFixed(2)} (Ref #${payment.gcashReferenceNumber ?? 'N/A'}) for ${passengerUser?.fullName ?? payment.userId}: ${payment.rejectionReason}`,
      });
      store.save();

      const rejectPayload = {
        userId: payment.userId,
        decision: 'rejected',
        rejectionReason: payment.rejectionReason,
        walletBalance: passenger?.walletBalance ?? 0,
        payment,
      };
      hub.sendToUser(payment.userId, 'wallet:updated', rejectPayload);
      hub.sendToRole('admin', 'wallet:updated', rejectPayload);
      res.json(rejectPayload);
    },
  );

  router.post('/payments/:id/confirm-gateway', requireAuth, (req: AuthedRequest, res) => {
    const state = store.getState();
    const payment = state.payments.find((p) => p.id === req.params.id);
    if (!payment || (payment.userId !== req.auth!.userId && req.auth!.role !== 'admin')) {
      res.status(404).json({ error: 'Payment session not found.' });
      return;
    }
    if (payment.type === 'wallet_topup' && req.auth!.role !== 'admin') {
      res.status(403).json({
        error:
          'Self-confirming wallet top-ups is disabled. Only verified real GCash transfers confirmed by an administrator can credit your wallet.',
      });
      return;
    }
    if (payment.status === 'paid') {
      res.status(400).json({ error: 'Payment already confirmed.' });
      return;
    }
    const { gatewayReference, authorizationCode } = req.body ?? {};
    if (
      typeof gatewayReference !== 'string' ||
      gatewayReference.trim().length < 6 ||
      typeof authorizationCode !== 'string' ||
      authorizationCode.trim().length < 4
    ) {
      res.status(400).json({
        error:
          'Gateway verification failed: valid gateway reference and authorization code are required.',
      });
      return;
    }

    const now = new Date().toISOString();
    payment.status = 'paid';
    payment.gatewayReference = gatewayReference.trim();
    payment.confirmedAt = now;

    if (payment.type === 'wallet_topup') {
      const passenger = state.passengers.find((p) => p.userId === payment.userId);
      if (passenger) {
        passenger.walletBalance = roundCurrency(passenger.walletBalance + payment.amount);
      }
      state.transactions.unshift({
        id: store.createId('tx'),
        paymentId: payment.id,
        bookingId: null,
        userId: payment.userId,
        riderId: null,
        direction: 'credit',
        category: 'topup',
        amount: payment.amount,
        description: `Verified gateway top-up (${payment.gatewayReference})`,
        createdAt: now,
      });
      store.save();
      res.json({ payment, walletBalance: passenger?.walletBalance ?? 0 });
      return;
    }

    const booking = state.bookings.find((b) => b.id === payment.bookingId);
    if (booking) {
      booking.paymentStatus = 'paid';
      booking.updatedAt = now;
      state.transactions.unshift(
        {
          id: store.createId('tx'),
          paymentId: payment.id,
          bookingId: booking.id,
          userId: booking.passengerId,
          riderId: booking.riderId,
          direction: 'debit',
          category: 'fare',
          amount: payment.amount,
          description: `Verified gateway payment (${payment.gatewayReference})`,
          createdAt: now,
        },
        {
          id: store.createId('tx'),
          paymentId: payment.id,
          bookingId: booking.id,
          userId: booking.riderId ?? booking.passengerId,
          riderId: booking.riderId,
          direction: 'credit',
          category: 'rider_payout',
          amount: booking.fareBreakdown.riderNetEarnings,
          description: `Net rider payout for ${booking.id}`,
          createdAt: now,
        },
        {
          id: store.createId('tx'),
          paymentId: payment.id,
          bookingId: booking.id,
          userId: booking.riderId ?? booking.passengerId,
          riderId: booking.riderId,
          direction: 'debit',
          category: 'commission',
          amount: booking.fareBreakdown.platformCommission,
          description: `Platform commission (${state.fareRule.platformCommissionPct}%)`,
          createdAt: now,
        },
      );
      hub.sendToUser(booking.passengerId, 'booking:updated', store.enrichBooking(booking));
      hub.sendToRole('admin', 'booking:updated', store.enrichBooking(booking));
    }

    store.save();
    res.json({
      payment,
      booking: booking ? store.enrichBooking(booking) : null,
    });
  });

  router.get('/payments/my', requireAuth, (req: AuthedRequest, res) => {
    const state = store.getState();
    const payments = state.payments.filter((p) => p.userId === req.auth!.userId);
    const transactions = state.transactions.filter(
      (t) => t.userId === req.auth!.userId || t.riderId === req.auth!.userId,
    );
    res.json({ payments, transactions });
  });

  router.post(
    '/bookings/:id/rate',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking || booking.passengerId !== req.auth!.userId) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }
      if (booking.status !== 'completed') {
        res.status(400).json({ error: 'You can only rate completed trips.' });
        return;
      }
      if (booking.passengerRating) {
        res.status(400).json({ error: 'This trip has already been rated.' });
        return;
      }
      const stars = Number(req.body?.stars);
      if (!Number.isInteger(stars) || stars < 1 || stars > 5) {
        res.status(400).json({ error: 'Rating must be between 1 and 5 stars.' });
        return;
      }
      const comment = typeof req.body?.comment === 'string' ? req.body.comment.trim() : '';
      const now = new Date().toISOString();
      booking.passengerRating = { stars, comment, createdAt: now };
      booking.updatedAt = now;

      if (booking.riderId) {
        const rider = state.riders.find((r) => r.userId === booking.riderId);
        if (rider) {
          const ratedTrips = state.bookings.filter(
            (b) => b.riderId === rider.userId && b.passengerRating,
          );
          const avg =
            ratedTrips.reduce((acc, b) => acc + (b.passengerRating?.stars ?? 5), 0) /
            Math.max(1, ratedTrips.length);
          rider.rating = roundCurrency(avg);
          rider.smoothRideScore = Math.min(100, Math.max(70, Math.round((avg / 5) * 100)));
        }
      }

      gamification.onTripRated(booking);
      store.save();
      const enriched = store.enrichBooking(booking);
      if (booking.riderId) {
        hub.sendToUser(booking.riderId, 'booking:updated', enriched);
      }
      hub.sendToRole('admin', 'booking:updated', enriched);
      res.json(enriched);
    },
  );

  // ==================== SUPPORT / SOS / REPORTS ====================

  router.post('/support/tickets', requireAuth, (req: AuthedRequest, res) => {
    const { bookingId, category = 'general', subject, description } = req.body ?? {};
    if (typeof subject !== 'string' || !subject.trim() || typeof description !== 'string' || !description.trim()) {
      res.status(400).json({ error: 'Subject and description are required.' });
      return;
    }
    const now = new Date().toISOString();
    const ticket = {
      id: store.createId('tkt'),
      userId: req.auth!.userId,
      userRole: req.auth!.role,
      bookingId: typeof bookingId === 'string' && bookingId ? bookingId : undefined,
      category,
      subject: subject.trim(),
      description: description.trim(),
      status: 'open' as const,
      createdAt: now,
      updatedAt: now,
    };
    store.getState().supportTickets.unshift(ticket);
    store.save();
    hub.sendToRole('admin', 'support:ticket_created', ticket);
    res.status(201).json(ticket);
  });

  router.get('/support/tickets/my', requireAuth, (req: AuthedRequest, res) => {
    const tickets = store
      .getState()
      .supportTickets.filter((t) => t.userId === req.auth!.userId);
    res.json({ tickets });
  });

  // ==================== IN-APP CUSTOMER SERVICE, COMMENTS & APP UPGRADE DATA GATHERING ====================
  // Strictly authenticated Passenger/Rider accounts only (never exposed outside a created & signed-in account)

  const VALID_FEEDBACK_CATEGORIES = new Set([
    'app_upgrade',
    'customer_service',
    'bug_report',
    'service_feedback',
    'safety',
  ]);
  const VALID_FEEDBACK_PRIORITIES = new Set(['low', 'normal', 'high']);
  const VALID_FEEDBACK_STATUSES = new Set([
    'open',
    'reviewing',
    'planned',
    'implemented',
    'resolved',
  ]);

  router.post(
    '/feedback',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      const user = store.findUserById(req.auth!.userId);
      if (!user) {
        res.status(401).json({ error: 'Account not found.' });
        return;
      }
      const {
        category = 'app_upgrade',
        rating = 5,
        subject,
        comment,
        desiredFeature,
        priority = 'normal',
        appVersion,
      } = req.body ?? {};

      if (typeof subject !== 'string' || subject.trim().length < 3) {
        res.status(400).json({ error: 'Please provide a brief subject (at least 3 characters).' });
        return;
      }
      if (typeof comment !== 'string' || comment.trim().length < 5) {
        res.status(400).json({ error: 'Please share your comment or upgrade suggestion (at least 5 characters).' });
        return;
      }
      const safeCategory = VALID_FEEDBACK_CATEGORIES.has(String(category))
        ? (String(category) as
            | 'app_upgrade'
            | 'customer_service'
            | 'bug_report'
            | 'service_feedback'
            | 'safety')
        : 'app_upgrade';
      const safePriority = VALID_FEEDBACK_PRIORITIES.has(String(priority))
        ? (String(priority) as 'low' | 'normal' | 'high')
        : 'normal';
      const parsedRating = Math.max(1, Math.min(5, Math.round(Number(rating) || 5)));
      const now = new Date().toISOString();

      const record = {
        id: store.createId('fbk'),
        userId: user.id,
        userName: user.fullName,
        userEmail: user.email,
        userPhone: user.phone,
        userRole: user.role as 'passenger' | 'rider',
        category: safeCategory,
        rating: parsedRating,
        subject: subject.trim().slice(0, 140),
        comment: comment.trim().slice(0, 2000),
        desiredFeature:
          typeof desiredFeature === 'string' && desiredFeature.trim()
            ? desiredFeature.trim().slice(0, 500)
            : undefined,
        priority: safePriority,
        status: 'open' as const,
        appVersion:
          typeof appVersion === 'string' && appVersion.trim()
            ? appVersion.trim().slice(0, 40)
            : store.getState().appRelease.latestVersion,
        createdAt: now,
        updatedAt: now,
      };

      store.getState().userFeedback.unshift(record);
      store.addAuditLog({
        actorId: user.id,
        actorName: user.fullName,
        actorRole: user.role,
        action: 'USER_FEEDBACK_SUBMITTED',
        targetType: 'feedback',
        targetId: record.id,
        details: `[${safeCategory}] (${parsedRating}/5★) ${record.subject}`,
      });
      store.save();

      hub.sendToRole('admin', 'feedback:created', record);
      res.status(201).json({ feedback: record });
    },
  );

  router.get(
    '/feedback/my',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      const items = store
        .getState()
        .userFeedback.filter((f) => f.userId === req.auth!.userId);
      res.json({ feedback: items });
    },
  );

  router.get(
    '/admin/feedback',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const all = store.getState().userFeedback;
      const roleFilter = typeof req.query.role === 'string' ? req.query.role : '';
      const categoryFilter = typeof req.query.category === 'string' ? req.query.category : '';
      const statusFilter = typeof req.query.status === 'string' ? req.query.status : '';

      const filtered = all.filter((f) => {
        if (roleFilter && roleFilter !== 'all' && f.userRole !== roleFilter) return false;
        if (categoryFilter && categoryFilter !== 'all' && f.category !== categoryFilter) return false;
        if (statusFilter && statusFilter !== 'all' && f.status !== statusFilter) return false;
        return true;
      });

      const byCategory: Record<string, number> = {
        app_upgrade: 0,
        customer_service: 0,
        bug_report: 0,
        service_feedback: 0,
        safety: 0,
      };
      let ratingSum = 0;
      let openCount = 0;
      let passengerCount = 0;
      let riderCount = 0;

      for (const f of all) {
        byCategory[f.category] = (byCategory[f.category] ?? 0) + 1;
        ratingSum += f.rating;
        if (f.status === 'open' || f.status === 'reviewing') openCount++;
        if (f.userRole === 'passenger') passengerCount++;
        if (f.userRole === 'rider') riderCount++;
      }

      res.json({
        feedback: filtered,
        summary: {
          total: all.length,
          openCount,
          upgradeRequestsCount: byCategory.app_upgrade,
          customerServiceCount: byCategory.customer_service,
          avgRating: all.length > 0 ? Number((ratingSum / all.length).toFixed(2)) : 0,
          passengerCount,
          riderCount,
          byCategory,
        },
      });
    },
  );

  router.patch(
    '/admin/feedback/:id',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const item = state.userFeedback.find((f) => f.id === req.params.id);
      if (!item) {
        res.status(404).json({ error: 'Feedback record not found.' });
        return;
      }
      const admin = store.findUserById(req.auth!.userId)!;
      const { status, adminReply } = req.body ?? {};
      const now = new Date().toISOString();

      if (typeof status === 'string' && VALID_FEEDBACK_STATUSES.has(status)) {
        item.status = status as
          | 'open'
          | 'reviewing'
          | 'planned'
          | 'implemented'
          | 'resolved';
      }
      if (typeof adminReply === 'string' && adminReply.trim()) {
        item.adminReply = adminReply.trim().slice(0, 2000);
        item.repliedBy = admin.fullName;
        item.repliedAt = now;
      }
      item.updatedAt = now;

      store.addNotification({
        userId: item.userId,
        title: `Customer Service Update: ${item.subject}`,
        message: item.adminReply
          ? `Admin replied (${item.status.toUpperCase()}): ${item.adminReply}`
          : `Your feedback status is now ${item.status.toUpperCase()}. Thank you for helping upgrade Tagoloan Rides!`,
        kind: 'system',
      });
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'USER_FEEDBACK_UPDATED',
        targetType: 'feedback',
        targetId: item.id,
        details: `Updated feedback from ${item.userName} to ${item.status}${item.adminReply ? ' with reply' : ''}`,
      });
      store.save();

      hub.sendToUser(item.userId, 'feedback:updated', item);
      hub.sendToRole('admin', 'feedback:updated', item);
      res.json({ feedback: item });
    },
  );

  // ==================== RIDER / DRIVER PORTAL ROUTES ====================

  router.post(
    '/rider/availability',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.auth!.userId);
      if (!rider) {
        res.status(404).json({ error: 'Rider profile not found.' });
        return;
      }
      if (rider.verificationStatus !== 'approved') {
        res.status(403).json({
          error: `Cannot go online while account status is "${rider.verificationStatus}". Administrator approval is required.`,
        });
        return;
      }

      const wantOnline = Boolean(req.body?.isOnline);
      const rulesAccepted = req.body?.rulesAccepted;
      const overrideCooldown = Boolean(req.body?.overrideCooldown);
      const nowMs = Date.now();
      const nowIso = new Date(nowMs).toISOString();

      if (wantOnline) {
        if (rulesAccepted === false) {
          res.status(400).json({
            code: 'AVAILABILITY_RULES_REQUIRED',
            error:
              'You must acknowledge the Availability Commitment Rules (no rejecting customer selections while Available + 1-minute post-service cooldown) before turning Available.',
          });
          return;
        }

        // Enforce 1-minute post-service cooldown break unless the rider explicitly insists (overrideCooldown: true)
        const cooldownMs = rider.cooldownUntil ? Date.parse(rider.cooldownUntil) : 0;
        if (cooldownMs > nowMs && !overrideCooldown) {
          const remainingSeconds = Math.ceil((cooldownMs - nowMs) / 1000);
          res.status(409).json({
            code: 'COOLDOWN_ACTIVE',
            remainingSeconds,
            cooldownUntil: rider.cooldownUntil,
            error: `Post-service 1-minute break active (${remainingSeconds}s remaining). Wait for the break to finish or confirm if you insist on going Available now.`,
          });
          return;
        }

        const wasOverridden = cooldownMs > nowMs && overrideCooldown;
        if (wasOverridden) {
          const riderUser = store.findUserById(rider.userId);
          store.addAuditLog({
            actorId: rider.userId,
            actorName: riderUser?.fullName ?? rider.userId,
            actorRole: 'rider',
            action: 'RIDER_COOLDOWN_OVERRIDDEN',
            targetType: 'rider',
            targetId: rider.userId,
            details: `Rider insisted on turning Available early with ${Math.ceil((cooldownMs - nowMs) / 1000)}s left on 1-minute post-service break.`,
          });
        }
        rider.cooldownUntil = null;
        if (rulesAccepted === true) {
          rider.availabilityRulesAcceptedAt = nowIso;
        }
        rider.isOnline = true;
        rider.currentLocation.updatedAt = nowIso;
        store.save();
        hub.broadcastAll('rider:availability', {
          riderId: rider.userId,
          isOnline: true,
          cooldownUntil: null,
          cooldownOverridden: wasOverridden,
          currentLocation: rider.currentLocation,
        });
        res.json({
          isOnline: true,
          cooldownOverridden: wasOverridden,
          riderProfile: rider,
        });
        return;
      }

      rider.isOnline = false;
      rider.currentLocation.updatedAt = nowIso;
      store.save();
      hub.broadcastAll('rider:availability', {
        riderId: rider.userId,
        isOnline: false,
        cooldownUntil: rider.cooldownUntil ?? null,
        currentLocation: rider.currentLocation,
      });
      res.json({ isOnline: false, riderProfile: rider });
    },
  );

  router.post(
    '/rider/location',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.auth!.userId);
      if (!rider) {
        res.status(404).json({ error: 'Rider profile not found.' });
        return;
      }
      if (rider.verificationStatus !== 'approved') {
        res.status(403).json({
          error: 'Rider operations are locked until your account is verified and approved.',
        });
        return;
      }
      const { lat, lng, mapX, mapY } = req.body ?? {};
      if (
        typeof lat !== 'number' ||
        typeof lng !== 'number' ||
        !Number.isFinite(lat) ||
        !Number.isFinite(lng)
      ) {
        res.status(400).json({ error: 'Valid numeric GPS latitude and longitude are required.' });
        return;
      }

      const updatedLocation = store.recordRealRiderLocation(
        rider.userId,
        lat,
        lng,
        typeof mapX === 'number' ? mapX : undefined,
        typeof mapY === 'number' ? mapY : undefined,
      );
      if (!updatedLocation) {
        res.status(404).json({ error: 'Rider profile not found.' });
        return;
      }

      // Broadcast real-time rider location & live snapshot to active trip passenger, online passengers, & admins
      const snapshot = store.getLiveFleetSnapshot();
      const activeTx = snapshot.activeTransactions.find((tx) => tx.riderId === rider.userId);
      const locationPayload = {
        ...(activeTx ? { bookingId: activeTx.bookingId } : {}),
        riderId: rider.userId,
        currentLocation: updatedLocation,
      };
      if (activeTx) {
        hub.sendToUser(activeTx.passengerId, 'rider:location', locationPayload);
        hub.sendToUser(activeTx.passengerId, 'transaction:live_tick', activeTx);
        hub.sendToUser(rider.userId, 'transaction:live_tick', activeTx);
      } else if (rider.isOnline) {
        hub.sendToRole('passenger', 'rider:location', locationPayload);
      }
      hub.sendToRole('admin', 'rider:location', locationPayload);
      hub.sendToRole('admin', 'fleet:live_tick', snapshot);

      res.json({ currentLocation: updatedLocation });
    },
  );

  router.get('/rider/requests', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    store.purgeExpiredUnverifiedRiders();
    const state = store.getState();
    const rider = state.riders.find((r) => r.userId === req.auth!.userId);
    if (!rider) {
      res.status(404).json({ error: 'Rider profile not found.' });
      return;
    }

    const compliance = store.getRiderComplianceStatus(rider.userId);
    const myBookings = state.bookings
      .filter((b) => b.riderId === rider.userId)
      .map((b) => store.enrichBooking(b));

    if (rider.verificationStatus !== 'approved') {
      res.json({
        verificationBlocked: true,
        verificationStatus: rider.verificationStatus,
        incomingRequests: [],
        myBookings,
        compliance,
      });
      return;
    }

    const incomingRequests = rider.isOnline
      ? state.bookings
          .filter(
            (b) =>
              b.status === 'searching' &&
              b.riderId === null &&
              !b.rejectedByRiderIds.includes(rider.userId),
          )
          .map((b) => store.enrichBooking(b))
      : [];

    res.json({
      verificationBlocked: false,
      verificationStatus: rider.verificationStatus,
      incomingRequests,
      myBookings,
      compliance,
    });
  });

  router.post(
    '/rider/bookings/:id/accept',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.auth!.userId);
      const riderUser = store.findUserById(req.auth!.userId);
      if (!rider || !riderUser) {
        res.status(404).json({ error: 'Rider profile not found.' });
        return;
      }
      if (rider.verificationStatus !== 'approved') {
        res.status(403).json({
          error: 'Unapproved riders cannot accept passenger bookings.',
        });
        return;
      }
      if (!rider.isOnline) {
        res.status(400).json({ error: 'Switch to Online mode before accepting ride requests.' });
        return;
      }

      const activeForRider = state.bookings.find(
        (b) =>
          b.riderId === rider.userId &&
          ['assigned', 'arriving', 'arrived', 'started'].includes(b.status),
      );
      if (activeForRider) {
        res.status(409).json({
          error: 'Complete your current active trip before accepting another booking.',
        });
        return;
      }

      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }

      // Atomic race-condition lock: prevents multiple riders clicking Accept simultaneously from double-claiming
      if (claimingBookingIds.has(booking.id)) {
        res.status(409).json({
          error: 'Another rider is already claiming this booking right now.',
          code: 'BOOKING_CLAIM_IN_PROGRESS',
        });
        return;
      }
      claimingBookingIds.add(booking.id);
      try {
        if (booking.status !== 'searching' || booking.riderId !== null) {
          const winner = booking.riderId ? store.findUserById(booking.riderId) : null;
          res.status(409).json({
            error: winner
              ? `Too late! ${winner.fullName} already accepted this booking.`
              : 'This booking was already accepted by another rider or cancelled.',
            code: 'BOOKING_ALREADY_CLAIMED',
            claimedByRiderId: booking.riderId,
            claimedByRiderName: winner?.fullName ?? null,
          });
          return;
        }

        const now = new Date().toISOString();
        const passengerUser = store.findUserById(booking.passengerId);
        const rawGpsLat = Number(req.body?.gpsLat);
        const rawGpsLng = Number(req.body?.gpsLng);
        if (Number.isFinite(rawGpsLat) && Number.isFinite(rawGpsLng)) {
          store.recordRealRiderLocation(rider.userId, rawGpsLat, rawGpsLng);
        }
        const dispatchLat =
          Number.isFinite(rawGpsLat) && Number.isFinite(rawGpsLng)
            ? Number(rawGpsLat.toFixed(6))
            : rider.currentLocation.lat;
        const dispatchLng =
          Number.isFinite(rawGpsLat) && Number.isFinite(rawGpsLng)
            ? Number(rawGpsLng.toFixed(6))
            : rider.currentLocation.lng;
        const dispatchProj = projectTagoloanLatLngToPercent(dispatchLat, dispatchLng);
        const dispatchPin = {
          lat: dispatchLat,
          lng: dispatchLng,
          mapX: dispatchProj.mapX,
          mapY: dispatchProj.mapY,
          bookingId: booking.id,
          passengerId: booking.passengerId,
          passengerName: passengerUser?.fullName ?? booking.passengerId,
          address: booking.pickup.name,
          pinnedAt: now,
        };
        rider.lastDispatchPin = dispatchPin;
        booking.dispatchPin = dispatchPin;

        booking.riderId = rider.userId;
        booking.status = 'assigned';
        booking.updatedAt = now;
        booking.timeline.push({
          status: 'assigned',
          timestamp: now,
          note: `Accepted by ${riderUser.fullName} (Security dispatch GPS pinned)`,
        });

        const enriched = store.enrichBooking(booking);
        messenger.ensureConversationForBooking(booking);
        store.addNotification({
          userId: booking.passengerId,
          title: 'Rider Assigned',
          message: `${riderUser.fullName} accepted your ride and is preparing to depart.`,
          kind: 'booking',
          relatedBookingId: booking.id,
        });
        store.addAuditLog({
          actorId: rider.userId,
          actorName: riderUser.fullName,
          actorRole: 'rider',
          action: 'RIDER_DISPATCH_PIN_RECORDED',
          targetType: 'booking',
          targetId: booking.id,
          details: `Auto-pinned dispatch GPS (${dispatchLat}, ${dispatchLng}) for passenger ${passengerUser?.fullName ?? booking.passengerId}.`,
        });
        store.save();

        // Broadcast instant booking:claimed event so every competing rider's Accept button locks immediately
        hub.sendToRole('rider', 'booking:claimed', {
          bookingId: booking.id,
          riderId: rider.userId,
          riderName: riderUser.fullName,
        });
        hub.sendToUser(booking.passengerId, 'booking:updated', enriched);
        hub.sendToRole('rider', 'booking:updated', enriched);
        hub.sendToRole('admin', 'booking:updated', enriched);
        hub.sendToRole('admin', 'fleet:live_tick', store.getLiveFleetSnapshot(now));

        res.json(enriched);
      } finally {
        claimingBookingIds.delete(booking.id);
      }
    },
  );

  router.post(
    '/rider/bookings/:id/reject',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.auth!.userId);
      if (rider?.isOnline) {
        res.status(403).json({
          code: 'REJECT_NOT_ALLOWED_WHILE_AVAILABLE',
          error:
            'Rejection is disabled while you are Available. Turning Available commits you to serving passenger selections.',
        });
        return;
      }
      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }
      if (!booking.rejectedByRiderIds.includes(req.auth!.userId)) {
        booking.rejectedByRiderIds.push(req.auth!.userId);
        store.save();
      }
      res.json({ success: true });
    },
  );

  router.post(
    '/rider/bookings/:id/status',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }
      if (booking.riderId !== req.auth!.userId) {
        res.status(403).json({ error: 'Only the assigned rider can update this trip.' });
        return;
      }

      const nextStatus = req.body?.status as BookingStatus;
      const transition = canTransitionBookingStatus(booking.status, nextStatus, 'rider');
      if (!transition.valid) {
        res.status(400).json({ error: transition.error });
        return;
      }

      if (nextStatus === 'completed' && !req.body?.confirmCompletion) {
        res.status(400).json({
          error: 'Trip completion requires explicit confirmation.',
        });
        return;
      }

      const rider = state.riders.find((r) => r.userId === req.auth!.userId)!;
      const riderUser = store.findUserById(req.auth!.userId)!;
      const passengerUser = store.findUserById(booking.passengerId);
      const now = new Date().toISOString();
      const rawGpsLat = Number(req.body?.gpsLat);
      const rawGpsLng = Number(req.body?.gpsLng);
      const hasDeviceGps = Number.isFinite(rawGpsLat) && Number.isFinite(rawGpsLng);
      if (hasDeviceGps) {
        store.recordRealRiderLocation(rider.userId, rawGpsLat, rawGpsLng);
      }

      booking.status = nextStatus;
      booking.updatedAt = now;

      if (nextStatus === 'arriving') {
        booking.timeline.push({
          status: 'arriving',
          timestamp: now,
          note: `${riderUser.fullName} is en route to pickup`,
        });
      } else if (nextStatus === 'arrived') {
        if (!hasDeviceGps && rider.locationSource !== 'gps') {
          rider.currentLocation = {
            lat: booking.pickup.lat,
            lng: booking.pickup.lng,
            mapX: booking.pickup.mapX,
            mapY: booking.pickup.mapY,
            updatedAt: now,
          };
        }
        booking.timeline.push({
          status: 'arrived',
          timestamp: now,
          note: `Rider arrived at ${booking.pickup.name}`,
        });
        store.addNotification({
          userId: booking.passengerId,
          title: 'Rider Arrived',
          message: `${riderUser.fullName} has arrived at ${booking.pickup.name}.`,
          kind: 'booking',
          relatedBookingId: booking.id,
        });
      } else if (nextStatus === 'started') {
        const startLat = hasDeviceGps ? Number(rawGpsLat.toFixed(6)) : rider.currentLocation.lat;
        const startLng = hasDeviceGps ? Number(rawGpsLng.toFixed(6)) : rider.currentLocation.lng;
        const startProj = projectTagoloanLatLngToPercent(startLat, startLng);
        const dispatchPin = {
          lat: startLat,
          lng: startLng,
          mapX: startProj.mapX,
          mapY: startProj.mapY,
          bookingId: booking.id,
          passengerId: booking.passengerId,
          passengerName: passengerUser?.fullName ?? booking.passengerId,
          address: booking.pickup.name,
          pinnedAt: now,
        };
        rider.lastDispatchPin = dispatchPin;
        booking.dispatchPin = dispatchPin;
        booking.timeline.push({
          status: 'started',
          timestamp: now,
          note: `Trip started toward ${booking.destination.name} (Pickup GPS pinned)`,
        });
        store.addNotification({
          userId: booking.passengerId,
          title: 'Trip Started',
          message: `You are on the way to ${booking.destination.name}.`,
          kind: 'booking',
          relatedBookingId: booking.id,
        });
        store.addAuditLog({
          actorId: rider.userId,
          actorName: riderUser.fullName,
          actorRole: 'rider',
          action: 'RIDER_DISPATCH_PIN_RECORDED',
          targetType: 'booking',
          targetId: booking.id,
          details: `Auto-pinned pickup/start GPS (${startLat}, ${startLng}) for passenger ${passengerUser?.fullName ?? booking.passengerId}.`,
        });
      } else if (nextStatus === 'completed') {

        const waitingMinutes = Math.max(0, Number(req.body?.waitingMinutes ?? 0));
        const category = state.rideCategories.find((c) => c.id === booking.categoryId)!;
        const finalBreakdown = calculateFareBreakdown({
          distanceKm: booking.distanceKm,
          durationMinutes: booking.estimatedMinutes,
          waitingMinutes,
          category,
          fareRule: state.fareRule,
          rideMode: booking.rideMode,
        });

        booking.waitingMinutes = waitingMinutes;
        booking.fareBreakdown = finalBreakdown;
        booking.finalFare = finalBreakdown.totalFare;
        rider.completedTrips += 1;
        // Start automatic 1-minute post-service cooldown break (rider may override early if they insist)
        const cooldownUntil = new Date(Date.now() + 60_000).toISOString();
        rider.isOnline = false;
        rider.lastCompletedServiceAt = now;
        rider.cooldownUntil = cooldownUntil;

        const dropLat = hasDeviceGps
          ? Number(rawGpsLat.toFixed(6))
          : rider.locationSource === 'gps'
            ? rider.currentLocation.lat
            : booking.destination.lat;
        const dropLng = hasDeviceGps
          ? Number(rawGpsLng.toFixed(6))
          : rider.locationSource === 'gps'
            ? rider.currentLocation.lng
            : booking.destination.lng;
        const dropProj = projectTagoloanLatLngToPercent(dropLat, dropLng);
        rider.currentLocation = {
          lat: dropLat,
          lng: dropLng,
          mapX: dropProj.mapX,
          mapY: dropProj.mapY,
          speedKmh: 0,
          headingDeg: rider.currentLocation.headingDeg ?? 0,
          updatedAt: now,
        };
        const dropoffPin = {
          lat: dropLat,
          lng: dropLng,
          mapX: dropProj.mapX,
          mapY: dropProj.mapY,
          bookingId: booking.id,
          passengerId: booking.passengerId,
          passengerName: passengerUser?.fullName ?? booking.passengerId,
          address: booking.destination.name,
          pinnedAt: now,
        };
        rider.lastDropoffPin = dropoffPin;
        booking.dropoffPin = dropoffPin;
        store.addAuditLog({
          actorId: rider.userId,
          actorName: riderUser.fullName,
          actorRole: 'rider',
          action: 'RIDER_DROPOFF_PIN_RECORDED',
          targetType: 'booking',
          targetId: booking.id,
          details: `Auto-pinned passenger drop-off GPS (${dropLat}, ${dropLng}) for ${passengerUser?.fullName ?? booking.passengerId} at ${booking.destination.name}.`,
        });
        hub.sendToRole('admin', 'fleet:live_tick', store.getLiveFleetSnapshot(now));
        hub.broadcastAll('rider:availability', {
          riderId: rider.userId,
          isOnline: false,
          cooldownUntil,
          cooldownReason: 'post_service_break',
          currentLocation: rider.currentLocation,
        });
        store.addNotification({
          userId: rider.userId,
          title: 'Trip Completed · 1-Min Break Started',
          message:
            'Thank you for serving your passenger! Automatic 1-minute rest cooldown is active (you may override early if you insist on going Available).',
          kind: 'booking',
          relatedBookingId: booking.id,
        });

        const passenger = state.passengers.find((p) => p.userId === booking.passengerId);
        if (passenger) {
          passenger.totalTrips += 1;
        }

        // If cash payment was selected and rider confirms collection
        if (booking.paymentMethod === 'cash' && req.body?.cashCollected) {
          booking.paymentStatus = 'paid';
          const payId = store.createId('pay');
          state.payments.unshift({
            id: payId,
            bookingId: booking.id,
            userId: booking.passengerId,
            type: 'trip_payment',
            method: 'cash',
            amount: booking.finalFare,
            status: 'paid',
            receiptNumber: `RCP-CSH-${crypto.randomInt(10000, 99999)}`,
            createdAt: now,
            confirmedAt: now,
          });
          state.transactions.unshift(
            {
              id: store.createId('tx'),
              paymentId: payId,
              bookingId: booking.id,
              userId: booking.passengerId,
              riderId: rider.userId,
              direction: 'debit',
              category: 'fare',
              amount: booking.finalFare,
              description: `Cash fare collected: ${booking.pickup.name} → ${booking.destination.name}`,
              createdAt: now,
            },
            {
              id: store.createId('tx'),
              paymentId: payId,
              bookingId: booking.id,
              userId: rider.userId,
              riderId: rider.userId,
              direction: 'credit',
              category: 'rider_payout',
              amount: finalBreakdown.riderNetEarnings,
              description: `Net rider earnings (cash retained minus commission)`,
              createdAt: now,
            },
            {
              id: store.createId('tx'),
              paymentId: payId,
              bookingId: booking.id,
              userId: rider.userId,
              riderId: rider.userId,
              direction: 'debit',
              category: 'commission',
              amount: finalBreakdown.platformCommission,
              description: `Platform commission (${state.fareRule.platformCommissionPct}%)`,
              createdAt: now,
            },
          );
        }

        booking.timeline.push({
          status: 'completed',
          timestamp: now,
          note: `Trip completed. Final fare: ₱${booking.finalFare.toFixed(2)}`,
        });

        store.addNotification({
          userId: booking.passengerId,
          title: 'Trip Completed',
          message: `Arrived at ${booking.destination.name}. Total fare: ₱${booking.finalFare.toFixed(2)}.`,
          kind: 'booking',
          relatedBookingId: booking.id,
        });
        store.addAuditLog({
          actorId: rider.userId,
          actorName: riderUser.fullName,
          actorRole: 'rider',
          action: 'TRIP_COMPLETED',
          targetType: 'booking',
          targetId: booking.id,
          details: `Completed trip (₱${booking.finalFare.toFixed(2)})`,
        });
        gamification.onTripCompleted(booking);
        messenger.updateContextStatus(
          'ride',
          booking.id,
          'completed',
          `Trip completed! Final fare: ₱${booking.finalFare.toFixed(2)}. Your message history remains accessible.`,
          rider.userId,
        );
      }

      store.save();
      const enriched = store.enrichBooking(booking);
      hub.sendToUser(booking.passengerId, 'booking:updated', enriched);
      hub.sendToUser(rider.userId, 'booking:updated', enriched);
      hub.sendToRole('admin', 'booking:updated', enriched);
      res.json(enriched);
    },
  );

  router.post(
    '/rider/bookings/:id/cancel',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const booking = state.bookings.find((b) => b.id === req.params.id);
      if (!booking || booking.riderId !== req.auth!.userId) {
        res.status(404).json({ error: 'Booking not found.' });
        return;
      }
      if (booking.status === 'started' || booking.status === 'completed') {
        res.status(400).json({ error: 'Cannot cancel a trip already in progress or completed.' });
        return;
      }
      const reason =
        typeof req.body?.reason === 'string' && req.body.reason.trim()
          ? req.body.reason.trim()
          : 'Rider unavailable';
      const now = new Date().toISOString();
      booking.status = 'cancelled';
      booking.cancellationReason = reason;
      booking.cancelledBy = 'rider';
      booking.updatedAt = now;
      booking.timeline.push({
        status: 'cancelled',
        timestamp: now,
        note: `Cancelled by rider: ${reason}`,
      });
      messenger.updateContextStatus(
        'ride',
        booking.id,
        'cancelled',
        `Trip cancelled by rider (${reason}). Message history preserved.`,
        req.auth!.userId,
      );
      store.addNotification({
        userId: booking.passengerId,
        title: 'Trip Cancelled by Rider',
        message: `Your rider cancelled (${reason}). You can rebook immediately.`,
        kind: 'booking',
        relatedBookingId: booking.id,
      });
      store.save();
      const enriched = store.enrichBooking(booking);
      hub.sendToUser(booking.passengerId, 'booking:updated', enriched);
      hub.sendToRole('admin', 'booking:updated', enriched);
      res.json(enriched);
    },
  );

  router.get('/rider/earnings', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    const state = store.getState();
    const riderId = req.auth!.userId;
    const completedTrips = state.bookings.filter(
      (b) => b.riderId === riderId && b.status === 'completed',
    );
    const nowMs = Date.now();
    const dayMs = 24 * 60 * 60 * 1000;

    let dailyNet = 0;
    let weeklyNet = 0;
    let monthlyNet = 0;
    let totalGross = 0;
    let totalCommission = 0;
    let totalNet = 0;

    for (const b of completedTrips) {
      const age = nowMs - new Date(b.updatedAt).getTime();
      totalGross += b.finalFare;
      totalCommission += b.fareBreakdown.platformCommission;
      totalNet += b.fareBreakdown.riderNetEarnings;
      if (age <= dayMs) dailyNet += b.fareBreakdown.riderNetEarnings;
      if (age <= 7 * dayMs) weeklyNet += b.fareBreakdown.riderNetEarnings;
      if (age <= 30 * dayMs) monthlyNet += b.fareBreakdown.riderNetEarnings;
    }

    const payoutRecords = state.transactions.filter(
      (t) => t.riderId === riderId && (t.category === 'rider_payout' || t.category === 'commission'),
    );

    res.json({
      dailyEarnings: roundCurrency(dailyNet),
      weeklyEarnings: roundCurrency(weeklyNet),
      monthlyEarnings: roundCurrency(monthlyNet),
      totalGross: roundCurrency(totalGross),
      totalCommission: roundCurrency(totalCommission),
      totalNet: roundCurrency(totalNet),
      completedTripCount: completedTrips.length,
      payoutRecords,
    });
  });

  router.post(
    '/rider/onboarding',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      store.purgeExpiredUnverifiedRiders();
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.auth!.userId);
      const user = store.findUserById(req.auth!.userId);
      if (!rider || !user) {
        res.status(404).json({ error: 'Rider profile not found.' });
        return;
      }
      const {
        categoryId,
        vehicleMakeModel,
        plateNumber,
        vehicleColor,
        licenseNumber,
        govIdNumber,
        profilePhotoUrl,
        govIdPhotoUrl,
      } = req.body ?? {};
      if (
        typeof vehicleMakeModel !== 'string' ||
        !vehicleMakeModel.trim() ||
        typeof plateNumber !== 'string' ||
        !plateNumber.trim() ||
        typeof licenseNumber !== 'string' ||
        !licenseNumber.trim() ||
        typeof govIdNumber !== 'string' ||
        !govIdNumber.trim()
      ) {
        res.status(400).json({
          error:
            'Vehicle make/model, plate number, driver license, and government ID are all required.',
        });
        return;
      }

      const now = new Date().toISOString();
      const cat =
        state.rideCategories.find((c) => c.id === categoryId) ?? state.rideCategories[0];
      rider.licenseNumber = licenseNumber.trim();
      rider.govIdNumber = govIdNumber.trim();

      let vehicle = state.vehicles.find((v) => v.riderId === rider.userId);
      if (!vehicle) {
        vehicle = {
          id: rider.vehicleId || store.createId('veh'),
          riderId: rider.userId,
          categoryId: cat.id,
          makeModel: vehicleMakeModel.trim(),
          plateNumber: plateNumber.trim().toUpperCase(),
          color:
            typeof vehicleColor === 'string' && vehicleColor.trim()
              ? vehicleColor.trim()
              : 'Pearl White',
          year: 2025,
          imageUrl: cat.defaultImageUrl,
          seats: cat.maxPassengers,
        };
        rider.vehicleId = vehicle.id;
        state.vehicles.push(vehicle);
      } else {
        vehicle.categoryId = cat.id;
        vehicle.makeModel = vehicleMakeModel.trim();
        vehicle.plateNumber = plateNumber.trim().toUpperCase();
        vehicle.color =
          typeof vehicleColor === 'string' && vehicleColor.trim()
            ? vehicleColor.trim()
            : vehicle.color;
        vehicle.imageUrl = cat.defaultImageUrl;
        vehicle.seats = cat.maxPassengers;
      }

      const upsertDoc = (
        docType: 'profile_photo' | 'drivers_license' | 'government_id' | 'vehicle_registration',
        documentNumber: string,
        fileUrl: string,
        forceReplaceFile = false,
      ) => {
        const existing = state.riderDocuments.find(
          (d) => d.riderId === rider.userId && d.docType === docType,
        );
        if (existing) {
          existing.documentNumber = documentNumber;
          if (forceReplaceFile && fileUrl.trim()) {
            existing.fileUrl = fileUrl.trim();
          }
          existing.status = 'pending';
          existing.uploadedAt = now;
        } else {
          state.riderDocuments.push({
            id: store.createId('doc'),
            riderId: rider.userId,
            docType,
            documentNumber,
            fileUrl,
            status: 'pending',
            uploadedAt: now,
          });
        }
      };

      upsertDoc('drivers_license', rider.licenseNumber, user.avatarUrl);
      upsertDoc(
        'government_id',
        rider.govIdNumber,
        typeof govIdPhotoUrl === 'string' && govIdPhotoUrl.trim()
          ? govIdPhotoUrl.trim()
          : user.avatarUrl,
        typeof govIdPhotoUrl === 'string' && govIdPhotoUrl.trim().length > 0,
      );
      upsertDoc('vehicle_registration', vehicle.plateNumber, cat.defaultImageUrl);
      if (typeof profilePhotoUrl === 'string' && profilePhotoUrl.trim()) {
        upsertDoc('profile_photo', 'CLEAR-FACE-PHOTO', profilePhotoUrl.trim(), true);
      }

      if (rider.verificationStatus !== 'approved') {
        rider.verificationStatus = 'pending';
      }
      const compliance = store.getRiderComplianceStatus(rider.userId);
      if (compliance.allRequirementsMet) {
        rider.requirementsSubmittedAt = now;
      }
      store.save();
      hub.sendToRole('admin', 'rider:application_created', { riderId: rider.userId });

      res.json({
        riderProfile: rider,
        vehicle,
        documents: state.riderDocuments.filter((d) => d.riderId === rider.userId),
        compliance,
      });
    },
  );

  router.post(
    '/rider/documents',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.auth!.userId);
      if (!rider) {
        res.status(404).json({ error: 'Rider profile not found.' });
        return;
      }
      const { docType, documentNumber, fileUrl } = req.body ?? {};
      const cleanDocNum =
        typeof documentNumber === 'string' && documentNumber.trim()
          ? documentNumber.trim()
          : docType === 'profile_photo'
            ? 'CLEAR-FACE-PHOTO'
            : '';
      if (!docType || !cleanDocNum) {
        res.status(400).json({ error: 'Document type and reference number are required.' });
        return;
      }
      const cleanFileUrl =
        typeof fileUrl === 'string' && fileUrl.trim()
          ? fileUrl.trim()
          : '/src/assets/images/vehicle_sedan_silver_1796355007179.jpg';
      const now = new Date().toISOString();
      const existing = state.riderDocuments.find(
        (d) => d.riderId === rider.userId && d.docType === docType,
      );
      if (existing) {
        existing.documentNumber = cleanDocNum;
        if (typeof fileUrl === 'string' && fileUrl.trim()) {
          existing.fileUrl = cleanFileUrl;
        }
        existing.status = 'pending';
        existing.uploadedAt = now;
      } else {
        state.riderDocuments.push({
          id: store.createId('doc'),
          riderId: rider.userId,
          docType,
          documentNumber: cleanDocNum,
          fileUrl: cleanFileUrl,
          status: 'pending',
          uploadedAt: now,
        });
      }
      if (rider.verificationStatus !== 'approved') {
        rider.verificationStatus = 'pending';
      }
      const compliance = store.getRiderComplianceStatus(rider.userId);
      if (compliance.allRequirementsMet) {
        rider.requirementsSubmittedAt = now;
      }
      store.save();
      hub.sendToRole('admin', 'rider:application_created', { riderId: rider.userId });
      res.status(201).json({
        verificationStatus: rider.verificationStatus,
        documents: state.riderDocuments.filter((d) => d.riderId === rider.userId),
        compliance,
      });
    },
  );

  // ==================== NOTIFICATIONS ====================

  router.get('/notifications', requireAuth, (req: AuthedRequest, res) => {
    const notifications = store
      .getState()
      .notifications.filter((n) => n.userId === req.auth!.userId);
    res.json({ notifications });
  });

  router.post('/notifications/read-all', requireAuth, (req: AuthedRequest, res) => {
    for (const n of store.getState().notifications) {
      if (n.userId === req.auth!.userId) {
        n.read = true;
      }
    }
    store.save();
    res.json({ success: true });
  });

  // ==================== ADMINISTRATOR PORTAL ROUTES ====================

  router.get('/admin/live-fleet', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json(store.getLiveFleetSnapshot());
  });

  router.get('/admin/overview', requireAuth, requireRole(['admin']), (_req, res) => {
    const state = store.getState();
    const totalPassengers = state.users.filter((u) => u.role === 'passenger').length;
    const totalRiders = state.users.filter((u) => u.role === 'rider').length;
    const activeRiders = state.riders.filter(
      (r) => r.verificationStatus === 'approved' && r.isOnline,
    ).length;
    const pendingApplications = state.riders.filter(
      (r) => r.verificationStatus === 'pending' || r.verificationStatus === 'needs_documents',
    ).length;

    const totalBookings = state.bookings.length;
    const completedTrips = state.bookings.filter((b) => b.status === 'completed');
    const cancelledTrips = state.bookings.filter((b) => b.status === 'cancelled').length;

    const totalRevenue = roundCurrency(
      completedTrips.reduce((sum, b) => sum + b.finalFare, 0),
    );
    const platformCommission = roundCurrency(
      completedTrips.reduce((sum, b) => sum + b.fareBreakdown.platformCommission, 0),
    );
    const pendingPayments = roundCurrency(
      state.bookings
        .filter((b) => b.status !== 'cancelled' && b.paymentStatus !== 'paid')
        .reduce((sum, b) => sum + b.finalFare, 0),
    );

    const categoryStats = state.rideCategories.map((cat) => {
      const catBookings = state.bookings.filter((b) => b.categoryId === cat.id);
      return {
        categoryId: cat.id,
        name: cat.name,
        trips: catBookings.length,
        revenue: roundCurrency(
          catBookings
            .filter((b) => b.status === 'completed')
            .reduce((s, b) => s + b.finalFare, 0),
        ),
      };
    });

    const riderLocations = state.riders.map((r) => {
      const u = store.findUserById(r.userId);
      const v = state.vehicles.find((veh) => veh.riderId === r.userId);
      return {
        riderId: r.userId,
        fullName: u?.fullName ?? 'Rider',
        isOnline: r.isOnline,
        verificationStatus: r.verificationStatus,
        currentLocation: r.currentLocation,
        vehicleModel: v?.makeModel ?? 'Vehicle',
        plateNumber: v?.plateNumber ?? '',
      };
    });

    res.json({
      kpis: {
        totalPassengers,
        totalRiders,
        activeRiders,
        pendingApplications,
        totalBookings,
        completedTrips: completedTrips.length,
        cancelledTrips,
        totalRevenue,
        platformCommission,
        pendingPayments,
      },
      categoryStats,
      riderLocations,
      fareRule: state.fareRule,
      categories: state.rideCategories,
      settings: state.systemSettings,
    });
  });

  router.get('/admin/users', requireAuth, requireRole(['admin']), (_req, res) => {
    const state = store.getState();
    const users = state.users.map((u) => {
      const passenger = state.passengers.find((p) => p.userId === u.id);
      const rider = state.riders.find((r) => r.userId === u.id);
      const vehicle = state.vehicles.find((v) => v.riderId === u.id);
      return {
        ...toPublicUser(u),
        passenger,
        rider,
        vehicle,
      };
    });
    res.json({ users });
  });

  router.patch('/admin/users/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    const target = store.findUserById(req.params.id);
    if (!target) {
      res.status(404).json({ error: 'User not found.' });
      return;
    }
    const admin = store.findUserById(req.auth!.userId)!;
    const { status, verified, fullName, phone, permissions, validIdStatus } = req.body ?? {};
    if (status === 'active' || status === 'suspended') {
      target.status = status;
      if (target.role === 'rider' && status === 'suspended') {
        const rider = store.getState().riders.find((r) => r.userId === target.id);
        if (rider) {
          rider.isOnline = false;
        }
      }
    }
    if (typeof verified === 'boolean') target.verified = verified;
    if (typeof fullName === 'string' && fullName.trim()) target.fullName = fullName.trim();
    if (typeof phone === 'string' && phone.trim()) target.phone = phone.trim();
    if (Array.isArray(permissions)) target.permissions = permissions;
    if (
      target.role === 'passenger' &&
      (validIdStatus === 'verified' || validIdStatus === 'submitted' || validIdStatus === 'none')
    ) {
      const pas = store.getState().passengers.find((p) => p.userId === target.id);
      if (pas) pas.validIdStatus = validIdStatus;
    }
    target.updatedAt = new Date().toISOString();

    store.addAuditLog({
      actorId: admin.id,
      actorName: admin.fullName,
      actorRole: 'admin',
      action: 'USER_UPDATED',
      targetType: 'user',
      targetId: target.id,
      details: `Updated user ${target.email} (status=${target.status}, verified=${target.verified})`,
    });
    store.save();
    res.json({ user: toPublicUser(target) });
  });

  router.delete('/admin/users/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    const target = store.findUserById(req.params.id);
    if (!target) {
      res.status(404).json({ error: 'User not found.' });
      return;
    }
    if (target.role === 'admin') {
      res.status(400).json({ error: 'Protected administrator accounts cannot be deleted.' });
      return;
    }
    const admin = store.findUserById(req.auth!.userId)!;
    const state = store.getState();
    state.users = state.users.filter((u) => u.id !== target.id);
    state.passengers = state.passengers.filter((p) => p.userId !== target.id);
    state.riders = state.riders.filter((r) => r.userId !== target.id);
    state.vehicles = state.vehicles.filter((v) => v.riderId !== target.id);
    state.riderDocuments = state.riderDocuments.filter((d) => d.riderId !== target.id);
    store.addAuditLog({
      actorId: admin.id,
      actorName: admin.fullName,
      actorRole: 'admin',
      action: 'USER_DELETED',
      targetType: 'user',
      targetId: target.id,
      details: `Deleted ${target.role} account ${target.fullName} (${target.email})`,
    });
    store.save();
    res.json({ deleted: true, userId: target.id });
  });

  router.get('/admin/riders/applications', requireAuth, requireRole(['admin']), (_req, res) => {
    store.purgeExpiredUnverifiedRiders();
    const state = store.getState();
    const applications = state.riders.map((rider) => {
      const user = store.findUserById(rider.userId);
      const vehicle = state.vehicles.find((v) => v.riderId === rider.userId);
      const documents = state.riderDocuments.filter((d) => d.riderId === rider.userId);
      const compliance = store.getRiderComplianceStatus(rider.userId);
      return {
        rider,
        user: user ? toPublicUser(user) : null,
        vehicle,
        documents,
        compliance,
      };
    });
    res.json({
      applications,
      bannedIdentifiers: state.bannedIdentifiers,
    });
  });

  router.post(
    '/admin/riders/:id/review',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      store.purgeExpiredUnverifiedRiders();
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.params.id);
      const riderUser = store.findUserById(req.params.id);
      const admin = store.findUserById(req.auth!.userId)!;
      if (!rider || !riderUser) {
        res.status(404).json({ error: 'Rider application not found.' });
        return;
      }

      const decision = req.body?.decision as RiderVerificationStatus | 'ban_delete';
      const notes = typeof req.body?.notes === 'string' ? req.body.notes.trim() : '';

      if (decision === 'ban_delete') {
        store.banAndDeleteRider(
          rider.userId,
          notes || 'Banned and deleted by administrator due to incomplete compliance requirements.',
          { id: admin.id, name: admin.fullName, role: 'admin' },
        );
        res.json({ deleted: true, riderId: rider.userId });
        return;
      }

      if (!['approved', 'rejected', 'needs_documents', 'suspended'].includes(decision)) {
        res.status(400).json({ error: 'Invalid verification decision.' });
        return;
      }

      const compliance = store.getRiderComplianceStatus(rider.userId);
      if (decision === 'approved' && !compliance.allRequirementsMet && req.body?.forceApprove !== true) {
        res.status(400).json({
          error: `Cannot approve rider yet. Missing required compliance documents: ${compliance.missingDocTypes.join(', ')}.`,
          missingDocTypes: compliance.missingDocTypes,
        });
        return;
      }

      rider.verificationStatus = decision;
      rider.verificationNotes = notes;
      if (decision !== 'approved') {
        rider.isOnline = false;
      }
      riderUser.status =
        decision === 'approved'
          ? 'active'
          : decision === 'suspended'
            ? 'suspended'
            : 'pending_approval';
      riderUser.verified = decision === 'approved';
      riderUser.permissions =
        decision === 'approved' ? ['accept_ride', 'complete_trip'] : [];
      riderUser.updatedAt = new Date().toISOString();

      for (const doc of state.riderDocuments) {
        if (doc.riderId === rider.userId) {
          doc.status =
            decision === 'approved'
              ? 'approved'
              : decision === 'rejected'
                ? 'rejected'
                : 'pending';
        }
      }

      // Automatically promote the rider's validated clear profile photo as their official profile picture!
      if (decision === 'approved') {
        const photoDoc = state.riderDocuments.find(
          (d) => d.riderId === rider.userId && d.docType === 'profile_photo' && d.fileUrl.trim(),
        );
        if (photoDoc) {
          riderUser.avatarUrl = photoDoc.fileUrl;
        }
      }

      store.addNotification({
        userId: rider.userId,
        title: `Rider Verification: ${decision.replace('_', ' ')}`,
        message:
          notes ||
          (decision === 'approved'
            ? 'Your rider account is approved and unlocked! You may now sign in and go online.'
            : 'Please review your compliance requirements before your 4-day deadline.'),
        kind: 'verification',
      });

      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'RIDER_VERIFICATION_REVIEWED',
        targetType: 'rider',
        targetId: rider.userId,
        details: `Set ${riderUser.fullName} verification to ${decision}${notes ? ` (${notes})` : ''}`,
      });
      store.save();

      hub.sendToUser(rider.userId, 'rider:verification_updated', {
        verificationStatus: rider.verificationStatus,
        notes,
      });

      res.json({ rider, user: toPublicUser(riderUser), compliance: store.getRiderComplianceStatus(rider.userId) });
    },
  );

  // Admin can also validate a rider's submitted clear profile photo directly (auto-sets avatarUrl)
  router.post(
    '/admin/riders/:id/validate-photo',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rider = state.riders.find((r) => r.userId === req.params.id);
      const riderUser = store.findUserById(req.params.id);
      const admin = store.findUserById(req.auth!.userId)!;
      if (!rider || !riderUser) {
        res.status(404).json({ error: 'Rider not found.' });
        return;
      }
      const photoDoc = state.riderDocuments.find(
        (d) => d.riderId === rider.userId && d.docType === 'profile_photo' && d.fileUrl.trim(),
      );
      if (!photoDoc) {
        res.status(400).json({ error: 'This rider has not submitted a clear profile photo yet.' });
        return;
      }
      photoDoc.status = 'approved';
      riderUser.avatarUrl = photoDoc.fileUrl;
      riderUser.updatedAt = new Date().toISOString();

      store.addNotification({
        userId: rider.userId,
        title: 'Profile Picture Validated',
        message: 'Your submitted clear photo was validated by Admin and automatically set as your official Rider profile picture.',
        kind: 'verification',
      });
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'RIDER_PROFILE_PHOTO_VALIDATED',
        targetType: 'rider',
        targetId: rider.userId,
        details: `Validated clear profile photo for ${riderUser.fullName} and set as official avatar (${photoDoc.fileUrl})`,
      });
      store.save();
      hub.sendToUser(rider.userId, 'rider:verification_updated', {
        avatarUrl: riderUser.avatarUrl,
      });
      res.json({ user: toPublicUser(riderUser), photoDoc });
    },
  );

  router.get('/admin/bookings', requireAuth, requireRole(['admin']), (_req, res) => {
    const bookings = store.getState().bookings.map((b) => store.enrichBooking(b));
    res.json({ bookings });
  });

  router.get('/admin/transactions', requireAuth, requireRole(['admin']), (_req, res) => {
    const state = store.getState();
    res.json({ payments: state.payments, transactions: state.transactions });
  });

  router.post(
    '/admin/transactions/:id/refund',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const payment = state.payments.find((p) => p.id === req.params.id);
      if (!payment) {
        res.status(404).json({ error: 'Payment record not found.' });
        return;
      }
      if (payment.status !== 'paid') {
        res.status(400).json({ error: 'Only paid transactions can be refunded.' });
        return;
      }
      const now = new Date().toISOString();
      payment.status = 'refunded';
      const passenger = state.passengers.find((p) => p.userId === payment.userId);
      if (passenger) {
        passenger.walletBalance = roundCurrency(passenger.walletBalance + payment.amount);
      }
      if (payment.bookingId) {
        const booking = state.bookings.find((b) => b.id === payment.bookingId);
        if (booking) {
          booking.paymentStatus = 'refunded';
          booking.updatedAt = now;
        }
      }
      state.transactions.unshift({
        id: store.createId('tx'),
        paymentId: payment.id,
        bookingId: payment.bookingId,
        userId: payment.userId,
        riderId: null,
        direction: 'credit',
        category: 'refund',
        amount: payment.amount,
        description: `Admin refund processed for ${payment.receiptNumber}`,
        createdAt: now,
      });
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'PAYMENT_REFUNDED',
        targetType: 'payment',
        targetId: payment.id,
        details: `Refunded ₱${payment.amount.toFixed(2)} to user wallet`,
      });
      store.save();
      res.json({ payment });
    },
  );

  router.put(
    '/admin/fare-rules',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const body = req.body ?? {};
      const next = {
        ...state.fareRule,
        baseFare: Math.max(0.5, Number(body.baseFare ?? state.fareRule.baseFare)),
        perKmRate: Math.max(0.2, Number(body.perKmRate ?? state.fareRule.perKmRate)),
        perMinuteRate: Math.max(0, Number(body.perMinuteRate ?? state.fareRule.perMinuteRate)),
        minimumFare: Math.max(1, Number(body.minimumFare ?? state.fareRule.minimumFare)),
        waitingChargePerMin: Math.max(
          0,
          Number(body.waitingChargePerMin ?? state.fareRule.waitingChargePerMin),
        ),
        cancellationFee: Math.max(
          0,
          Number(body.cancellationFee ?? state.fareRule.cancellationFee),
        ),
        freeCancelWindowSec: Math.max(
          0,
          Number(body.freeCancelWindowSec ?? state.fareRule.freeCancelWindowSec),
        ),
        platformCommissionPct: Math.min(
          50,
          Math.max(0, Number(body.platformCommissionPct ?? state.fareRule.platformCommissionPct)),
        ),
        updatedAt: new Date().toISOString(),
      };
      state.fareRule = next;
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'FARE_RULES_UPDATED',
        targetType: 'fare_rule',
        targetId: next.id,
        details: `Base ₱${next.baseFare}, PerKm ₱${next.perKmRate}, Commission ${next.platformCommissionPct}%`,
      });
      store.save();
      hub.broadcastAll('config:updated', { fareRule: next, categories: state.rideCategories });
      res.json({ fareRule: next });
    },
  );

  router.put(
    '/admin/categories',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const categories = req.body?.categories as RideCategory[];
      if (!Array.isArray(categories) || categories.length === 0) {
        res.status(400).json({ error: 'Categories array is required.' });
        return;
      }
      state.rideCategories = categories;
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'CATEGORIES_UPDATED',
        targetType: 'ride_categories',
        targetId: 'all',
        details: `Updated ${categories.length} ride categories`,
      });
      store.save();
      hub.broadcastAll('config:updated', {
        fareRule: state.fareRule,
        categories: state.rideCategories,
      });
      res.json({ categories: state.rideCategories });
    },
  );

  router.put('/admin/settings', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    const state = store.getState();
    state.systemSettings = {
      ...state.systemSettings,
      ...req.body,
      updatedAt: new Date().toISOString(),
    };
    const admin = store.findUserById(req.auth!.userId)!;
    store.addAuditLog({
      actorId: admin.id,
      actorName: admin.fullName,
      actorRole: 'admin',
      action: 'SYSTEM_SETTINGS_UPDATED',
      targetType: 'settings',
      targetId: 'global',
      details: 'Updated platform configuration and support contacts',
    });
    store.save();
    hub.broadcastAll('config:updated', { settings: state.systemSettings });
    res.json({ settings: state.systemSettings });
  });

  router.get('/admin/tickets', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json({ tickets: store.getState().supportTickets });
  });

  router.patch(
    '/admin/tickets/:id',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const ticket = store.getState().supportTickets.find((t) => t.id === req.params.id);
      if (!ticket) {
        res.status(404).json({ error: 'Ticket not found.' });
        return;
      }
      if (req.body?.status) ticket.status = req.body.status;
      if (typeof req.body?.resolutionNotes === 'string') {
        ticket.resolutionNotes = req.body.resolutionNotes.trim();
      }
      ticket.updatedAt = new Date().toISOString();
      store.save();
      res.json({ ticket });
    },
  );

  router.get('/admin/audit-logs', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json({ auditLogs: store.getState().auditLogs });
  });

  router.get('/admin/reports/export', requireAuth, requireRole(['admin']), (_req, res) => {
    const state = store.getState();
    const header = [
      'BookingID',
      'Date',
      'Passenger',
      'Rider',
      'Pickup',
      'Destination',
      'DistanceKm',
      'FinalFare',
      'Commission',
      'RiderNet',
      'Status',
      'PaymentMethod',
      'PaymentStatus',
    ].join(',');
    const rows = state.bookings.map((b) => {
      const p = store.findUserById(b.passengerId)?.fullName ?? '';
      const r = b.riderId ? store.findUserById(b.riderId)?.fullName ?? '' : 'Unassigned';
      return [
        b.id,
        b.createdAt,
        `"${p.replace(/"/g, '""')}"`,
        `"${r.replace(/"/g, '""')}"`,
        `"${b.pickup.name.replace(/"/g, '""')}"`,
        `"${b.destination.name.replace(/"/g, '""')}"`,
        b.distanceKm,
        b.finalFare.toFixed(2),
        b.fareBreakdown.platformCommission.toFixed(2),
        b.fareBreakdown.riderNetEarnings.toFixed(2),
        b.status,
        b.paymentMethod,
        b.paymentStatus,
      ].join(',');
    });
    const csv = [header, ...rows].join('\n');
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', 'attachment; filename="rider-platform-report.csv"');
    res.send(csv);
  });

  // ==================== GAMIFICATION, REWARDS & LEADERBOARDS ====================

  router.get('/gamification/me', requireAuth, (req: AuthedRequest, res) => {
    const dashboard = gamification.getUserDashboard(req.auth!.userId);
    if (!dashboard) {
      res.status(404).json({ error: 'Reward account is only available for passengers and riders.' });
      return;
    }
    res.json(dashboard);
  });

  router.post(
    '/gamification/vouchers/:id/redeem',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const result = gamification.redeemVoucher(req.auth!.userId, req.params.id);
        hub.sendToUser(req.auth!.userId, 'gamification:updated', { userId: req.auth!.userId });
        res.status(201).json(result);
      } catch (err) {
        res.status(400).json({ error: err instanceof Error ? err.message : 'Unable to redeem voucher.' });
      }
    },
  );

  router.post(
    '/gamification/redemptions/:id/use',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const rec = state.voucherRedemptions.find(
        (v) => v.id === req.params.id && v.userId === req.auth!.userId,
      );
      if (!rec) {
        res.status(404).json({ error: 'Redeemed voucher not found.' });
        return;
      }
      if (rec.status !== 'available') {
        res.status(400).json({ error: `Voucher is already ${rec.status}.` });
        return;
      }
      if (new Date(rec.expiresAt).getTime() <= Date.now()) {
        rec.status = 'expired';
        store.save();
        res.status(400).json({ error: 'Voucher has expired.' });
        return;
      }
      rec.status = 'used';
      rec.usedAt = new Date().toISOString();
      store.save();
      hub.sendToUser(req.auth!.userId, 'gamification:updated', { userId: req.auth!.userId });
      res.json({ redemption: rec });
    },
  );

  router.get('/gamification/leaderboards', requireAuth, (req: AuthedRequest, res) => {
    const roleParam = req.query.role === 'rider' ? 'rider' : 'passenger';
    const defaultCat = roleParam === 'rider' ? 'overall_performance' : 'points_earned';
    const category = typeof req.query.category === 'string' && req.query.category.trim()
      ? req.query.category.trim()
      : defaultCat;
    const monthKey = typeof req.query.monthKey === 'string' && req.query.monthKey.trim()
      ? req.query.monthKey.trim()
      : undefined;
    res.json(gamification.getLeaderboard(roleParam, category, monthKey));
  });

  router.get('/gamification/awards', requireAuth, (_req, res) => {
    res.json({ monthlyAwards: store.getState().monthlyAwards });
  });

  // ==================== ADMIN GAMIFICATION MANAGEMENT ====================

  router.get('/admin/gamification/overview', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json(gamification.getAdminOverview());
  });

  router.put(
    '/admin/gamification/config',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const b = req.body ?? {};
      state.gamificationConfig = {
        ...state.gamificationConfig,
        passengerPointsPerRide: Math.max(1, Number(b.passengerPointsPerRide ?? state.gamificationConfig.passengerPointsPerRide)),
        riderPointsPerRide: Math.max(1, Number(b.riderPointsPerRide ?? state.gamificationConfig.riderPointsPerRide)),
        streakTargetDays: Math.max(2, Number(b.streakTargetDays ?? state.gamificationConfig.streakTargetDays)),
        streakBonusPoints: Math.max(0, Number(b.streakBonusPoints ?? state.gamificationConfig.streakBonusPoints)),
        referralBonusPoints: Math.max(0, Number(b.referralBonusPoints ?? state.gamificationConfig.referralBonusPoints)),
        fiveStarRatingBonus: Math.max(0, Number(b.fiveStarRatingBonus ?? state.gamificationConfig.fiveStarRatingBonus)),
        monthlyAwardBonusPoints: Math.max(0, Number(b.monthlyAwardBonusPoints ?? state.gamificationConfig.monthlyAwardBonusPoints)),
        riderScoreWeightRides: Math.max(0, Number(b.riderScoreWeightRides ?? state.gamificationConfig.riderScoreWeightRides)),
        riderScoreWeightRating: Math.max(0, Number(b.riderScoreWeightRating ?? state.gamificationConfig.riderScoreWeightRating)),
        riderScoreWeightReliability: Math.max(0, Number(b.riderScoreWeightReliability ?? state.gamificationConfig.riderScoreWeightReliability)),
        riderScoreWeightSafety: Math.max(0, Number(b.riderScoreWeightSafety ?? state.gamificationConfig.riderScoreWeightSafety)),
        promoCampaignName: typeof b.promoCampaignName === 'string' ? b.promoCampaignName.trim() : state.gamificationConfig.promoCampaignName,
        promoCampaignMultiplier: Math.max(1, Number(b.promoCampaignMultiplier ?? state.gamificationConfig.promoCampaignMultiplier)),
        promoCampaignActive: typeof b.promoCampaignActive === 'boolean' ? b.promoCampaignActive : state.gamificationConfig.promoCampaignActive,
        updatedAt: new Date().toISOString(),
      };
      gamification.recomputeLeaderboardsForMonth(currentMonthKey());
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'GAMIFICATION_CONFIG_UPDATED',
        targetType: 'gamification_config',
        targetId: 'global',
        details: `Updated gamification rules (promo=${state.gamificationConfig.promoCampaignActive ? `${state.gamificationConfig.promoCampaignMultiplier}x` : 'off'})`,
      });
      store.save();
      hub.broadcastAll('gamification:updated', { configUpdated: true });
      res.json({ config: state.gamificationConfig });
    },
  );

  router.put(
    '/admin/gamification/tiers',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const tiers = req.body?.tiers;
      if (!Array.isArray(tiers) || tiers.length === 0) {
        res.status(400).json({ error: 'Tiers array is required.' });
        return;
      }
      for (const incoming of tiers) {
        const existing = state.membershipTiers.find((t) => t.id === incoming.id);
        if (existing) {
          if (typeof incoming.name === 'string' && incoming.name.trim()) existing.name = incoming.name.trim();
          if (incoming.minPoints !== undefined) existing.minPoints = Math.max(0, Number(incoming.minPoints));
          if (incoming.minRides !== undefined) existing.minRides = Math.max(0, Number(incoming.minRides));
          if (incoming.minRating !== undefined) existing.minRating = Math.max(0, Math.min(5, Number(incoming.minRating)));
          if (incoming.pointsMultiplier !== undefined) existing.pointsMultiplier = Math.max(1, Number(incoming.pointsMultiplier));
          if (Array.isArray(incoming.benefits)) existing.benefits = incoming.benefits.map(String);
          if (typeof incoming.active === 'boolean') existing.active = incoming.active;
        }
      }
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'MEMBERSHIP_TIERS_UPDATED',
        targetType: 'membership_tiers',
        targetId: 'all',
        details: `Updated ${tiers.length} membership tier rule(s)`,
      });
      store.save();
      hub.broadcastAll('gamification:updated', { tiersUpdated: true });
      res.json({ tiers: state.membershipTiers });
    },
  );

  router.post(
    '/admin/gamification/vouchers',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const { role, title, description, pointsCost, discountPhp, minTierSlug = 'bronze', stock = 100, expiresAt } = req.body ?? {};
      if ((role !== 'passenger' && role !== 'rider') || typeof title !== 'string' || !title.trim()) {
        res.status(400).json({ error: 'Valid role and voucher title are required.' });
        return;
      }
      const voucher = {
        id: store.createId('vch'),
        role: role as 'passenger' | 'rider',
        title: title.trim(),
        description: typeof description === 'string' ? description.trim() : '',
        pointsCost: Math.max(10, Number(pointsCost ?? 100)),
        discountPhp: Math.max(5, Number(discountPhp ?? 25)),
        minTierSlug: (['bronze', 'silver', 'gold', 'platinum'].includes(minTierSlug) ? minTierSlug : 'bronze') as 'bronze' | 'silver' | 'gold' | 'platinum',
        stock: Math.max(1, Number(stock)),
        expiresAt: typeof expiresAt === 'string' && expiresAt ? expiresAt : new Date(Date.now() + 60 * 86400000).toISOString(),
        active: true,
      };
      state.rewardVouchers.unshift(voucher);
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'REWARD_VOUCHER_CREATED',
        targetType: 'voucher',
        targetId: voucher.id,
        details: `Created ${voucher.role} voucher "${voucher.title}" (${voucher.pointsCost} pts)`,
      });
      store.save();
      hub.broadcastAll('gamification:updated', { voucherId: voucher.id });
      res.status(201).json({ voucher });
    },
  );

  router.patch(
    '/admin/gamification/vouchers/:id',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const voucher = store.getState().rewardVouchers.find((v) => v.id === req.params.id);
      if (!voucher) {
        res.status(404).json({ error: 'Voucher not found.' });
        return;
      }
      const b = req.body ?? {};
      if (typeof b.active === 'boolean') voucher.active = b.active;
      if (typeof b.title === 'string' && b.title.trim()) voucher.title = b.title.trim();
      if (b.pointsCost !== undefined) voucher.pointsCost = Math.max(10, Number(b.pointsCost));
      if (b.stock !== undefined) voucher.stock = Math.max(0, Number(b.stock));
      store.save();
      hub.broadcastAll('gamification:updated', { voucherId: voucher.id });
      res.json({ voucher });
    },
  );

  router.post(
    '/admin/gamification/challenges',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const { role, title, description, cadence = 'weekly', metric = 'completed_rides', targetCount = 5, bonusPoints = 100, endsAt } = req.body ?? {};
      if ((role !== 'passenger' && role !== 'rider') || typeof title !== 'string' || !title.trim()) {
        res.status(400).json({ error: 'Valid role and challenge title are required.' });
        return;
      }
      const challenge = {
        id: store.createId('chg'),
        role: role as 'passenger' | 'rider',
        title: title.trim(),
        description: typeof description === 'string' ? description.trim() : '',
        cadence: (['daily', 'weekly', 'monthly'].includes(cadence) ? cadence : 'weekly') as 'daily' | 'weekly' | 'monthly',
        metric: (['completed_rides', 'five_star_trips', 'referrals'].includes(metric) ? metric : 'completed_rides') as 'completed_rides' | 'five_star_trips' | 'referrals',
        targetCount: Math.max(1, Number(targetCount)),
        bonusPoints: Math.max(10, Number(bonusPoints)),
        startsAt: new Date().toISOString(),
        endsAt: typeof endsAt === 'string' && endsAt ? endsAt : new Date(Date.now() + 14 * 86400000).toISOString(),
        active: true,
      };
      state.challenges.unshift(challenge);
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'GAMIFICATION_CHALLENGE_CREATED',
        targetType: 'challenge',
        targetId: challenge.id,
        details: `Created ${challenge.cadence} ${challenge.role} challenge "${challenge.title}"`,
      });
      store.save();
      hub.broadcastAll('gamification:updated', { challengeId: challenge.id });
      res.status(201).json({ challenge });
    },
  );

  router.patch(
    '/admin/gamification/challenges/:id',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const ch = store.getState().challenges.find((c) => c.id === req.params.id);
      if (!ch) {
        res.status(404).json({ error: 'Challenge not found.' });
        return;
      }
      if (typeof req.body?.active === 'boolean') ch.active = req.body.active;
      if (req.body?.bonusPoints !== undefined) ch.bonusPoints = Math.max(0, Number(req.body.bonusPoints));
      store.save();
      hub.broadcastAll('gamification:updated', { challengeId: ch.id });
      res.json({ challenge: ch });
    },
  );

  router.post(
    '/admin/gamification/awards/finalize',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const monthKey =
        typeof req.body?.monthKey === 'string' && /^\d{4}-\d{2}$/.test(req.body.monthKey)
          ? req.body.monthKey
          : currentMonthKey();
      const admin = store.findUserById(req.auth!.userId)!;
      const awards = gamification.finalizeMonthlyAwards(monthKey, {
        id: admin.id,
        name: admin.fullName,
        role: 'admin',
      });
      res.status(201).json({ monthKey, awards, allAwards: store.getState().monthlyAwards });
    },
  );

  router.post(
    '/admin/gamification/suspicious/:id/review',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      const state = store.getState();
      const tx = state.rewardTransactions.find((t) => t.id === req.params.id);
      if (!tx) {
        res.status(404).json({ error: 'Reward transaction not found.' });
        return;
      }
      const action = req.body?.action === 'revoke' ? 'revoke' : 'approve';
      tx.reviewed = true;
      if (action === 'approve') {
        tx.suspicious = false;
      } else if (tx.pointsDelta > 0) {
        const acc = state.rewardAccounts.find((a) => a.userId === tx.userId);
        if (acc) {
          acc.availablePoints = Math.max(0, acc.availablePoints - tx.pointsDelta);
          acc.lifetimePoints = Math.max(0, acc.lifetimePoints - tx.pointsDelta);
        }
        state.rewardTransactions.unshift({
          id: store.createId('rtx'),
          userId: tx.userId,
          bookingId: tx.bookingId,
          txType: 'admin_adjustment',
          pointsDelta: -tx.pointsDelta,
          description: `Revoked suspicious points from tx ${tx.id}`,
          suspicious: false,
          reviewed: true,
          createdAt: new Date().toISOString(),
        });
      }
      const admin = store.findUserById(req.auth!.userId)!;
      store.addAuditLog({
        actorId: admin.id,
        actorName: admin.fullName,
        actorRole: 'admin',
        action: 'SUSPICIOUS_REWARD_REVIEWED',
        targetType: 'reward_transaction',
        targetId: tx.id,
        details: `Admin ${action}d suspicious reward tx ${tx.id} (${tx.pointsDelta} pts)`,
      });
      store.save();
      res.json({ transaction: tx, action });
    },
  );

  // ==================== PA-SUGO (BUY & DELIVER) ROUTES ====================

  function handlePasugoError(res: Response, err: unknown) {
    if (err instanceof PasugoError) {
      res.status(err.statusCode).json({
        error: err.message,
        ...(err.code ? { code: err.code } : {}),
        ...(err.extra ?? {}),
      });
      return;
    }
    res.status(400).json({ error: err instanceof Error ? err.message : 'Pa-Sugo operation failed.' });
  }

  router.get('/pasugo/directory', requireAuth, (req, res) => {
    const state = store.getState();
    const q = typeof req.query.q === 'string' ? req.query.q.trim().toLowerCase() : '';
    const cat = typeof req.query.category === 'string' ? req.query.category.trim() : '';
    const stores = state.pasugoStores.filter((s) => {
      if (!s.active) return false;
      if (cat && cat !== 'All' && s.category !== cat) return false;
      if (q && !s.name.toLowerCase().includes(q) && !s.barangay.toLowerCase().includes(q) && !s.category.toLowerCase().includes(q)) {
        return false;
      }
      return true;
    });
    res.json({ stores, config: state.pasugoConfig });
  });

  router.get(
    '/pasugo/recommendations',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      const lat =
        typeof req.query.lat === 'string' && req.query.lat.trim() !== ''
          ? Number(req.query.lat)
          : undefined;
      const lng =
        typeof req.query.lng === 'string' && req.query.lng.trim() !== ''
          ? Number(req.query.lng)
          : undefined;
      res.json(pasugo.getPassengerRecommendations(req.auth!.userId, lat, lng));
    },
  );

  router.post('/pasugo/estimate', requireAuth, (req, res) => {
    try {
      const { storeLocation, deliveryLocation, items = [], serviceMode = 'standard' } = req.body ?? {};
      if (!storeLocation?.lat || !deliveryLocation?.lat) {
        res.status(400).json({ error: 'Store location and delivery location are required.' });
        return;
      }
      res.json(pasugo.estimateOrder({ storeLocation, deliveryLocation, items, serviceMode }));
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post('/pasugo/requests', requireAuth, requireRole(['passenger']), (req: AuthedRequest, res) => {
    try {
      const created = pasugo.createRequest(req.auth!.userId, req.body ?? {});
      res.status(201).json(created);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.get('/pasugo/requests/my', requireAuth, requireRole(['passenger']), (req: AuthedRequest, res) => {
    const requests = store
      .getState()
      .pasugoRequests.filter((r) => r.customerId === req.auth!.userId)
      .map((r) => pasugo.enrichRequest(r));
    res.json({ requests });
  });

  router.post(
    '/pasugo/requests/:id/substitutions/:subId/respond',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      try {
        const updated = pasugo.respondToSubstitution(
          req.auth!.userId,
          req.params.id,
          req.params.subId,
          Boolean(req.body?.approved),
        );
        res.json(updated);
      } catch (err) {
        handlePasugoError(res, err);
      }
    },
  );

  router.post(
    '/pasugo/requests/:id/confirm-delivery',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      try {
        const completed = pasugo.confirmDeliveryAndPay(req.auth!.userId, req.params.id);
        messenger.updateContextStatus(
          'pasugo',
          req.params.id,
          'completed',
          'Pa-Sugo delivery confirmed and completed! Conversation history preserved.',
          req.auth!.userId,
        );
        res.json(completed);
      } catch (err) {
        handlePasugoError(res, err);
      }
    },
  );

  router.post('/pasugo/requests/:id/cancel', requireAuth, (req: AuthedRequest, res) => {
    try {
      const updated = pasugo.cancelRequest(
        req.auth!.userId,
        req.auth!.role,
        req.params.id,
        typeof req.body?.reason === 'string' ? req.body.reason : '',
      );
      messenger.updateContextStatus(
        'pasugo',
        req.params.id,
        'cancelled',
        'Pa-Sugo order cancelled. Conversation history preserved.',
        req.auth!.userId,
      );
      res.json(updated);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post('/pasugo/requests/:id/messages', requireAuth, (req: AuthedRequest, res) => {
    try {
      const msg = pasugo.sendMessage(
        req.auth!.userId,
        req.auth!.role,
        req.params.id,
        typeof req.body?.message === 'string' ? req.body.message : '',
      );
      res.status(201).json({ message: msg });
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  // Rider Pa-Sugo endpoints
  router.get('/pasugo/rider/requests', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    const state = store.getState();
    const rider = state.riders.find((r) => r.userId === req.auth!.userId);
    if (!rider) {
      res.status(404).json({ error: 'Rider profile not found.' });
      return;
    }
    const myRequests = state.pasugoRequests
      .filter((p) => p.riderId === rider.userId)
      .map((p) => pasugo.enrichRequest(p));
    const availableRequests =
      rider.verificationStatus === 'approved' && rider.isOnline
        ? state.pasugoRequests
            .filter(
              (p) =>
                p.status === 'searching_for_rider' &&
                p.riderId === null &&
                !p.declinedByRiderIds.includes(rider.userId),
            )
            .map((p) => pasugo.enrichRequest(p))
        : [];
    res.json({
      verificationBlocked: rider.verificationStatus !== 'approved',
      availableRequests,
      myRequests,
    });
  });

  router.post('/pasugo/rider/requests/:id/accept', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    try {
      const accepted = pasugo.acceptRequest(req.auth!.userId, req.params.id);
      const rawPasugo = store.getState().pasugoRequests.find((p) => p.id === req.params.id);
      if (rawPasugo) {
        messenger.ensureConversationForPasugo(rawPasugo);
      }
      res.json(accepted);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post('/pasugo/rider/requests/:id/decline', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    try {
      res.json(pasugo.declineRequest(req.auth!.userId, req.params.id));
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post('/pasugo/rider/requests/:id/status', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    try {
      const updated = pasugo.updateRiderStatus(
        req.auth!.userId,
        req.params.id,
        req.body?.status,
        typeof req.body?.note === 'string' ? req.body.note : undefined,
      );
      res.json(updated);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post(
    '/pasugo/rider/requests/:id/items/:itemId/unavailable',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      try {
        const updated = pasugo.reportUnavailableAndSuggest(
          req.auth!.userId,
          req.params.id,
          req.params.itemId,
          req.body ?? {},
        );
        res.json(updated);
      } catch (err) {
        handlePasugoError(res, err);
      }
    },
  );

  router.post('/pasugo/rider/requests/:id/receipt', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    try {
      const updated = pasugo.submitReceipt(req.auth!.userId, req.params.id, req.body ?? {});
      res.json(updated);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  // Admin Pa-Sugo Management endpoints
  router.get('/admin/pasugo/overview', requireAuth, requireRole(['admin']), (req, res) => {
    res.json(
      pasugo.getAdminOverview({
        status: typeof req.query.status === 'string' ? req.query.status : undefined,
        barangay: typeof req.query.barangay === 'string' ? req.query.barangay : undefined,
        riderId: typeof req.query.riderId === 'string' ? req.query.riderId : undefined,
        customerId: typeof req.query.customerId === 'string' ? req.query.customerId : undefined,
        dateFrom: typeof req.query.dateFrom === 'string' ? req.query.dateFrom : undefined,
        dateTo: typeof req.query.dateTo === 'string' ? req.query.dateTo : undefined,
      }),
    );
  });

  router.put('/admin/pasugo/config', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      res.json({ config: pasugo.adminUpdateConfig(req.auth!.userId, req.body ?? {}) });
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post('/admin/pasugo/receipts/:id/verify', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const updated = pasugo.adminVerifyReceipt(req.auth!.userId, req.params.id, {
        verified: req.body?.verified !== false,
        discrepancyFlagged: typeof req.body?.discrepancyFlagged === 'boolean' ? req.body.discrepancyFlagged : undefined,
        adminNotes: typeof req.body?.adminNotes === 'string' ? req.body.adminNotes : undefined,
      });
      res.json(updated);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  router.post('/admin/pasugo/requests/:id/refund', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const updated = pasugo.adminRefundRequest(
        req.auth!.userId,
        req.params.id,
        typeof req.body?.notes === 'string' ? req.body.notes : '',
      );
      res.json(updated);
    } catch (err) {
      handlePasugoError(res, err);
    }
  });

  // ==================== REAL-TIME IN-APP MESSENGER (TEXT & PHOTO ONLY) ====================

  const handleMessengerError = (res: Response, err: unknown) => {
    if (err instanceof MessengerError) {
      res.status(err.statusCode).json({ error: err.message, code: err.code });
      return;
    }
    res.status(400).json({ error: err instanceof Error ? err.message : 'Messaging request failed.' });
  };

  router.get('/messenger/conversations', requireAuth, requireRole(['passenger', 'rider']), (req: AuthedRequest, res) => {
    try {
      const search = typeof req.query.search === 'string' ? req.query.search : undefined;
      const includeArchived = req.query.includeArchived === '1' || req.query.includeArchived === 'true';
      res.json(messenger.listConversations(req.auth!.userId, { search, includeArchived }));
    } catch (err) {
      handleMessengerError(res, err);
    }
  });

  router.post('/messenger/conversations/context', requireAuth, requireRole(['passenger', 'rider']), (req: AuthedRequest, res) => {
    try {
      const contextType = req.body?.contextType === 'pasugo' ? 'pasugo' : 'ride';
      const contextId = typeof req.body?.contextId === 'string' ? req.body.contextId.trim() : '';
      if (!contextId) {
        res.status(400).json({ error: 'contextId is required.' });
        return;
      }
      res.json({
        conversation: messenger.openOrGetByContext(req.auth!.userId, contextType, contextId),
      });
    } catch (err) {
      handleMessengerError(res, err);
    }
  });

  router.get('/messenger/conversations/:id/messages', requireAuth, requireRole(['passenger', 'rider']), (req: AuthedRequest, res) => {
    try {
      const limit = req.query.limit ? Number(req.query.limit) : undefined;
      const beforeId = typeof req.query.beforeId === 'string' ? req.query.beforeId : undefined;
      res.json(messenger.getMessages(req.params.id, req.auth!.userId, { limit, beforeId }));
    } catch (err) {
      handleMessengerError(res, err);
    }
  });

  router.post('/messenger/conversations/:id/messages', requireAuth, requireRole(['passenger', 'rider']), (req: AuthedRequest, res) => {
    try {
      const result = messenger.sendMessage(req.params.id, req.auth!.userId, req.body ?? {});
      res.status(201).json(result);
    } catch (err) {
      handleMessengerError(res, err);
    }
  });

  router.post('/messenger/conversations/:id/read', requireAuth, requireRole(['passenger', 'rider']), (req: AuthedRequest, res) => {
    try {
      res.json(messenger.markConversationRead(req.params.id, req.auth!.userId));
    } catch (err) {
      handleMessengerError(res, err);
    }
  });

  router.post(
    '/messenger/conversations/:id/messages/:messageId/react',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const updated = messenger.toggleReaction(
          req.params.id,
          req.params.messageId,
          req.auth!.userId,
          req.body?.reactionKey,
        );
        res.json({ message: updated });
      } catch (err) {
        handleMessengerError(res, err);
      }
    },
  );

  router.patch(
    '/messenger/conversations/:id/preferences',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const updated = messenger.updatePreferences(req.params.id, req.auth!.userId, {
          muted: typeof req.body?.muted === 'boolean' ? req.body.muted : undefined,
          archived: typeof req.body?.archived === 'boolean' ? req.body.archived : undefined,
          notificationsEnabled:
            typeof req.body?.notificationsEnabled === 'boolean'
              ? req.body.notificationsEnabled
              : undefined,
        });
        res.json({ conversation: updated });
      } catch (err) {
        handleMessengerError(res, err);
      }
    },
  );

  router.post(
    '/messenger/conversations/:id/report',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const report = messenger.reportConversation(req.params.id, req.auth!.userId, {
          messageId: typeof req.body?.messageId === 'string' ? req.body.messageId : undefined,
          reason: typeof req.body?.reason === 'string' ? req.body.reason : '',
          details: typeof req.body?.details === 'string' ? req.body.details : '',
        });
        res.status(201).json({ report });
      } catch (err) {
        handleMessengerError(res, err);
      }
    },
  );

  // Authorized private photo streaming (strictly validates participant or audited admin)
  router.get('/messenger/attachments/:id', (req, res) => {
    try {
      const token =
        extractBearerToken(req) ??
        (typeof req.query.token === 'string' ? req.query.token.trim() : null);
      if (!token) {
        res.status(401).json({ error: 'Authentication required to view private conversation photo.' });
        return;
      }
      const payload = verifyToken(token);
      if (!payload) {
        res.status(401).json({ error: 'Invalid or expired token.' });
        return;
      }
      const file = messenger.getAuthorizedAttachmentFile(
        req.params.id,
        payload.sub,
        payload.role,
      );
      res.setHeader('Content-Type', file.mimeType);
      res.setHeader('Cache-Control', 'private, max-age=3600');
      res.sendFile(file.fullPath);
    } catch (err) {
      handleMessengerError(res, err);
    }
  });

  // Admin Messaging Moderation & Policy endpoints (privacy-preserving audited access)
  router.get('/admin/messenger/overview', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json(messenger.adminOverview());
  });

  router.post(
    '/admin/messenger/conversations/:id/inspect',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      try {
        const reason = typeof req.body?.auditReason === 'string' ? req.body.auditReason : '';
        res.json(
          messenger.adminInspectReportedConversation(
            req.auth!.userId,
            req.params.id,
            reason,
          ),
        );
      } catch (err) {
        handleMessengerError(res, err);
      }
    },
  );

  router.patch(
    '/admin/messenger/reports/:id',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      try {
        const updated = messenger.adminResolveReport(req.auth!.userId, req.params.id, {
          status: req.body?.status ?? 'resolved',
          resolutionNotes: typeof req.body?.resolutionNotes === 'string' ? req.body.resolutionNotes : '',
          actionOnReportedUser: req.body?.actionOnReportedUser ?? 'none',
        });
        res.json({ report: updated });
      } catch (err) {
        handleMessengerError(res, err);
      }
    },
  );

  router.put(
    '/admin/messenger/config',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      try {
        res.json({ config: messenger.adminUpdateConfig(req.auth!.userId, req.body ?? {}) });
      } catch (err) {
        handleMessengerError(res, err);
      }
    },
  );

  router.patch('/profile/security', requireAuth, async (req: AuthedRequest, res) => {
    const user = store.findUserById(req.auth!.userId);
    if (!user) {
      res.status(404).json({ error: 'Account not found.' });
      return;
    }
    if (typeof req.body?.twoFactorEnabled === 'boolean') {
      user.twoFactorEnabled = req.body.twoFactorEnabled;
      user.updatedAt = new Date().toISOString();
      store.addAuditLog({
        actorId: user.id,
        actorName: user.fullName,
        actorRole: user.role,
        action: user.twoFactorEnabled ? 'EMAIL_2FA_ENABLED' : 'EMAIL_2FA_DISABLED',
        targetType: 'user',
        targetId: user.id,
        details: `Email 2FA set to ${user.twoFactorEnabled}`,
      });
      store.save();
      await mailer.sendSecurityAlertEmail({
        to: user.email,
        fullName: user.fullName,
        eventTitle: user.twoFactorEnabled
          ? 'Email Two-Factor Authentication Enabled'
          : 'Email Two-Factor Authentication Disabled',
        details: user.twoFactorEnabled
          ? 'Your account will now require a 6-digit email OTP verification code on a separate step after password sign-in.'
          : 'Email Two-Factor Authentication has been turned off on your account.',
      });
    }
    res.json({
      ...buildAuthSessionPayload(user.id),
      emailDelivery: mailer.getStatusSummary(),
    });
  });

  router.get('/admin/email-status', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json(mailer.getStatusSummary());
  });

  router.get('/weather/current', async (req, res) => {
    try {
      const force = req.query.refresh === '1' || req.query.refresh === 'true';
      const data = await weather.getCurrentWeather(force);
      res.json(data);
    } catch (err) {
      res.status(500).json({
        error: err instanceof Error ? err.message : 'Unable to fetch weather update.',
      });
    }
  });

  router.get('/admin/pasugo/reports/export', requireAuth, requireRole(['admin']), (_req, res) => {
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', 'attachment; filename="pasugo-transactions-report.csv"');
    res.send(pasugo.exportCsvReport());
  });

  // ==================== TAGOLOAN RUSH OPERATIONS, DIRECTORIES & CUSTOMER-CHOICE BOARD ====================

  const handleRushError = (res: Response, err: unknown) => {
    if (err instanceof RushServiceError) {
      res.status(err.statusCode).json({ error: err.message, code: err.code });
      return;
    }
    res.status(500).json({
      error: err instanceof Error ? err.message : 'Tagoloan Rush operation failed.',
    });
  };

  // Public / Authenticated Directories
  router.get('/rush/directory', (_req, res) => {
    res.json({
      barangays: rush.listBarangays(),
      serviceAreas: rush.listServiceAreas(),
      terminals: rush.listTerminals(),
      farePolicies: rush.listFarePolicies(),
      announcements: rush.listAnnouncements('all', true),
    });
  });

  router.get('/rush/announcements', requireAuth, (req: AuthedRequest, res) => {
    const audience =
      req.auth!.role === 'rider'
        ? 'riders'
        : req.auth!.role === 'passenger'
          ? 'customers'
          : 'all';
    res.json({ announcements: rush.listAnnouncements(audience, req.auth!.role !== 'admin') });
  });

  // Customer-Choice Service Request Board
  router.post('/rush/requests', requireAuth, requireRole(['passenger']), (req: AuthedRequest, res) => {
    try {
      const created = rush.createServiceRequest(req.auth!.userId, req.body ?? {});
      res.status(201).json({ request: created });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.get('/rush/requests/my', requireAuth, requireRole(['passenger']), (req: AuthedRequest, res) => {
    res.json({ requests: rush.listServiceRequestsForCustomer(req.auth!.userId) });
  });

  router.get('/rush/rider/requests', requireAuth, requireRole(['rider']), (req: AuthedRequest, res) => {
    res.json({ requests: rush.listServiceRequestsForRider(req.auth!.userId) });
  });

  router.post(
    '/rush/rider/requests/:id/respond',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      try {
        const result = rush.respondToServiceRequest(req.auth!.userId, req.params.id, req.body ?? {});
        res.status(201).json(result);
      } catch (err) {
        handleRushError(res, err);
      }
    },
  );

  router.post(
    '/rush/rider/location-report',
    requireAuth,
    requireRole(['rider']),
    (req: AuthedRequest, res) => {
      try {
        const result = rush.riderReportLocation(req.auth!.userId, req.body ?? {});
        res.json(result);
      } catch (err) {
        handleRushError(res, err);
      }
    },
  );

  router.post(
    '/rush/requests/:id/responses/:responseId/chat',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const conversation = rush.openPrivateChatForResponse(
          req.auth!.userId,
          req.auth!.role,
          req.params.id,
          req.params.responseId,
          messenger,
        );
        res.json({ conversation });
      } catch (err) {
        handleRushError(res, err);
      }
    },
  );

  router.post(
    '/rush/requests/:id/confirm-rider',
    requireAuth,
    requireRole(['passenger']),
    (req: AuthedRequest, res) => {
      try {
        const responseId = String(req.body?.responseId ?? '').trim();
        if (!responseId) {
          res.status(400).json({ error: 'responseId is required to confirm your chosen rider.' });
          return;
        }
        const updated = rush.confirmRiderSelection(
          req.auth!.userId,
          req.params.id,
          responseId,
          messenger,
        );
        res.json({ request: updated });
      } catch (err) {
        handleRushError(res, err);
      }
    },
  );

  router.post(
    '/rush/requests/:id/status',
    requireAuth,
    requireRole(['passenger', 'rider', 'admin']),
    (req: AuthedRequest, res) => {
      try {
        const nextStatus = req.body?.status;
        const note = typeof req.body?.note === 'string' ? req.body.note : undefined;
        const updated = rush.updateServiceRequestStatus(
          req.auth!.userId,
          req.auth!.role,
          req.params.id,
          nextStatus,
          note,
        );
        res.json({ request: updated });
      } catch (err) {
        handleRushError(res, err);
      }
    },
  );

  // Admin Tagoloan Rush Command Center APIs
  router.get('/admin/rush/overview', requireAuth, requireRole(['admin']), (_req, res) => {
    res.json({
      metrics: rush.getAdminDashboardMetrics(),
      barangays: rush.listBarangays(),
      serviceAreas: rush.listServiceAreas(),
      terminals: rush.listTerminals(),
      farePolicies: rush.listFarePolicies(),
      farePolicyHistory: rush.listFarePolicyHistory(),
      announcements: rush.listAnnouncements('all', false),
      verificationSources: rush.listVerificationSources(),
      serviceRequests: rush.listServiceRequestsForAdmin(),
    });
  });

  router.post('/admin/rush/terminals', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const terminal = rush.adminCreateTerminal(req.auth!.userId, req.body ?? {});
      res.status(201).json({ terminal });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.patch('/admin/rush/terminals/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const terminal = rush.adminUpdateTerminal(req.auth!.userId, req.params.id, req.body ?? {});
      res.json({ terminal });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.delete('/admin/rush/terminals/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      res.json(rush.adminDeleteTerminal(req.auth!.userId, req.params.id));
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.put('/admin/rush/service-areas/:barangayId', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const serviceArea = rush.adminUpdateServiceArea(
        req.auth!.userId,
        req.params.barangayId,
        req.body ?? {},
      );
      res.json({ serviceArea });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.put('/admin/rush/fare-policies/:serviceType', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const policy = rush.adminUpdateFarePolicy(
        req.auth!.userId,
        req.params.serviceType as 'pasakay' | 'pasugo' | 'pabili' | 'pickup',
        req.body ?? {},
      );
      res.json({ farePolicy: policy });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.post('/admin/rush/announcements', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const announcement = rush.adminCreateAnnouncement(req.auth!.userId, req.body ?? {});
      res.status(201).json({ announcement });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.patch('/admin/rush/announcements/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const announcement = rush.adminUpdateAnnouncement(req.auth!.userId, req.params.id, req.body ?? {});
      res.json({ announcement });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.delete('/admin/rush/announcements/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      res.json(rush.adminDeleteAnnouncement(req.auth!.userId, req.params.id));
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.post('/admin/rush/verification-sources', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const record = rush.adminUpsertVerificationSource(req.auth!.userId, req.body ?? {});
      res.status(201).json({ record });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.patch('/admin/rush/verification-sources/:id', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const record = rush.adminUpsertVerificationSource(
        req.auth!.userId,
        req.body ?? {},
        req.params.id,
      );
      res.json({ record });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  router.patch('/admin/rush/riders/:id/credentials', requireAuth, requireRole(['admin']), (req: AuthedRequest, res) => {
    try {
      const rider = rush.adminUpdateRiderCredentials(req.auth!.userId, req.params.id, req.body ?? {});
      res.json({ rider });
    } catch (err) {
      handleRushError(res, err);
    }
  });

  // ==================== INTERACTIVE FIRST-TIME ONBOARDING & TUTORIAL APIs ====================

  const handleOnboardingError = (res: Response, err: unknown) => {
    if (err instanceof OnboardingError) {
      res.status(err.statusCode).json({ error: err.message, code: err.code });
      return;
    }
    res.status(500).json({
      error: err instanceof Error ? err.message : 'Onboarding request failed.',
    });
  };

  router.get(
    '/onboarding/me',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const role = req.auth!.role as 'passenger' | 'rider';
        res.json(onboarding.getForUser(req.auth!.userId, role));
      } catch (err) {
        handleOnboardingError(res, err);
      }
    },
  );

  router.patch(
    '/onboarding/progress',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const role = req.auth!.role as 'passenger' | 'rider';
        const progress = onboarding.updateProgress(
          req.auth!.userId,
          role,
          req.body ?? {},
        );
        res.json({ progress });
      } catch (err) {
        handleOnboardingError(res, err);
      }
    },
  );

  router.post(
    '/onboarding/reset',
    requireAuth,
    requireRole(['passenger', 'rider']),
    (req: AuthedRequest, res) => {
      try {
        const role = req.auth!.role as 'passenger' | 'rider';
        const progress = onboarding.resetProgress(req.auth!.userId, role);
        res.json({ progress });
      } catch (err) {
        handleOnboardingError(res, err);
      }
    },
  );

  router.get(
    '/admin/onboarding/config',
    requireAuth,
    requireRole(['admin']),
    (_req, res) => {
      res.json(onboarding.adminGetConfig());
    },
  );

  router.put(
    '/admin/onboarding/config',
    requireAuth,
    requireRole(['admin']),
    (req: AuthedRequest, res) => {
      try {
        const config = onboarding.adminUpdateConfig(
          req.auth!.userId,
          req.body ?? {},
        );
        res.json({ config });
      } catch (err) {
        handleOnboardingError(res, err);
      }
    },
  );

  return router;
}

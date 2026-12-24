import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import crypto from 'node:crypto';
import { createRiderApp } from '../server';
import { setGcashOcrExtractorForTests } from './gcashVerifier';
import { setPayMongoClientForTests } from './paymongo';
import { METRO_LOCATIONS, RiderStore } from './store';

function makeValidPngDataUrl(width = 720, height = 1280, seedByte = 0x42): string {
  // Valid PNG header (8 bytes) + IHDR chunk (25 bytes) + padded dummy payload (>= 2500 bytes)
  const buf = Buffer.alloc(3000, seedByte);
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]).copy(buf, 0);
  buf.writeUInt32BE(13, 8);
  buf.write('IHDR', 12, 'ascii');
  buf.writeUInt32BE(width, 16);
  buf.writeUInt32BE(height, 20);
  return `data:image/png;base64,${buf.toString('base64')}`;
}

async function startTestServer() {
  // Never hit live SMTP/Brevo/Resend from automated unit tests
  delete process.env.SMTP_HOST;
  delete process.env.SMTP_USER;
  delete process.env.SMTP_PASS;
  delete process.env.BREVO_API_KEY;
  delete process.env.RESEND_API_KEY;
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'rider-realgps-'));
  const dbPath = path.join(tmpDir, 'db.json');
  const { app, store, hub } = createRiderApp(dbPath);
  const server = http.createServer(app);
  hub.attach(server);
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address() as { port: number };
  const baseUrl = `http://127.0.0.1:${address.port}`;
  return {
    baseUrl,
    store,
    cleanup: () => {
      hub.close();
      server.close();
      fs.rmSync(tmpDir, { recursive: true, force: true });
    },
  };
}

async function api(baseUrl: string, pathUrl: string, opts: RequestInit & { token?: string } = {}) {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...(opts.token ? { Authorization: `Bearer ${opts.token}` } : {}),
  };
  const res = await fetch(`${baseUrl}${pathUrl}`, { ...opts, headers });
  const data = await res.json().catch(() => ({}));
  return { status: res.status, data };
}

test('Real-only GPS: stationary riders never drift on tickLiveFleet, and only real movement updates speed & trail', async () => {
  const srv = await startTestServer();
  try {
    const pasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'muhammad@rider.app', password: 'Passenger123!' }),
    });
    const carlosLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'carlos@rider.app', password: 'Rider123!' }),
    });
    assert.equal(pasLogin.status, 200);
    assert.equal(carlosLogin.status, 200);

    const created = await api(srv.baseUrl, '/api/bookings', {
      method: 'POST',
      token: pasLogin.data.token,
      body: JSON.stringify({
        pickup: METRO_LOCATIONS[0],
        destination: METRO_LOCATIONS[1],
        categoryId: 'cat_premium',
      }),
    });
    assert.equal(created.status, 201);
    const bookingId = created.data.id;

    const accepted = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/accept`, {
      method: 'POST',
      token: carlosLogin.data.token,
    });
    assert.equal(accepted.status, 200);

    // Record exact starting coordinates
    const before = srv.store.getLiveFleetSnapshot();
    const txBefore = before.activeTransactions.find((t) => t.bookingId === bookingId)!;
    const startLat = txBefore.currentLat;
    const startLng = txBefore.currentLng;

    // Tick multiple times WITHOUT rider moving — coordinates MUST NOT change!
    for (let i = 0; i < 5; i++) {
      const tick = srv.store.tickLiveFleet();
      const txTick = tick.activeTransactions.find((t) => t.bookingId === bookingId)!;
      assert.equal(txTick.currentLat, startLat);
      assert.equal(txTick.currentLng, startLng);
    }

    // Rider reports identical GPS point -> stays stationary (0 km/h)
    const sameGps = await api(srv.baseUrl, '/api/rider/location', {
      method: 'POST',
      token: carlosLogin.data.token,
      body: JSON.stringify({ lat: startLat, lng: startLng }),
    });
    assert.equal(sameGps.status, 200);
    assert.equal(sameGps.data.currentLocation.speedKmh, 0);

    // Rider physically moves ~150m north-east -> real speed > 0 & coordinates update
    const movedGps = await api(srv.baseUrl, '/api/rider/location', {
      method: 'POST',
      token: carlosLogin.data.token,
      body: JSON.stringify({ lat: startLat + 0.0012, lng: startLng + 0.0008 }),
    });
    assert.equal(movedGps.status, 200);
    assert.ok(movedGps.data.currentLocation.speedKmh > 0);
    assert.equal(movedGps.data.currentLocation.lat, Number((startLat + 0.0012).toFixed(6)));
  } finally {
    srv.cleanup();
  }
});

test('App Version & Admin Force Update API updates release config cleanly', async () => {
  const srv = await startTestServer();
  try {
    const ver = await api(srv.baseUrl, '/api/app-version');
    assert.equal(ver.status, 200);
    assert.equal(ver.data.latestVersion, '1.0.7');
    assert.equal(ver.data.buildNumber, 8);
    assert.equal(ver.data.forceUpdate, true);

    const bootstrap = await api(srv.baseUrl, '/api/config/bootstrap');
    assert.equal(bootstrap.status, 200);
    assert.equal(bootstrap.data.appRelease.latestVersion, '1.0.7');

    // Bootstrap admin and publish v1.1.0 build 2
    const adminReg = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Ops Admin',
        email: 'ops@tagoloan.ph',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminReg.status, 201);

    const patch = await api(srv.baseUrl, '/api/admin/app-release', {
      method: 'PATCH',
      token: adminReg.data.token,
      body: JSON.stringify({
        latestVersion: '1.1.0',
        minSupportedVersion: '1.1.0',
        buildNumber: 2,
        minBuildNumber: 2,
        forceUpdate: true,
        releaseNotes: 'Mandatory real-GPS and Pasa-Buy release',
      }),
    });
    assert.equal(patch.status, 200);
    assert.equal(patch.data.appRelease.latestVersion, '1.1.0');
    assert.equal(patch.data.appRelease.buildNumber, 2);

    const verAfter = await api(srv.baseUrl, '/api/app-version');
    assert.equal(verAfter.data.latestVersion, '1.1.0');
    assert.equal(verAfter.data.buildNumber, 2);
  } finally {
    srv.cleanup();
  }
});

test('Production mode starts with clean real-operations state (no demo fake accounts or trips)', () => {
  const prevEnv = process.env.NODE_ENV;
  const prevSeed = process.env.SEED_DEMO_DATA;
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'rider-prodseed-'));
  try {
    process.env.NODE_ENV = 'production';
    delete process.env.SEED_DEMO_DATA;
    const prodStore = new RiderStore(path.join(tmpDir, 'prod.json'));
    const st = prodStore.getState();
    assert.equal(st.users.length, 0);
    assert.equal(st.riders.length, 0);
    assert.equal(st.bookings.length, 0);
    assert.equal(st.barangays.length, 10);
    assert.ok(st.appRelease.latestVersion.length > 0);
  } finally {
    process.env.NODE_ENV = prevEnv;
    if (prevSeed !== undefined) process.env.SEED_DEMO_DATA = prevSeed;
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

test('Customer Service & App Upgrade Feedback is strictly auth-only (blocked outside) and supports Admin data gathering & replies', async () => {
  const srv = await startTestServer();
  try {
    // 1. Outside/unauthenticated requests MUST be rejected (401)
    const unauthPost = await api(srv.baseUrl, '/api/feedback', {
      method: 'POST',
      body: JSON.stringify({
        category: 'app_upgrade',
        rating: 5,
        subject: 'Public spam attempt',
        comment: 'Should never be accepted without an account.',
      }),
    });
    assert.equal(unauthPost.status, 401);

    const unauthGet = await api(srv.baseUrl, '/api/feedback/my');
    assert.equal(unauthGet.status, 401);

    // 2. Signed-in passenger submits app upgrade request
    const pasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'muhammad@rider.app', password: 'Passenger123!' }),
    });
    assert.equal(pasLogin.status, 200);

    const submitted = await api(srv.baseUrl, '/api/feedback', {
      method: 'POST',
      token: pasLogin.data.token,
      body: JSON.stringify({
        category: 'app_upgrade',
        rating: 5,
        subject: 'Add favorite Pasa-Buy store shortcuts',
        comment: 'Would love one-tap Pasa-Buy favorites for Poblacion stores.',
        desiredFeature: 'Favorite store quick pins',
        priority: 'high',
      }),
    });
    assert.equal(submitted.status, 201);
    const feedbackId = submitted.data.feedback.id;
    assert.equal(submitted.data.feedback.userRole, 'passenger');

    // Passenger cannot read Admin overview
    const forbiddenAdmin = await api(srv.baseUrl, '/api/admin/feedback', {
      token: pasLogin.data.token,
    });
    assert.equal(forbiddenAdmin.status, 403);

    // 3. Admin reads data-gathering summary and replies
    const adminReg = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Ops Admin',
        email: 'admin-fb@tagoloan.ph',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminReg.status, 201);

    const adminList = await api(srv.baseUrl, '/api/admin/feedback', {
      token: adminReg.data.token,
    });
    assert.equal(adminList.status, 200);
    assert.equal(adminList.data.summary.total, 1);
    assert.equal(adminList.data.summary.upgradeRequestsCount, 1);
    assert.equal(adminList.data.summary.avgRating, 5);

    const replied = await api(srv.baseUrl, `/api/admin/feedback/${feedbackId}`, {
      method: 'PATCH',
      token: adminReg.data.token,
      body: JSON.stringify({
        status: 'planned',
        adminReply: 'Great suggestion! Planned for Tagoloan Rides v1.1.',
      }),
    });
    assert.equal(replied.status, 200);
    assert.equal(replied.data.feedback.status, 'planned');

    // Passenger sees Admin's reply in their own history
    const myList = await api(srv.baseUrl, '/api/feedback/my', {
      token: pasLogin.data.token,
    });
    assert.equal(myList.status, 200);
    assert.equal(myList.data.feedback.length, 1);
    assert.equal(myList.data.feedback[0].status, 'planned');
    assert.ok(myList.data.feedback[0].adminReply.includes('v1.1'));
  } finally {
    srv.cleanup();
  }
});

test('Deferred OTP registration: 11-digit phone enforced, account NOT created until OTP verifies, email/phone never locked on unverified attempt', async () => {
  const srv = await startTestServer();
  try {
    // 1. Reject 10-digit and 12-digit phone numbers (strictly 11 digits)
    const badShort = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Maria Santos',
        email: 'maria.new@tagoloan.ph',
        phone: '0917123456',
        password: 'Password123!',
        requireEmailOtp: true,
      }),
    });
    assert.equal(badShort.status, 400);
    assert.equal(badShort.data.accountCreated, false);

    const badLong = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Maria Santos',
        email: 'maria.new@tagoloan.ph',
        phone: '091712345678',
        password: 'Password123!',
        requireEmailOtp: true,
      }),
    });
    assert.equal(badLong.status, 400);
    assert.equal(badLong.data.accountCreated, false);

    // 2. Valid 11-digit registration with requireEmailOtp=true -> pending ONLY, NOT in store.users yet!
    const pendingRes = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Maria Santos',
        email: 'maria.new@tagoloan.ph',
        phone: '09171234567',
        password: 'Password123!',
        requireEmailOtp: true,
      }),
    });
    assert.equal(pendingRes.status, 201);
    assert.equal(pendingRes.data.requiresOtp, true);
    assert.equal(pendingRes.data.accountCreated, false);
    assert.equal(srv.store.findUserByEmailOrPhone('maria.new@tagoloan.ph'), undefined);
    assert.equal(srv.store.findUserByEmailOrPhone('09171234567'), undefined);

    // 3. Because account is not created yet, retrying registration with same email/phone is NOT blocked with 409!
    const retryPending = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Maria Santos',
        email: 'maria.new@tagoloan.ph',
        phone: '09171234567',
        password: 'Password123!',
        requireEmailOtp: true,
      }),
    });
    assert.equal(retryPending.status, 201);
    assert.equal(retryPending.data.accountCreated, false);

    // 4. Verify with 6-digit OTP -> NOW account is actually created!
    const verified = await api(srv.baseUrl, '/api/auth/verify-challenge-otp', {
      method: 'POST',
      body: JSON.stringify({
        challengeToken: retryPending.data.challengeToken,
        code: retryPending.data.devPreviewCode,
      }),
    });
    assert.equal(verified.status, 200);
    assert.equal(verified.data.accountCreated, true);
    assert.ok(verified.data.token);
    assert.equal(verified.data.user.phone, '09171234567');
    assert.ok(srv.store.findUserByEmailOrPhone('09171234567'));

    // 5. Now that it IS created & verified, duplicate registration IS rejected with 409
    const dup = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Duplicate User',
        email: 'maria.new@tagoloan.ph',
        phone: '09171234567',
        password: 'Password123!',
        requireEmailOtp: true,
      }),
    });
    assert.equal(dup.status, 409);
    assert.equal(dup.data.accountCreated, false);
  } finally {
    srv.cleanup();
  }
});

test('Automated Real-Money GCash Top-Up Verifier: auto-credits legit receipts without Admin wait, rejects fakes/mismatches, blocks duplicate Ref # & screenshots', async () => {
  const srv = await startTestServer();
  try {
    // Configure official Tagoloan Rides receiving GCash number
    srv.store.getState().systemSettings.gcashMerchant = {
      accountName: 'Tagoloan Rides Official',
      mobileNumber: '09171234567',
      qrImageUrl: '',
      instructions: 'Send real GCash transfer.',
    };
    srv.store.save();

    const pasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'muhammad@rider.app', password: 'Passenger123!' }),
    });
    assert.equal(pasLogin.status, 200);
    const pasToken = pasLogin.data.token;
    const startBal = pasLogin.data.passengerProfile.walletBalance;

    // 1. Missing receipt proof rejected (400)
    const missingProof = await api(srv.baseUrl, '/api/wallet/topup', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({ amount: 150, gcashReferenceNumber: '9012345678901' }),
    });
    assert.equal(missingProof.status, 400);

    // 2. Fake / random photo (no GCash receipt text) is AUTOMATICALLY REJECTED (422) — ₱0 credited!
    setGcashOcrExtractorForTests(async () => 'Random photo of a cat at Tagoloan plaza');
    const fakePhoto = await api(srv.baseUrl, '/api/wallet/topup', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        amount: 150,
        gcashReferenceNumber: '9012345678901',
        proofImageUrl: makeValidPngDataUrl(720, 1280, 0x11),
      }),
    });
    assert.equal(fakePhoto.status, 422);
    assert.equal(fakePhoto.data.credited, false);
    assert.equal(fakePhoto.data.walletBalance, startBal);

    // 3. Mismatched amount or Ref # on receipt is AUTOMATICALLY REJECTED (422) — ₱0 credited!
    setGcashOcrExtractorForTests(
      async () =>
        'GCash Express Send\nSuccessfully Sent\nTo: +63 917 *** 4567\nAmount: ₱50.00\nRef No. 9012345678901',
    );
    const wrongAmount = await api(srv.baseUrl, '/api/wallet/topup', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        amount: 150,
        gcashReferenceNumber: '9012345678901',
        proofImageUrl: makeValidPngDataUrl(720, 1280, 0x22),
      }),
    });
    assert.equal(wrongAmount.status, 422);
    assert.equal(wrongAmount.data.credited, false);
    assert.equal(wrongAmount.data.walletBalance, startBal);

    // 4. Legitimate GCash receipt (matches GCash markers, Ref #, exact ₱150.00, and official recipient) -> AUTO-VERIFIED & CREDITED IMMEDIATELY (ZERO Admin wait)!
    setGcashOcrExtractorForTests(
      async () =>
        'GCash Express Send\nSuccessfully Sent\nTagoloan Rides\n+63 917 ••• 4567\nTotal Amount Sent PHP 150.00\nRef No. 9012 345 678901',
    );
    const legitProofImg = makeValidPngDataUrl(720, 1280, 0x33);
    const autoVerified = await api(srv.baseUrl, '/api/wallet/topup', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        amount: 150,
        gcashReferenceNumber: '9012345678901',
        gcashSenderName: 'Muhammad Ali',
        gcashSenderNumber: '09171000001',
        proofImageUrl: legitProofImg,
      }),
    });
    assert.equal(autoVerified.status, 201);
    assert.equal(autoVerified.data.credited, true);
    assert.equal(autoVerified.data.payment.status, 'paid');
    assert.equal(autoVerified.data.payment.verifiedBy, 'Automated GCash Verifier');
    assert.equal(autoVerified.data.walletBalance, startBal + 150);

    // 5. Duplicate GCash Reference Number is STRICTLY BLOCKED (409)!
    const dupRef = await api(srv.baseUrl, '/api/wallet/topup', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        amount: 150,
        gcashReferenceNumber: '9012345678901',
        proofImageUrl: makeValidPngDataUrl(720, 1280, 0x44),
      }),
    });
    assert.equal(dupRef.status, 409);

    // 6. Reusing the EXACT SAME receipt screenshot with a different Ref # is STRICTLY BLOCKED via SHA-256 (409)!
    const dupImg = await api(srv.baseUrl, '/api/wallet/topup', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        amount: 150,
        gcashReferenceNumber: '9099999999999',
        proofImageUrl: legitProofImg,
      }),
    });
    assert.equal(dupImg.status, 409);
  } finally {
    setGcashOcrExtractorForTests(null);
    srv.cleanup();
  }
});

test('Strict Single-Admin Enforcement & Clean Logout Persistence: only 1 admin ever allowed; logout saves account & data', async () => {
  const srv = await startTestServer();
  const prevPasscode = process.env.ADMIN_BOOTSTRAP_PASSCODE;
  try {
    process.env.ADMIN_BOOTSTRAP_PASSCODE = 'SECRET-SETUP-KEY';

    // 1. First admin creation succeeds
    const admin1 = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Primary Admin',
        email: 'primary.admin@tagoloan.ph',
        phone: '09171112222',
        password: 'AdminPassword123!',
        passcode: 'SECRET-SETUP-KEY',
      }),
    });
    assert.equal(admin1.status, 201);
    assert.equal(srv.store.hasAdmin(), true);

    // 2. Attempting to create a 2nd admin is STRICTLY REJECTED (403), even with valid passcode!
    const admin2 = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Second Admin',
        email: 'second.admin@tagoloan.ph',
        phone: '09173334444',
        password: 'AdminPassword123!',
        passcode: 'SECRET-SETUP-KEY',
      }),
    });
    assert.equal(admin2.status, 403);
    assert.equal(
      srv.store.getState().users.filter((u) => u.role === 'admin').length,
      1,
    );

    // 3. Logging out saves checkpoint & preserves the single admin account + all platform data!
    const logoutRes = await api(srv.baseUrl, '/api/auth/logout', {
      method: 'POST',
      token: admin1.data.token,
    });
    assert.equal(logoutRes.status, 200);
    assert.equal(logoutRes.data.preserved, true);

    const statusAfterLogout = await api(srv.baseUrl, '/api/auth/status');
    assert.equal(statusAfterLogout.data.hasAdmin, true);

    // 4. Signing back in with the saved single admin account still works!
    const relogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({
        identifier: 'primary.admin@tagoloan.ph',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(relogin.status, 200);
    assert.equal(relogin.data.user.email, 'primary.admin@tagoloan.ph');
  } finally {
    if (prevPasscode === undefined) delete process.env.ADMIN_BOOTSTRAP_PASSCODE;
    else process.env.ADMIN_BOOTSTRAP_PASSCODE = prevPasscode;
    srv.cleanup();
  }
});

test('1-Tap PayMongo GCash Checkout (Mobile-Game Style): insufficient funds fails with ₱0 added, cancel credits ₱0, paid credits once idempotently, and HMAC webhook rejects forgery', async () => {
  const srv = await startTestServer();
  const prevWebhookSecret = process.env.PAYMONGO_WEBHOOK_SECRET;
  try {
    process.env.PAYMONGO_WEBHOOK_SECRET = 'whsk_test_tagoloan_secret_123';
    const sessionStatuses = new Map<
      string,
      {
        status: 'paid' | 'failed' | 'cancelled' | 'pending';
        paidAmountPhp?: number;
        gatewayPaymentId?: string;
        failureCode?: string;
        failureReason?: string;
      }
    >();

    setPayMongoClientForTests({
      getStatus: () => ({ configured: true, mode: 'live', webhookSecured: true }),
      createGcashCheckout: async (input) => {
        const sid = `cs_live_${input.paymentId}`;
        sessionStatuses.set(sid, { status: 'pending' });
        return {
          checkoutSessionId: sid,
          checkoutUrl: `https://checkout.paymongo.com/${sid}`,
          mode: 'live',
        };
      },
      retrieveCheckoutSession: async (sid) =>
        sessionStatuses.get(sid) ?? { status: 'pending' },
    });

    const pasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'muhammad@rider.app', password: 'Passenger123!' }),
    });
    assert.equal(pasLogin.status, 200);
    const pasToken = pasLogin.data.token;
    const startBal = pasLogin.data.passengerProfile.walletBalance;

    // 1. Low GCash Balance -> returns Failed (Insufficient GCash funds) and credits ₱0!
    const lowStart = await api(srv.baseUrl, '/api/wallet/gcash-checkout', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({ amount: 500 }),
    });
    assert.equal(lowStart.status, 201);
    assert.ok(lowStart.data.checkoutUrl.startsWith('https://checkout.paymongo.com/'));
    sessionStatuses.set(lowStart.data.checkoutSessionId, {
      status: 'failed',
      failureCode: 'insufficient_funds',
      failureReason: 'GCash payment failed: Insufficient GCash funds.',
    });
    const lowVerify = await api(
      srv.baseUrl,
      `/api/wallet/topup/${lowStart.data.payment.id}/verify`,
      { token: pasToken },
    );
    assert.equal(lowVerify.status, 200);
    assert.equal(lowVerify.data.status, 'failed');
    assert.equal(lowVerify.data.credited, false);
    assert.ok(String(lowVerify.data.failureReason).toLowerCase().includes('insufficient'));
    assert.equal(lowVerify.data.walletBalance, startBal);

    // 2. Cancelled in GCash -> returns Cancelled and credits ₱0!
    const cancelStart = await api(srv.baseUrl, '/api/wallet/gcash-checkout', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({ amount: 100 }),
    });
    assert.equal(cancelStart.status, 201);
    const cancelPage = await fetch(
      `${srv.baseUrl}/api/payments/paymongo/cancel?paymentId=${encodeURIComponent(cancelStart.data.payment.id)}`,
    );
    assert.equal(cancelPage.status, 200);
    const cancelVerify = await api(
      srv.baseUrl,
      `/api/wallet/topup/${cancelStart.data.payment.id}/verify`,
      { token: pasToken },
    );
    assert.equal(cancelVerify.data.status, 'cancelled');
    assert.equal(cancelVerify.data.credited, false);
    assert.equal(cancelVerify.data.walletBalance, startBal);

    // 3. Enough GCash Funds -> Guaranteed real transaction credited ONCE (idempotent!)
    const okStart = await api(srv.baseUrl, '/api/wallet/gcash-checkout', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({ amount: 250 }),
    });
    assert.equal(okStart.status, 201);
    sessionStatuses.set(okStart.data.checkoutSessionId, {
      status: 'paid',
      paidAmountPhp: 250,
      gatewayPaymentId: 'pay_live_gcash_999',
    });

    // 3a. Forged webhook with bad HMAC signature MUST be rejected (401)!
    const webhookBody = JSON.stringify({
      data: {
        attributes: {
          type: 'checkout_session.payment.paid',
          data: {
            id: okStart.data.checkoutSessionId,
            attributes: {
              metadata: { paymentId: okStart.data.payment.id },
              payments: [{ id: 'pay_live_gcash_999', attributes: { amount: 25000, status: 'paid' } }],
            },
          },
        },
      },
    });
    const forged = await fetch(`${srv.baseUrl}/api/webhooks/paymongo`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Paymongo-Signature': 't=1700000000,li=0000000000000000000000000000000000000000000000000000000000000000',
      },
      body: webhookBody,
    });
    assert.equal(forged.status, 401);

    // 3b. Valid HMAC-signed PayMongo webhook credits exact ₱250.00!
    const ts = '1700000000';
    const validSig = crypto
      .createHmac('sha256', process.env.PAYMONGO_WEBHOOK_SECRET)
      .update(`${ts}.${webhookBody}`)
      .digest('hex');
    const legitWebhook = await fetch(`${srv.baseUrl}/api/webhooks/paymongo`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Paymongo-Signature': `t=${ts},li=${validSig}`,
      },
      body: webhookBody,
    });
    assert.equal(legitWebhook.status, 200);

    // 3c. Subsequent app-resume verify sees paid & DOES NOT double-credit!
    const verifyAfter = await api(
      srv.baseUrl,
      `/api/wallet/topup/${okStart.data.payment.id}/verify`,
      { token: pasToken },
    );
    assert.equal(verifyAfter.status, 200);
    assert.equal(verifyAfter.data.status, 'paid');
    assert.equal(verifyAfter.data.credited, true);
    assert.equal(verifyAfter.data.walletBalance, startBal + 250);
  } finally {
    setPayMongoClientForTests(null);
    if (prevWebhookSecret === undefined) delete process.env.PAYMONGO_WEBHOOK_SECRET;
    else process.env.PAYMONGO_WEBHOOK_SECRET = prevWebhookSecret;
    srv.cleanup();
  }
});

test('Automatic Security GPS Pinning: auto-pins Rider Last Dispatch & Last Passenger Drop-Off on Admin Live Fleet without manual rider ping', async () => {
  const srv = await startTestServer();
  try {
    const adminReg = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Sec Admin',
        email: 'secadmin@tagoloan.ph',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminReg.status, 201);
    const adminToken = adminReg.data.token;

    const riderLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'carlos@rider.app', password: 'Rider123!' }),
    });
    assert.equal(riderLogin.status, 200);
    const riderToken = riderLogin.data.token;
    const riderId = riderLogin.data.user.id;

    // 1. Rider moving WITHOUT a passenger -> Admin live fleet reflects real GPS immediately
    const idleMove = await api(srv.baseUrl, '/api/rider/location', {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ lat: 8.5361, lng: 124.7542 }),
    });
    assert.equal(idleMove.status, 200);
    const fleetIdle = await api(srv.baseUrl, '/api/admin/live-fleet', { token: adminToken });
    assert.equal(fleetIdle.status, 200);
    const idleRider = fleetIdle.data.riders.find((r: { riderId: string }) => r.riderId === riderId);
    assert.equal(idleRider.currentLocation.lat, 8.5361);
    assert.equal(idleRider.inTransaction, false);

    // 2. Passenger books a ride -> Rider accepts with live GPS -> System AUTO-PINS Last Dispatch!
    const pasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'muhammad@rider.app', password: 'Passenger123!' }),
    });
    const pasToken = pasLogin.data.token;
    const cat = srv.store.getState().rideCategories[0];
    const bookRes = await api(srv.baseUrl, '/api/bookings', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        categoryId: cat.id,
        pickup: METRO_LOCATIONS[0],
        destination: METRO_LOCATIONS[2],
        paymentMethod: 'cash',
      }),
    });
    assert.equal(bookRes.status, 201);
    const bookingId = bookRes.data.booking?.id ?? bookRes.data.id;
    assert.ok(bookingId);

    // Ensure rider is online
    await api(srv.baseUrl, '/api/rider/availability', {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ isOnline: true, rulesAccepted: true, overrideCooldown: true }),
    });

    const acc = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/accept`, {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ gpsLat: 8.5375, gpsLng: 124.7555 }),
    });
    assert.equal(acc.status, 200);
    assert.equal(acc.data.dispatchPin.lat, 8.5375);

    // 3. Rider moves WITH passenger -> Admin activeTransactions reflects real live GPS + trail!
    await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ status: 'arriving' }),
    });
    await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ status: 'arrived' }),
    });
    await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ status: 'started', gpsLat: 8.5391, gpsLng: 124.7561 }),
    });
    await api(srv.baseUrl, '/api/rider/location', {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({ lat: 8.5442, lng: 124.7611 }),
    });

    const fleetActive = await api(srv.baseUrl, '/api/admin/live-fleet', { token: adminToken });
    const tx = fleetActive.data.activeTransactions.find(
      (t: { bookingId: string }) => t.bookingId === bookingId,
    );
    assert.ok(tx);
    assert.equal(tx.currentLat, 8.5442);
    assert.equal(tx.currentLng, 124.7611);

    // 4. Rider drops off passenger (completed) -> System AUTO-PINS Last Drop-Off for security!
    const done = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: riderToken,
      body: JSON.stringify({
        status: 'completed',
        confirmCompletion: true,
        cashCollected: true,
        gpsLat: 8.5508,
        gpsLng: 124.7662,
      }),
    });
    assert.equal(done.status, 200);
    assert.equal(done.data.dropoffPin.lat, 8.5508);

    const fleetAfter = await api(srv.baseUrl, '/api/admin/live-fleet', { token: adminToken });
    const riderAfter = fleetAfter.data.riders.find(
      (r: { riderId: string }) => r.riderId === riderId,
    );
    assert.equal(riderAfter.lastDispatchPin.lat, 8.5391);
    assert.equal(riderAfter.lastDropoffPin.lat, 8.5508);
    assert.equal(riderAfter.lastDropoffPin.lng, 124.7662);
    assert.equal(riderAfter.lastDropoffPin.bookingId, bookingId);
  } finally {
    srv.cleanup();
  }
});

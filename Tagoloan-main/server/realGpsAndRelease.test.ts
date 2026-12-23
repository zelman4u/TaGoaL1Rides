import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRiderApp } from '../server';
import { METRO_LOCATIONS, RiderStore } from './store';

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
    assert.equal(ver.data.latestVersion, '1.0.2');
    assert.equal(ver.data.buildNumber, 3);
    assert.equal(ver.data.forceUpdate, true);

    const bootstrap = await api(srv.baseUrl, '/api/config/bootstrap');
    assert.equal(bootstrap.status, 200);
    assert.equal(bootstrap.data.appRelease.latestVersion, '1.0.2');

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

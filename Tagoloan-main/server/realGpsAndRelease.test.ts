import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRiderApp } from '../server';
import { METRO_LOCATIONS, RiderStore } from './store';

async function startTestServer() {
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
    assert.equal(ver.data.latestVersion, '1.0.0');
    assert.equal(ver.data.buildNumber, 1);
    assert.equal(ver.data.forceUpdate, true);

    const bootstrap = await api(srv.baseUrl, '/api/config/bootstrap');
    assert.equal(bootstrap.status, 200);
    assert.equal(bootstrap.data.appRelease.latestVersion, '1.0.0');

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

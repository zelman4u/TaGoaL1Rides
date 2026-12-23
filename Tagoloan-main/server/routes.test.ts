import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRiderApp } from '../server';
import { METRO_LOCATIONS } from './store';

async function startTestServer() {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'rider-test-'));
  const dbPath = path.join(tmpDir, 'db.json');
  const { app, hub } = createRiderApp(dbPath);
  const server = http.createServer(app);
  hub.attach(server);
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const address = server.address() as { port: number };
  const baseUrl = `http://127.0.0.1:${address.port}`;
  return {
    baseUrl,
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

test('Full RBAC, unapproved rider block, concurrent accept lock, and end-to-end booking lifecycle', async () => {
  const srv = await startTestServer();
  try {
    // 1. Login as passenger Muhammad
    const pasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'muhammad@rider.app', password: 'Passenger123!' }),
    });
    assert.equal(pasLogin.status, 200);
    const pasToken = pasLogin.data.token;

    // Passenger cannot access admin or rider endpoints
    const forbiddenAdmin = await api(srv.baseUrl, '/api/admin/overview', { token: pasToken });
    assert.equal(forbiddenAdmin.status, 403);
    const forbiddenRider = await api(srv.baseUrl, '/api/rider/requests', { token: pasToken });
    assert.equal(forbiddenRider.status, 403);

    // 2. Unapproved rider Elena cannot go online or accept trips
    const elenaLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'elena@rider.app', password: 'Rider123!' }),
    });
    assert.equal(elenaLogin.status, 200);
    const elenaToken = elenaLogin.data.token;

    const elenaOnline = await api(srv.baseUrl, '/api/rider/availability', {
      method: 'POST',
      token: elenaToken,
      body: JSON.stringify({ isOnline: true }),
    });
    assert.equal(elenaOnline.status, 403);

    // 3. Passenger books a ride in Tagoloan with gateway payment
    const createdBooking = await api(srv.baseUrl, '/api/bookings', {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({
        pickup: METRO_LOCATIONS[0],
        destination: METRO_LOCATIONS[1],
        categoryId: 'cat_premium',
        rideMode: 'single',
        passengerCount: 1,
        paymentMethod: 'gateway',
      }),
    });
    assert.equal(createdBooking.status, 201);
    const bookingId = createdBooking.data.id;
    assert.equal(createdBooking.data.status, 'searching');

    // Unapproved Elena still blocked from accepting booking
    const elenaAccept = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/accept`, {
      method: 'POST',
      token: elenaToken,
    });
    assert.equal(elenaAccept.status, 403);

    // 4. Approved riders Carlos and Lucas race to accept the same booking
    const carlosLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'carlos@rider.app', password: 'Rider123!' }),
    });
    const lucasLogin = await api(srv.baseUrl, '/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier: 'lucas@rider.app', password: 'Rider123!' }),
    });

    const carlosAccept = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/accept`, {
      method: 'POST',
      token: carlosLogin.data.token,
    });
    assert.equal(carlosAccept.status, 200);
    assert.equal(carlosAccept.data.status, 'assigned');

    const lucasAccept = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/accept`, {
      method: 'POST',
      token: lucasLogin.data.token,
    });
    assert.equal(lucasAccept.status, 409);

    // 5. Carlos executes trip: arrived -> started -> completed
    const arrived = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: carlosLogin.data.token,
      body: JSON.stringify({ status: 'arrived' }),
    });
    assert.equal(arrived.status, 200);
    assert.equal(arrived.data.status, 'arrived');

    const started = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: carlosLogin.data.token,
      body: JSON.stringify({ status: 'started' }),
    });
    assert.equal(started.status, 200);
    assert.equal(started.data.status, 'started');

    const completedNoConfirm = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: carlosLogin.data.token,
      body: JSON.stringify({ status: 'completed', confirmCompletion: false }),
    });
    assert.equal(completedNoConfirm.status, 400);

    const completed = await api(srv.baseUrl, `/api/rider/bookings/${bookingId}/status`, {
      method: 'POST',
      token: carlosLogin.data.token,
      body: JSON.stringify({ status: 'completed', confirmCompletion: true }),
    });
    assert.equal(completed.status, 200);
    assert.equal(completed.data.status, 'completed');

    // 6. Payment gateway requires verification before marking paid
    const paySession = await api(srv.baseUrl, `/api/bookings/${bookingId}/pay`, {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({ method: 'gateway' }),
    });
    assert.equal(paySession.status, 202);
    assert.equal(paySession.data.payment.status, 'pending_gateway');

    const confirmPay = await api(
      srv.baseUrl,
      `/api/payments/${paySession.data.payment.id}/confirm-gateway`,
      {
        method: 'POST',
        token: pasToken,
        body: JSON.stringify({ gatewayReference: 'GW-REF-884122', authorizationCode: '4242' }),
      },
    );
    assert.equal(confirmPay.status, 200);
    assert.equal(confirmPay.data.payment.status, 'paid');

    // 7. Passenger rates Carlos
    const rated = await api(srv.baseUrl, `/api/bookings/${bookingId}/rate`, {
      method: 'POST',
      token: pasToken,
      body: JSON.stringify({ stars: 5, comment: 'Smooth ride!' }),
    });
    assert.equal(rated.status, 200);

    // 8. Admin bootstrap, approve Elena, and inspect overview KPIs
    const adminBootstrap = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Platform Admin',
        email: 'admin@rider.app',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminBootstrap.status, 201);
    const adminToken = adminBootstrap.data.token;

    // Second bootstrap attempt is blocked
    const secondBootstrap = await api(srv.baseUrl, '/api/auth/bootstrap-admin', {
      method: 'POST',
      body: JSON.stringify({
        fullName: 'Rogue Admin',
        email: 'rogue@rider.app',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(secondBootstrap.status, 403);

    const approveElena = await api(srv.baseUrl, '/api/admin/riders/usr_rider_elena/review', {
      method: 'POST',
      token: adminToken,
      body: JSON.stringify({ decision: 'approved', notes: 'All LTO documents verified.' }),
    });
    assert.equal(approveElena.status, 200);
    assert.equal(approveElena.data.rider.verificationStatus, 'approved');

    const overview = await api(srv.baseUrl, '/api/admin/overview', { token: adminToken });
    assert.equal(overview.status, 200);
    assert.equal(overview.data.kpis.completedTrips, 2);
  } finally {
    srv.cleanup();
  }
});

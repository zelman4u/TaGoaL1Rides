import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';

async function startTempServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `dispatch-race-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
  );
  const { app, store } = createRiderApp(tmpFile);
  const server = await new Promise<ReturnType<typeof app.listen>>((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : 0;
  return {
    baseUrl: `http://127.0.0.1:${port}`,
    store,
    cleanup: () => {
      server.close();
      if (fs.existsSync(tmpFile)) fs.unlinkSync(tmpFile);
    },
  };
}

async function login(baseUrl: string, identifier: string, password: string) {
  const res = await fetch(`${baseUrl}/api/auth/login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ identifier, password }),
  });
  assert.equal(res.status, 200);
  return (await res.json()) as { token: string; user: { id: string; fullName: string } };
}

test('Nearest rider recommendations + available fallback, scheduled booking notifications, and simultaneous multi-rider Accept race protection', async () => {
  const { baseUrl, store, cleanup } = await startTempServer();
  try {
    const passenger = await login(baseUrl, 'muhammad@rider.app', 'Passenger123!');
    const carlos = await login(baseUrl, 'carlos@rider.app', 'Rider123!');
    const lucas = await login(baseUrl, 'lucas@rider.app', 'Rider123!');
    const marco = await login(baseUrl, 'marco@rider.app', 'Rider123!');

    // 1. Auto nearest riders recommendation on opening Passenger account
    const nearbyRes = await fetch(
      `${baseUrl}/api/drivers/nearby?categoryId=cat_motorcycle&pickupLat=8.5394&pickupLng=124.7538&destLat=8.5504&destLng=124.7659`,
      { headers: { Authorization: `Bearer ${passenger.token}` } },
    );
    assert.equal(nearbyRes.status, 200);
    const nearby = (await nearbyRes.json()) as any;
    assert.ok(nearby.options.length >= 3, 'Should return nearest matching + available online riders');
    assert.equal(nearby.options[0].category.id, 'cat_motorcycle', 'Matching nearest rider sorted first');

    // 1b. Automatic fallback to available riders when requested category has 0 online riders (cat_tricycle)
    const fallbackRes = await fetch(
      `${baseUrl}/api/drivers/nearby?categoryId=cat_tricycle&pickupLat=8.5394&pickupLng=124.7538&destLat=8.5504&destLng=124.7659`,
      { headers: { Authorization: `Bearer ${passenger.token}` } },
    );
    assert.equal(fallbackRes.status, 200);
    const fb = (await fallbackRes.json()) as any;
    assert.equal(fb.fallbackUsed, true);
    assert.ok(fb.options.length >= 3, 'Must fall back to available online riders when none match category');

    // 2. Passenger books with custom scheduled time + pickup/destination + preferred nearest rider (Marco)
    const scheduledIso = new Date(Date.now() + 30 * 60 * 1000).toISOString();
    const bookRes = await fetch(`${baseUrl}/api/bookings`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${passenger.token}`,
      },
      body: JSON.stringify({
        categoryId: 'cat_motorcycle',
        pickup: { name: 'Tagoloan Municipal Hall', address: 'Poblacion', lat: 8.5394, lng: 124.7538, mapX: 25, mapY: 44 },
        destination: { name: 'Tagoloan Polymedic Hospital', address: 'Sta. Cruz', lat: 8.5504, lng: 124.7659, mapX: 44, mapY: 24 },
        paymentMethod: 'cash',
        scheduledFor: scheduledIso,
        preferredRiderId: marco.user.id,
      }),
    });
    assert.equal(bookRes.status, 201);
    const booking = (await bookRes.json()) as any;
    assert.equal(booking.preferredRiderId, marco.user.id);
    assert.equal(booking.scheduledFor, scheduledIso);

    // Verify preferred rider got Priority notification AND other online riders got Available notification
    const marcoNotifs = store.getState().notifications.filter((n) => n.userId === marco.user.id);
    const carlosNotifs = store.getState().notifications.filter((n) => n.userId === carlos.user.id);
    assert.ok(
      marcoNotifs.some((n) => n.relatedBookingId === booking.id && n.title.includes('Priority')),
      'Preferred nearest rider must receive priority notification',
    );
    assert.ok(
      carlosNotifs.some((n) => n.relatedBookingId === booking.id),
      'Other available online riders must also be notified and allowed to accept',
    );

    // 3. RACE CONDITION TEST: 3 different Rider accounts click Accept at the exact same time!
    const raceResults = await Promise.all(
      [carlos, lucas, marco].map(async (r) => {
        const res = await fetch(`${baseUrl}/api/rider/bookings/${booking.id}/accept`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${r.token}` },
        });
        const body = (await res.json()) as any;
        return { rider: r.user, status: res.status, body };
      }),
    );

    const winners = raceResults.filter((r) => r.status === 200);
    const losers = raceResults.filter((r) => r.status === 409);

    assert.equal(winners.length, 1, 'Exactly ONE rider must win the simultaneous Accept race');
    assert.equal(losers.length, 2, 'The other two competing riders must receive 409 Conflict');
    for (const l of losers) {
      assert.equal(l.body.code, 'BOOKING_ALREADY_CLAIMED');
      assert.equal(l.body.claimedByRiderName, winners[0].rider.fullName);
    }

    const storedBooking = store.getState().bookings.find((b) => b.id === booking.id)!;
    assert.equal(storedBooking.status, 'assigned');
    assert.equal(storedBooking.riderId, winners[0].rider.id);
  } finally {
    cleanup();
  }
});

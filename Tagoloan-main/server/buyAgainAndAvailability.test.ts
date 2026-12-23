import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';

async function startTestServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `ops-test-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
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
    close: () => {
      server.close();
      if (fs.existsSync(tmpFile)) fs.unlinkSync(tmpFile);
    },
  };
}

async function api(baseUrl: string, p: string, opts: { method?: string; token?: string; body?: unknown } = {}) {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' };
  if (opts.token) headers.Authorization = `Bearer ${opts.token}`;
  const res = await fetch(`${baseUrl}${p}`, {
    method: opts.method ?? 'GET',
    headers,
    body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
  });
  return { status: res.status, data: (await res.json()) as Record<string, any> };
}

test('Unlimited Buy-Again & Nearest-Store Recommendations + Rider Rules, No-Reject while Available & 1-Min Cooldown with Early Override', async () => {
  const srv = await startTestServer();
  try {
    const state = srv.store.getState();

    // 1. Register fresh passenger & approved rider (clean isolated test accounts)
    const paxReg = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: {
        role: 'passenger',
        fullName: 'Buy Again Passenger',
        email: 'buyagain.pax@tagoloan.ph',
        phone: '+639171110001',
        password: 'Password123!',
      },
    });
    assert.equal(paxReg.status, 201);
    const paxToken = paxReg.data.token as string;

    const rdrReg = await api(srv.baseUrl, '/api/auth/register', {
      method: 'POST',
      body: {
        role: 'rider',
        fullName: 'Cooldown Rider',
        email: 'cooldown.rider@tagoloan.ph',
        phone: '+639171110002',
        password: 'Password123!',
      },
    });
    assert.equal(rdrReg.status, 201);
    const riderToken = rdrReg.data.token as string;
    const riderUserId = rdrReg.data.user.id as string;
    const riderProfile = srv.store.getState().riders.find((r) => r.userId === riderUserId)!;
    riderProfile.verificationStatus = 'approved';
    srv.store.save();

    // 2. Rider explicitly declining rules cannot turn Available (400)
    const badRules = await api(srv.baseUrl, '/api/rider/availability', {
      method: 'POST',
      token: riderToken,
      body: { isOnline: true, rulesAccepted: false },
    });
    assert.equal(badRules.status, 400);
    assert.equal(badRules.data.code, 'AVAILABILITY_RULES_REQUIRED');

    // 3. Rider accepts rules and turns Available (200)
    const okOnline = await api(srv.baseUrl, '/api/rider/availability', {
      method: 'POST',
      token: riderToken,
      body: { isOnline: true, rulesAccepted: true },
    });
    assert.equal(okOnline.status, 200);
    assert.equal(okOnline.data.isOnline, true);
    assert.ok(okOnline.data.riderProfile.availabilityRulesAcceptedAt);

    // 4. Passenger creates a Pa-Sugo order -> Available rider CANNOT decline it (403)
    const firstStore = state.pasugoStores[0]!;
    const storeLoc = {
      name: firstStore.name,
      district: firstStore.barangay,
      address: firstStore.address,
      lat: firstStore.lat,
      lng: firstStore.lng,
      mapX: firstStore.mapX,
      mapY: firstStore.mapY,
    };
    const deliveryLoc = {
      name: 'Tagoloan Municipal Hall',
      district: 'Poblacion, Tagoloan',
      address: 'National Highway, Brgy. Poblacion',
      lat: 8.5394,
      lng: 124.7538,
      mapX: 24.69,
      mapY: 43.93,
    };
    const order1 = await api(srv.baseUrl, '/api/pasugo/requests', {
      method: 'POST',
      token: paxToken,
      body: {
        storeId: state.pasugoStores[0]!.id,
        storeName: state.pasugoStores[0]!.name,
        category: state.pasugoStores[0]!.category,
        storeLocation: storeLoc,
        deliveryLocation: deliveryLoc,
        items: [{ name: 'Chickenjoy 2pc', quantity: 2, sizeOrVariant: 'Spicy', estimatedPrice: 199 }],
        paymentMethod: 'cash',
      },
    });
    assert.equal(order1.status, 201);
    const orderId = order1.data.id as string;

    const declineBlocked = await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/decline`, {
      method: 'POST',
      token: riderToken,
    });
    assert.equal(declineBlocked.status, 403);
    assert.equal(declineBlocked.data.code, 'DECLINE_NOT_ALLOWED_WHILE_AVAILABLE');

    // 5. Rider accepts & completes the Pa-Sugo order -> triggers automatic 1-minute cooldown break!
    const acc = await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/accept`, {
      method: 'POST',
      token: riderToken,
    });
    assert.equal(acc.status, 200);
    await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/status`, {
      method: 'POST',
      token: riderToken,
      body: { status: 'arrived_at_store' },
    });
    await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/status`, {
      method: 'POST',
      token: riderToken,
      body: { status: 'purchasing_items' },
    });
    const rcpt = await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/receipt`, {
      method: 'POST',
      token: riderToken,
      body: {
        storeName: state.pasugoStores[0]!.name,
        actualPurchaseAmount: 398,
        receiptImageUrl: '/uploads/receipt_test.png',
      },
    });
    assert.equal(rcpt.status, 200);
    await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/status`, {
      method: 'POST',
      token: riderToken,
      body: { status: 'heading_to_delivery' },
    });
    await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/status`, {
      method: 'POST',
      token: riderToken,
      body: { status: 'arrived_at_customer' },
    });
    await api(srv.baseUrl, `/api/pasugo/rider/requests/${orderId}/status`, {
      method: 'POST',
      token: riderToken,
      body: { status: 'delivered' },
    });
    const done = await api(srv.baseUrl, `/api/pasugo/requests/${orderId}/confirm-delivery`, {
      method: 'POST',
      token: paxToken,
    });
    assert.equal(done.status, 200);

    // Verify rider is now automatically OFFLINE with ~60s cooldownUntil
    const riderAfter = srv.store.getState().riders.find((r) => r.userId === riderUserId)!;
    assert.equal(riderAfter.isOnline, false);
    assert.ok(riderAfter.cooldownUntil);
    assert.ok(Date.parse(riderAfter.cooldownUntil!) > Date.now() + 40_000);

    // 6. Trying to turn Available without override returns 409 COOLDOWN_ACTIVE
    const blockedByCooldown = await api(srv.baseUrl, '/api/rider/availability', {
      method: 'POST',
      token: riderToken,
      body: { isOnline: true, rulesAccepted: true },
    });
    assert.equal(blockedByCooldown.status, 409);
    assert.equal(blockedByCooldown.data.code, 'COOLDOWN_ACTIVE');
    assert.ok((blockedByCooldown.data.remainingSeconds as number) > 0);

    // 7. Rider insists on turning Available early -> system complies!
    const insisted = await api(srv.baseUrl, '/api/rider/availability', {
      method: 'POST',
      token: riderToken,
      body: { isOnline: true, rulesAccepted: true, overrideCooldown: true },
    });
    assert.equal(insisted.status, 200);
    assert.equal(insisted.data.isOnline, true);
    assert.equal(insisted.data.cooldownOverridden, true);
    assert.equal(insisted.data.riderProfile.cooldownUntil, null);

    // 8. Passenger Buy-Again & Nearest/Alternative Store Recommendations (unlimited saved items!)
    const rec = await api(
      srv.baseUrl,
      `/api/pasugo/recommendations?lat=${deliveryLoc.lat}&lng=${deliveryLoc.lng}`,
      { token: paxToken },
    );
    assert.equal(rec.status, 200);
    assert.equal(rec.data.hasPreviousOrders, true);
    assert.ok(rec.data.totalSavedOrders >= 1);
    assert.ok(rec.data.buyAgainOrders.some((o: any) => o.orderId === orderId));
    assert.ok(rec.data.savedItems.some((it: any) => it.name === 'Chickenjoy 2pc'));
    assert.ok(rec.data.sameItemAlternativeStores.length >= 1);
    assert.ok(rec.data.recentDeliveryLocations.length >= 1);
  } finally {
    await srv.close();
  }
});

import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';

async function startTempServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `pasugo-test-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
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

test('Pa-Sugo full lifecycle: directory, prohibited-goods guard, atomic race accept, substitutions & approval, receipt verification, chat, delivery & Admin audit', async () => {
  const { baseUrl, cleanup } = await startTempServer();
  try {
    // 1. Bootstrap Admin & login Passenger + 3 approved Riders
    const adminRes = await fetch(`${baseUrl}/api/auth/bootstrap-admin`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Pa-Sugo Admin',
        email: 'pasugo-admin@tagoloan.ph',
        phone: '+639170002222',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminRes.status, 201);
    const admin = (await adminRes.json()) as { token: string };

    const customer = await login(baseUrl, 'muhammad@rider.app', 'Passenger123!');
    const carlos = await login(baseUrl, 'carlos@rider.app', 'Rider123!');
    const lucas = await login(baseUrl, 'lucas@rider.app', 'Rider123!');
    const marco = await login(baseUrl, 'marco@rider.app', 'Rider123!');

    // 2. Store Directory lookup
    const dirRes = await fetch(`${baseUrl}/api/pasugo/directory?q=Jollibee`, {
      headers: { Authorization: `Bearer ${customer.token}` },
    });
    assert.equal(dirRes.status, 200);
    const dir = (await dirRes.json()) as any;
    assert.ok(dir.stores.length >= 1);
    const jollibee = dir.stores[0];

    const deliveryLoc = {
      name: 'Baluarte Coastal Crossing',
      district: 'Baluarte, Tagoloan',
      address: 'Macajalar Bay Front, Brgy. Baluarte',
      lat: 8.528,
      lng: 124.75,
      mapX: 19,
      mapY: 56,
    };

    // 3. Prohibited/restricted item rejected with 400
    const badRes = await fetch(`${baseUrl}/api/pasugo/requests`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${customer.token}`,
      },
      body: JSON.stringify({
        storeName: jollibee.name,
        storeLocation: { ...jollibee, district: jollibee.barangay },
        deliveryLocation: deliveryLoc,
        category: 'Food & Drinks',
        items: [{ name: 'Illegal firearm replica', quantity: 1, estimatedPrice: 500 }],
      }),
    });
    assert.equal(badRes.status, 400);

    // 4. Create valid multi-item Jollibee Pa-Sugo request
    const createRes = await fetch(`${baseUrl}/api/pasugo/requests`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${customer.token}`,
      },
      body: JSON.stringify({
        serviceMode: 'standard',
        category: 'Food & Drinks',
        storeId: jollibee.id,
        storeName: jollibee.name,
        storeLocation: {
          name: jollibee.name,
          district: jollibee.barangay,
          address: jollibee.address,
          lat: jollibee.lat,
          lng: jollibee.lng,
          mapX: jollibee.mapX,
          mapY: jollibee.mapY,
        },
        deliveryLocation: deliveryLoc,
        deliveryInstructions: 'Call at gate, extra gravy please',
        maxBudget: 600,
        allowSubstitutions: true,
        requireApprovalForSubs: true,
        paymentMethod: 'cash',
        items: [
          { name: '2pc Chickenjoy', quantity: 2, variantSize: 'Spicy', estimatedPrice: 185 },
          { name: 'Large Jolly Crispy Fries', quantity: 1, variantSize: 'Large', estimatedPrice: 75 },
        ],
      }),
    });
    assert.equal(createRes.status, 201);
    const order = (await createRes.json()) as any;
    assert.equal(order.status, 'searching_for_rider');
    assert.equal(order.items.length, 2);
    assert.equal(order.estimatedItemsCost, 445);

    // 5. Simultaneous multi-rider Accept race -> EXACTLY 1 winner (200), 2 losers (409)
    const race = await Promise.all(
      [carlos, lucas, marco].map(async (r) => {
        const res = await fetch(`${baseUrl}/api/pasugo/rider/requests/${order.id}/accept`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${r.token}` },
        });
        return { rider: r, status: res.status, body: (await res.json()) as any };
      }),
    );
    const winners = race.filter((x) => x.status === 200);
    const losers = race.filter((x) => x.status === 409);
    assert.equal(winners.length, 1);
    assert.equal(losers.length, 2);
    assert.equal(losers[0].body.code, 'PASUGO_ALREADY_CLAIMED');
    const assignedRider = winners[0].rider;

    // 6. Advance stages -> heading to store -> arrived -> purchasing
    for (const st of ['rider_heading_to_store', 'arrived_at_store', 'purchasing_items']) {
      const r = await fetch(`${baseUrl}/api/pasugo/rider/requests/${order.id}/status`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${assignedRider.token}`,
        },
        body: JSON.stringify({ status: st }),
      });
      assert.equal(r.status, 200);
    }

    // 7. Rider reports Fries unavailable & suggests Peach Mango Pie -> waits for customer approval
    const friesItem = order.items[1];
    const subRes = await fetch(
      `${baseUrl}/api/pasugo/rider/requests/${order.id}/items/${friesItem.id}/unavailable`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${assignedRider.token}`,
        },
        body: JSON.stringify({
          proposedName: 'Peach Mango Pie 3-Pack',
          proposedPrice: 120,
          notes: 'Large fries sold out right now',
        }),
      },
    );
    assert.equal(subRes.status, 200);
    const subOrder = (await subRes.json()) as any;
    assert.equal(subOrder.status, 'waiting_for_customer_approval');
    assert.equal(subOrder.substitutions.length, 1);

    // 7b. Rider cannot finalize purchase before customer responds to pending substitution
    const blockedReceipt = await fetch(`${baseUrl}/api/pasugo/rider/requests/${order.id}/receipt`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${assignedRider.token}`,
      },
      body: JSON.stringify({ receiptImageUrl: '/uploads/receipt.png', actualPurchaseAmount: 490 }),
    });
    assert.equal(blockedReceipt.status, 400);

    // 8. Customer approves substitution + sends in-app chat message
    const approveSubRes = await fetch(
      `${baseUrl}/api/pasugo/requests/${order.id}/substitutions/${subOrder.substitutions[0].id}/respond`,
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${customer.token}`,
        },
        body: JSON.stringify({ approved: true }),
      },
    );
    assert.equal(approveSubRes.status, 200);

    const msgRes = await fetch(`${baseUrl}/api/pasugo/requests/${order.id}/messages`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${customer.token}`,
      },
      body: JSON.stringify({ message: 'Yes please, Peach Mango Pie is great!' }),
    });
    assert.equal(msgRes.status, 201);

    // 9. Rider uploads actual store receipt image -> finalTotal = actualItems + locked fees!
    const receiptRes = await fetch(`${baseUrl}/api/pasugo/rider/requests/${order.id}/receipt`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${assignedRider.token}`,
      },
      body: JSON.stringify({
        receiptImageUrl: '/uploads/jollibee_receipt_test.png',
        actualPurchaseAmount: 490,
        storeName: jollibee.name,
      }),
    });
    assert.equal(receiptRes.status, 200);
    const withReceipt = (await receiptRes.json()) as any;
    assert.equal(withReceipt.status, 'purchase_completed');
    assert.equal(withReceipt.actualItemsCost, 490);
    assert.equal(
      withReceipt.finalTotal,
      Number((490 + order.serviceFee + order.deliveryFee + order.additionalFee).toFixed(2)),
    );

    // 10. Delivery stages -> customer confirms receipt & completes payment
    for (const st of ['heading_to_delivery', 'arrived_at_customer', 'delivered']) {
      const r = await fetch(`${baseUrl}/api/pasugo/rider/requests/${order.id}/status`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${assignedRider.token}`,
        },
        body: JSON.stringify({ status: st }),
      });
      assert.equal(r.status, 200);
    }

    const doneRes = await fetch(`${baseUrl}/api/pasugo/requests/${order.id}/confirm-delivery`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${customer.token}` },
    });
    assert.equal(doneRes.status, 200);
    const completed = (await doneRes.json()) as any;
    assert.equal(completed.status, 'completed');
    assert.equal(completed.paymentStatus, 'paid');

    // 11. Admin overview, receipt verification, config update & CSV export
    const adminOvRes = await fetch(`${baseUrl}/api/admin/pasugo/overview?status=completed`, {
      headers: { Authorization: `Bearer ${admin.token}` },
    });
    assert.equal(adminOvRes.status, 200);
    const adminOv = (await adminOvRes.json()) as any;
    assert.equal(adminOv.requests.length, 1);

    const verifyRes = await fetch(`${baseUrl}/api/admin/pasugo/receipts/${order.id}/verify`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${admin.token}`,
      },
      body: JSON.stringify({ verified: true, discrepancyFlagged: false }),
    });
    assert.equal(verifyRes.status, 200);

    const csvRes = await fetch(`${baseUrl}/api/admin/pasugo/reports/export`, {
      headers: { Authorization: `Bearer ${admin.token}` },
    });
    assert.equal(csvRes.status, 200);
    const csv = await csvRes.text();
    assert.ok(csv.includes('Jollibee Tagoloan'));
  } finally {
    cleanup();
  }
});

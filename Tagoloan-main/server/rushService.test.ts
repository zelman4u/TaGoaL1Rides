import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';

async function startTempServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `rush-test-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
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
  assert.equal(res.status, 200, `Login failed for ${identifier}`);
  return (await res.json()) as { token: string; user: { id: string; fullName: string } };
}

test('Phase 12: Tagoloan Rush Customer-Choice Booking, Anonymous Privacy, Rider Verification, Terminals, Service Areas & Policy-Gated Pricing', async () => {
  const { baseUrl, cleanup } = await startTempServer();
  try {
    // 1. Bootstrap Admin & login accounts
    const adminRes = await fetch(`${baseUrl}/api/auth/bootstrap-admin`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Rush Admin',
        email: 'rushadmin@tagoloan.ph',
        phone: '+639179990001',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminRes.status, 201);
    const adminAuth = (await adminRes.json()) as { token: string; user: { id: string } };

    const paxAuth = await login(baseUrl, 'muhammad@rider.app', 'Passenger123!');
    const carlosAuth = await login(baseUrl, 'carlos@rider.app', 'Rider123!');
    const lucasAuth = await login(baseUrl, 'lucas@rider.app', 'Rider123!');
    const elenaAuth = await login(baseUrl, 'elena@rider.app', 'Rider123!'); // unverified

    const authHeaders = (token: string) => ({
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    });

    // 2. Verify Initial Directory Integrity (10 Barangays, all pending_confirmation, all 4 fare policies pending_configuration)
    const dirRes = await fetch(`${baseUrl}/api/rush/directory`);
    assert.equal(dirRes.status, 200);
    const dir = (await dirRes.json()) as {
      barangays: Array<{ id: string; name: string; lat: number; lng: number }>;
      serviceAreas: Array<{
        barangayId: string;
        overallStatus: string;
        services: Record<string, string>;
      }>;
      terminals: Array<{ id: string; lat: number | null; verificationStatus: string }>;
      farePolicies: Array<{ serviceType: string; status: string; baseFee: number | null }>;
    };
    assert.equal(dir.barangays.length, 10, 'Must contain all 10 Tagoloan barangays');
    assert.ok(
      dir.barangays.some((b) => b.name === 'Rosario' && b.lng > 124.82),
      'Barangay Rosario must be present with verified PhilAtlas coordinates',
    );
    assert.ok(
      dir.serviceAreas.every((s) => s.overallStatus === 'pending_confirmation'),
      'Barangays must NOT auto-activate before Admin confirmation',
    );
    assert.equal(dir.farePolicies.length, 4);
    assert.ok(
      dir.farePolicies.every((p) => p.status === 'pending_configuration' && p.baseFee === null),
      'Unconfirmed fare policies must never publish fabricated official rates',
    );
    assert.ok(
      dir.terminals.every((t) => t.lat === null),
      'Researched terminal leads without verified GPS must leave coordinates empty',
    );

    // 3. Terminal CRUD & Validation (Valid, Unverified, Invalid Coordinates Rejected, Deactivate)
    const badTermRes = await fetch(`${baseUrl}/api/admin/rush/terminals`, {
      method: 'POST',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({
        name: 'Bad Coords Terminal',
        barangayId: 'brgy_poblacion',
        lat: 14.5995, // Manila — invalid for Tagoloan!
        lng: 120.9842,
      }),
    });
    assert.equal(badTermRes.status, 400, 'Invalid out-of-bounds terminal coordinates must be rejected');

    const verifiedTermRes = await fetch(`${baseUrl}/api/admin/rush/terminals`, {
      method: 'POST',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({
        name: 'Poblacion Confirmed Rush Hub',
        category: 'rush_waiting_area',
        barangayId: 'brgy_poblacion',
        landmark: 'Beside Tagoloan Municipal Plaza',
        lat: 8.5392,
        lng: 124.7541,
        rushAffiliation: 'confirmed',
        serviceTypes: ['pasakay', 'pasugo', 'pabili'],
        status: 'active',
        verificationStatus: 'VERIFIED',
        source: 'Tagoloan Rush Admin Confirmation',
      }),
    });
    assert.equal(verifiedTermRes.status, 201);
    const verifiedTerm = ((await verifiedTermRes.json()) as { terminal: { id: string } }).terminal;

    const unverifiedTermRes = await fetch(`${baseUrl}/api/admin/rush/terminals`, {
      method: 'POST',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({
        name: 'Casinglot Crossing Lead',
        barangayId: 'brgy_casinglot',
        verificationStatus: 'UNVERIFIED',
        status: 'inactive',
      }),
    });
    assert.equal(unverifiedTermRes.status, 201);
    const unverifiedTerm = (
      (await unverifiedTermRes.json()) as {
        terminal: { id: string; lat: number | null; verificationStatus: string };
      }
    ).terminal;
    assert.equal(unverifiedTerm.lat, null);
    assert.equal(unverifiedTerm.verificationStatus, 'UNVERIFIED');

    // Temporarily deactivate verified terminal
    const deactRes = await fetch(`${baseUrl}/api/admin/rush/terminals/${verifiedTerm.id}`, {
      method: 'PATCH',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({ status: 'inactive' }),
    });
    assert.equal(deactRes.status, 200);

    // 4. Service Area Independent Per-Service Configuration
    const areaRes = await fetch(`${baseUrl}/api/admin/rush/service-areas/brgy_poblacion`, {
      method: 'PUT',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({
        overallStatus: 'active',
        services: {
          pasakay: 'active',
          pasugo: 'active',
          pabili: 'active',
          pickup: 'temporarily_unavailable',
        },
        terminalIds: [verifiedTerm.id],
      }),
    });
    assert.equal(areaRes.status, 200);

    // 5. Customer creates ANONYMOUS Pabili request
    const createAnonRes = await fetch(`${baseUrl}/api/rush/requests`, {
      method: 'POST',
      headers: authHeaders(paxAuth.token),
      body: JSON.stringify({
        serviceType: 'pabili',
        title: 'Buy Medicine & Groceries at Poblacion',
        description: 'Need paracetamol and bottled water delivered discreetly.',
        pickupBarangay: 'Poblacion',
        pickupLocation: 'Rose Pharmacy Poblacion',
        destinationBarangay: 'Baluarte',
        destinationLocation: 'Zone 3 Baluarte Gate',
        storeName: 'Rose Pharmacy',
        itemInstructions: '1 box Biogesic + 2x 1L water',
        isAnonymous: true,
      }),
    });
    assert.equal(createAnonRes.status, 201);
    const anonReq = (
      (await createAnonRes.json()) as {
        request: {
          id: string;
          status: string;
          agreedPricingSnapshot: { policyStatus: string; baseFee: number | null };
        };
      }
    ).request;
    assert.equal(anonReq.status, 'open');
    assert.equal(anonReq.agreedPricingSnapshot.policyStatus, 'pending_configuration');

    // 6. Unverified Rider (Elena) CANNOT respond -> 403 RIDER_NOT_VERIFIED
    const elenaResp = await fetch(`${baseUrl}/api/rush/rider/requests/${anonReq.id}/respond`, {
      method: 'POST',
      headers: authHeaders(elenaAuth.token),
      body: JSON.stringify({
        reportedBarangay: 'Poblacion',
        reportedLandmark: 'Public Market',
      }),
    });
    assert.equal(elenaResp.status, 403);

    // 7. Verified Rider sees ANONYMOUS request with customer identity strictly redacted
    const riderFeedRes = await fetch(`${baseUrl}/api/rush/rider/requests`, {
      headers: authHeaders(carlosAuth.token),
    });
    assert.equal(riderFeedRes.status, 200);
    const riderFeed = (
      (await riderFeedRes.json()) as {
        requests: Array<{
          id: string;
          customerId: string;
          customerDisplayName: string;
          customerPhone: string;
          customerIdentityHidden: boolean;
        }>;
      }
    ).requests;
    const seenAnon = riderFeed.find((r) => r.id === anonReq.id);
    assert.ok(seenAnon);
    assert.equal(seenAnon.customerId, 'anonymous');
    assert.equal(seenAnon.customerDisplayName, 'Anonymous Customer');
    assert.equal(seenAnon.customerPhone, '');
    assert.equal(seenAnon.customerIdentityHidden, true);

    // 8. Rider reports dynamic location + TWO Verified Riders (Carlos & Lucas) respond -> NO auto-assign!
    const locRes = await fetch(`${baseUrl}/api/rush/rider/location-report`, {
      method: 'POST',
      headers: authHeaders(carlosAuth.token),
      body: JSON.stringify({
        reportedBarangay: 'Poblacion',
        reportedLandmark: 'Near Municipal Hall',
        locationSource: 'manual',
      }),
    });
    assert.equal(locRes.status, 200);

    const carlosResp = await fetch(`${baseUrl}/api/rush/rider/requests/${anonReq.id}/respond`, {
      method: 'POST',
      headers: authHeaders(carlosAuth.token),
      body: JSON.stringify({
        reportedBarangay: 'Poblacion',
        reportedLandmark: 'Beside Rose Pharmacy',
        etaNote: '3 mins away',
        message: 'Available now for Pabili.',
      }),
    });
    assert.equal(carlosResp.status, 201);
    const carlosRespData = (
      (await carlosResp.json()) as { response: { id: string }; request: { status: string } }
    );
    assert.equal(carlosRespData.request.status, 'open', 'Must NOT auto-assign first rider');

    const lucasResp = await fetch(`${baseUrl}/api/rush/rider/requests/${anonReq.id}/respond`, {
      method: 'POST',
      headers: authHeaders(lucasAuth.token),
      body: JSON.stringify({
        reportedBarangay: 'Santa Cruz',
        reportedLandmark: 'Highway Crossing',
        etaNote: '8 mins away',
      }),
    });
    assert.equal(lucasResp.status, 201);
    const lucasRespData = ((await lucasResp.json()) as { response: { id: string } });

    // 9. Security: Rider CANNOT unilaterally open chat on an anonymous request before customer initiates
    const riderBlockedChat = await fetch(
      `${baseUrl}/api/rush/requests/${anonReq.id}/responses/${carlosRespData.response.id}/chat`,
      {
        method: 'POST',
        headers: authHeaders(carlosAuth.token),
      },
    );
    assert.equal(riderBlockedChat.status, 403);

    // 10. Customer initiates private chat with preferred rider (Carlos) -> still masked until BOOKED
    const custChatRes = await fetch(
      `${baseUrl}/api/rush/requests/${anonReq.id}/responses/${carlosRespData.response.id}/chat`,
      {
        method: 'POST',
        headers: authHeaders(paxAuth.token),
      },
    );
    assert.equal(custChatRes.status, 200);
    const convId = ((await custChatRes.json()) as { conversation: { id: string } }).conversation.id;

    // Unselected rider (Lucas) cannot read private messages in Carlos's conversation -> 403
    const lucasSnoopRes = await fetch(
      `${baseUrl}/api/messenger/conversations/${convId}/messages`,
      { headers: authHeaders(lucasAuth.token) },
    );
    assert.equal(lucasSnoopRes.status, 403);

    // 11. Customer confirms Carlos -> Atomic BOOKED confirmation!
    const confirmRes = await fetch(`${baseUrl}/api/rush/requests/${anonReq.id}/confirm-rider`, {
      method: 'POST',
      headers: authHeaders(paxAuth.token),
      body: JSON.stringify({ responseId: carlosRespData.response.id }),
    });
    assert.equal(confirmRes.status, 200);
    const bookedReq = (
      (await confirmRes.json()) as {
        request: {
          status: string;
          selectedRiderId: string;
          bookedCommentText: string;
        };
      }
    ).request;
    assert.equal(bookedReq.status, 'booked');
    assert.equal(bookedReq.selectedRiderId, carlosAuth.user.id);
    assert.ok(bookedReq.bookedCommentText.startsWith('BOOKED'));

    // Duplicate booking confirmation must be rejected -> 409
    const dupConfirm = await fetch(`${baseUrl}/api/rush/requests/${anonReq.id}/confirm-rider`, {
      method: 'POST',
      headers: authHeaders(paxAuth.token),
      body: JSON.stringify({ responseId: lucasRespData.response.id }),
    });
    assert.equal(dupConfirm.status, 409);

    // Unselected rider (Lucas) CANNOT advance or claim Carlos's booked request -> 403
    const lucasHijack = await fetch(`${baseUrl}/api/rush/requests/${anonReq.id}/status`, {
      method: 'POST',
      headers: authHeaders(lucasAuth.token),
      body: JSON.stringify({ status: 'in_progress' }),
    });
    assert.equal(lucasHijack.status, 403);

    // Selected rider (Carlos) CAN advance booked -> in_progress -> completed
    const startRes = await fetch(`${baseUrl}/api/rush/requests/${anonReq.id}/status`, {
      method: 'POST',
      headers: authHeaders(carlosAuth.token),
      body: JSON.stringify({ status: 'in_progress', note: 'Purchased items, heading to Baluarte' }),
    });
    assert.equal(startRes.status, 200);

    const completeRes = await fetch(`${baseUrl}/api/rush/requests/${anonReq.id}/status`, {
      method: 'POST',
      headers: authHeaders(carlosAuth.token),
      body: JSON.stringify({ status: 'completed', note: 'Delivered safely' }),
    });
    assert.equal(completeRes.status, 200);

    // 12. Pricing Policy Confirmation & Immutability on Existing Booked Request
    const badPolicy = await fetch(`${baseUrl}/api/admin/rush/fare-policies/pabili`, {
      method: 'PUT',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({ status: 'confirmed' }), // missing baseFee
    });
    assert.equal(badPolicy.status, 400);

    const okPolicy = await fetch(`${baseUrl}/api/admin/rush/fare-policies/pabili`, {
      method: 'PUT',
      headers: authHeaders(adminAuth.token),
      body: JSON.stringify({
        status: 'confirmed',
        baseFee: 40,
        perKmRate: 10,
        waitingChargePerMin: 2,
        cancellationFee: 20,
        notes: 'Confirmed by Tagoloan Rush Admin',
      }),
    });
    assert.equal(okPolicy.status, 200);

    // Verify Admin Overview metrics & policy history & immutability of earlier booking
    const overviewRes = await fetch(`${baseUrl}/api/admin/rush/overview`, {
      headers: authHeaders(adminAuth.token),
    });
    assert.equal(overviewRes.status, 200);
    const overview = (await overviewRes.json()) as {
      metrics: { verifiedRiders: number; unverifiedRiders: number; availableVerifiedRiders: number };
      farePolicyHistory: Array<{ serviceType: string }>;
      serviceRequests: Array<{
        id: string;
        agreedPricingSnapshot: { policyStatus: string; baseFee: number | null };
      }>;
    };
    assert.equal(overview.metrics.verifiedRiders, 3, 'Carlos, Lucas & Marco are seeded verified');
    assert.equal(overview.metrics.unverifiedRiders, 1, 'Elena is unverified');
    assert.ok(overview.metrics.availableVerifiedRiders <= overview.metrics.verifiedRiders);
    assert.equal(overview.farePolicyHistory.length, 1);
    const earlierBooking = overview.serviceRequests.find((r) => r.id === anonReq.id);
    assert.equal(
      earlierBooking?.agreedPricingSnapshot.policyStatus,
      'pending_configuration',
      'Existing booking must preserve its original agreed pricing snapshot even after policy updates',
    );
  } finally {
    cleanup();
  }
});

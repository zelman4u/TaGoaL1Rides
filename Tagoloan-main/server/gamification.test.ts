import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';
import { GamificationEngine } from './gamification';

async function startTempServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `gamification-test-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
  );
  const { app, store, hub } = createRiderApp(tmpFile);
  const server = await new Promise<ReturnType<typeof app.listen>>((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : 0;
  const baseUrl = `http://127.0.0.1:${port}`;
  return {
    baseUrl,
    store,
    hub,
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
  return (await res.json()) as { token: string; user: { id: string; role: string } };
}

test('Gamification end-to-end: verified rides, referrals, idempotency, anti-fraud disputes, voucher redemption, leaderboards, and Admin awards', async () => {
  const { baseUrl, store, hub, cleanup } = await startTempServer();
  try {
    // 1. Bootstrap Admin & login seeded passenger + approved rider
    const adminRes = await fetch(`${baseUrl}/api/auth/bootstrap-admin`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Rewards Admin',
        email: 'rewards-admin@tagoloan.ph',
        phone: '+639170009999',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminRes.status, 201);
    const admin = (await adminRes.json()) as { token: string };

    // Use seeded passenger & rider directly via store to get credentials or register fresh passenger
    const pasDashSeeded = store.getState().rewardAccounts.find((a) => a.role === 'passenger')!;
    assert.ok(pasDashSeeded.referralCode);

    // 2. Register a new Passenger with referral code from seeded passenger
    const regPasRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Maya Santos',
        email: 'maya@passenger.ph',
        phone: '+639175551234',
        password: 'Password123!',
        referralCode: pasDashSeeded.referralCode,
      }),
    });
    assert.equal(regPasRes.status, 201);
    const maya = (await regPasRes.json()) as { token: string; user: { id: string } };

    // Check initial dashboard (Bronze, 0 pts)
    const initDashRes = await fetch(`${baseUrl}/api/gamification/me`, {
      headers: { Authorization: `Bearer ${maya.token}` },
    });
    assert.equal(initDashRes.status, 200);
    const initDash = (await initDashRes.json()) as any;
    assert.equal(initDash.account.currentTierSlug, 'bronze');
    assert.equal(initDash.account.availablePoints, 0);
    assert.equal(initDash.account.referredByUserId, pasDashSeeded.userId);

    const referrerPtsBefore = store
      .getState()
      .rewardAccounts.find((a) => a.userId === pasDashSeeded.userId)!.availablePoints;

    // 3. Login approved seeded rider (carlos@rider.app / Rider123!)
    const rider = await login(baseUrl, 'carlos@rider.app', 'Rider123!');
    const rdrAccBefore = store
      .getState()
      .rewardAccounts.find((a) => a.userId === rider.user.id)!;
    const riderPtsBefore = rdrAccBefore.availablePoints;

    // 4. Create booking -> rider accepts -> arrives -> starts -> completes
    const riderVehicle = store.getState().vehicles.find((v) => v.riderId === rider.user.id);
    const catId = riderVehicle?.categoryId ?? store.getState().rideCategories[0].id;
    const bookingRes = await fetch(`${baseUrl}/api/bookings`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${maya.token}`,
      },
      body: JSON.stringify({
        categoryId: catId,
        pickup: { name: 'Tagoloan Plaza', address: 'Poblacion', lat: 8.5394, lng: 124.7538, mapX: 25, mapY: 44 },
        destination: { name: 'PHIVIDEC Gate', address: 'Sta. Cruz', lat: 8.556, lng: 124.772, mapX: 65, mapY: 28 },
        paymentMethod: 'cash',
      }),
    });
    assert.equal(bookingRes.status, 201);
    const booking = (await bookingRes.json()) as any;

    // Accept & transition to completed
    const acceptRes = await fetch(`${baseUrl}/api/rider/bookings/${booking.id}/accept`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${rider.token}` },
    });
    assert.equal(acceptRes.status, 200);

    for (const status of ['arrived', 'started', 'completed']) {
      const stRes = await fetch(`${baseUrl}/api/rider/bookings/${booking.id}/status`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${rider.token}`,
        },
        body: JSON.stringify({ status, confirmCompletion: status === 'completed' }),
      });
      assert.equal(stRes.status, 200);
    }

    // Verify Maya earned ride points + first_ride_explorer badge + referrer got referral bonus
    const afterTripRes = await fetch(`${baseUrl}/api/gamification/me`, {
      headers: { Authorization: `Bearer ${maya.token}` },
    });
    const afterTrip = (await afterTripRes.json()) as any;
    assert.ok(afterTrip.account.availablePoints > 0, 'Passenger should earn points on completed ride');
    assert.ok(
      afterTrip.achievements.some((a: any) => a.slug === 'first_ride_explorer'),
      'Passenger should unlock First Ride Explorer badge',
    );
    const referrerPtsAfter = store
      .getState()
      .rewardAccounts.find((a) => a.userId === pasDashSeeded.userId)!.availablePoints;
    assert.ok(
      referrerPtsAfter > referrerPtsBefore,
      'Referrer must receive referral bonus after referred passenger completes first verified ride',
    );
    const riderPtsAfter = store
      .getState()
      .rewardAccounts.find((a) => a.userId === rider.user.id)!.availablePoints;
    assert.ok(riderPtsAfter > riderPtsBefore, 'Rider should earn points on verified trip');

    // 5. Idempotency check: calling onTripCompleted again for same booking must NOT double-issue points
    const engine = new GamificationEngine(store, hub);
    const ptsBeforeDup = afterTrip.account.availablePoints;
    const rawBooking = store.getState().bookings.find((b) => b.id === booking.id)!;
    engine.onTripCompleted(rawBooking);
    const ptsAfterDup = store
      .getState()
      .rewardAccounts.find((a) => a.userId === maya.user.id)!.availablePoints;
    assert.equal(ptsAfterDup, ptsBeforeDup, 'Duplicate completion event must be idempotent');

    // 6. Rate trip 5 stars -> Rider receives 5-star bonus points
    const rPtsBeforeRate = store
      .getState()
      .rewardAccounts.find((a) => a.userId === rider.user.id)!.availablePoints;
    const rateRes = await fetch(`${baseUrl}/api/bookings/${booking.id}/rate`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${maya.token}`,
      },
      body: JSON.stringify({ stars: 5, comment: 'Very smooth and safe motorcycle ride!' }),
    });
    assert.equal(rateRes.status, 200);
    const rPtsAfterRate = store
      .getState()
      .rewardAccounts.find((a) => a.userId === rider.user.id)!.availablePoints;
    assert.ok(rPtsAfterRate > rPtsBeforeRate, 'Rider should earn 5-star service bonus');

    // 7. Anti-fraud: Cancelled booking & Disputed booking must earn 0 points
    const cancelBookRes = await fetch(`${baseUrl}/api/bookings`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${maya.token}`,
      },
      body: JSON.stringify({
        categoryId: catId,
        pickup: { name: 'Tagoloan Plaza', address: 'Poblacion', lat: 8.5394, lng: 124.7538, mapX: 25, mapY: 44 },
        destination: { name: 'Casinglot', address: 'Casinglot', lat: 8.531, lng: 124.765, mapX: 52, mapY: 60 },
        paymentMethod: 'cash',
      }),
    });
    const cancelBooking = (await cancelBookRes.json()) as any;
    await fetch(`${baseUrl}/api/bookings/${cancelBooking.id}/cancel`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${maya.token}` },
      body: JSON.stringify({ reason: 'Changed mind' }),
    });
    engine.onTripCompleted(store.getState().bookings.find((b) => b.id === cancelBooking.id)!);
    assert.equal(
      store.getState().rewardAccounts.find((a) => a.userId === maya.user.id)!.availablePoints,
      ptsBeforeDup,
      'Cancelled rides must earn 0 points',
    );

    // Disputed booking test
    const disputedBookingId = store.createId('bkg');
    const disputedBooking = { ...rawBooking, id: disputedBookingId, status: 'completed' as const };
    store.getState().bookings.push(disputedBooking);
    store.getState().supportTickets.push({
      id: store.createId('tkt'),
      userId: maya.user.id,
      bookingId: disputedBookingId,
      category: 'sos',
      subject: 'Dispute test',
      description: 'Open safety dispute',
      status: 'open',
      createdAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    });
    engine.onTripCompleted(disputedBooking);
    assert.equal(
      store.getState().rewardAccounts.find((a) => a.userId === maya.user.id)!.availablePoints,
      ptsBeforeDup,
      'Disputed rides must be excluded from rewards',
    );

    // 8. Voucher Redemption: give Maya enough points via bronze voucher or test insufficient points first
    const bronzeVoucher = afterTrip.availableVouchers.find((v: any) => v.minTierSlug === 'bronze');
    assert.ok(bronzeVoucher, 'Should have a Bronze passenger voucher');

    // First verify insufficient points rejection if cost > available
    if (afterTrip.account.availablePoints < bronzeVoucher.pointsCost) {
      const failRedeem = await fetch(`${baseUrl}/api/gamification/vouchers/${bronzeVoucher.id}/redeem`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${maya.token}` },
      });
      assert.equal(failRedeem.status, 400);
    }

    // Grant points & redeem successfully, then mark used
    const mayaAcc = store.getState().rewardAccounts.find((a) => a.userId === maya.user.id)!;
    mayaAcc.availablePoints += 400;
    mayaAcc.lifetimePoints += 400;
    store.save();

    const redeemRes = await fetch(`${baseUrl}/api/gamification/vouchers/${bronzeVoucher.id}/redeem`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${maya.token}` },
    });
    assert.equal(redeemRes.status, 201);
    const redeemBody = (await redeemRes.json()) as any;
    assert.equal(redeemBody.redemption.status, 'available');
    assert.ok(redeemBody.redemption.code.startsWith('TR-'));

    const useRes = await fetch(`${baseUrl}/api/gamification/redemptions/${redeemBody.redemption.id}/use`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${maya.token}` },
    });
    assert.equal(useRes.status, 200);
    const useBody = (await useRes.json()) as any;
    assert.equal(useBody.redemption.status, 'used');

    // 9. Leaderboards: Passenger (3 categories) & Rider (4 categories) + historical month preservation
    store.getState().leaderboardSnapshots['2025-11:rider:overall_performance'] = [
      {
        monthKey: '2025-11',
        role: 'rider',
        category: 'overall_performance',
        userId: rider.user.id,
        fullName: 'Carlos Mendoza',
        avatarUrl: '',
        tierSlug: 'gold',
        rank: 1,
        score: 215.5,
        metricValue: 215.5,
        metricLabel: '215.5 pts',
        verifiedRides: 42,
        rating: 4.95,
      },
    ];
    store.save();

    const rdrBoardRes = await fetch(
      `${baseUrl}/api/gamification/leaderboards?role=rider&category=overall_performance`,
      { headers: { Authorization: `Bearer ${rider.token}` } },
    );
    assert.equal(rdrBoardRes.status, 200);
    const rdrBoard = (await rdrBoardRes.json()) as any;
    assert.ok(rdrBoard.entries.length >= 1);
    assert.ok(rdrBoard.availableMonths.includes('2025-11'), 'Historical month snapshot must be retained');

    const histBoardRes = await fetch(
      `${baseUrl}/api/gamification/leaderboards?role=rider&category=overall_performance&monthKey=2025-11`,
      { headers: { Authorization: `Bearer ${rider.token}` } },
    );
    const histBoard = (await histBoardRes.json()) as any;
    assert.equal(histBoard.entries[0].score, 215.5);

    // 10. Admin Gamification Controls: overview, config update, voucher/challenge creation, finalize monthly awards
    const adminOverviewRes = await fetch(`${baseUrl}/api/admin/gamification/overview`, {
      headers: { Authorization: `Bearer ${admin.token}` },
    });
    assert.equal(adminOverviewRes.status, 200);
    const adminOverview = (await adminOverviewRes.json()) as any;
    assert.ok(adminOverview.tiers.length === 8);
    assert.ok(adminOverview.analytics.totalPointsIssued > 0);

    const cfgRes = await fetch(`${baseUrl}/api/admin/gamification/config`, {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${admin.token}`,
      },
      body: JSON.stringify({
        promoCampaignName: 'Fiesta Double Points',
        promoCampaignMultiplier: 2.0,
        promoCampaignActive: true,
      }),
    });
    assert.equal(cfgRes.status, 200);
    const cfgBody = (await cfgRes.json()) as any;
    assert.equal(cfgBody.config.promoCampaignActive, true);
    assert.equal(cfgBody.config.promoCampaignMultiplier, 2.0);

    const newVoucherRes = await fetch(`${baseUrl}/api/admin/gamification/vouchers`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${admin.token}`,
      },
      body: JSON.stringify({
        role: 'passenger',
        title: 'Fiesta ₱40 Off',
        description: 'Special Tagoloan promo voucher',
        pointsCost: 120,
        discountPhp: 40,
        minTierSlug: 'bronze',
        stock: 50,
      }),
    });
    assert.equal(newVoucherRes.status, 201);

    const newChgRes = await fetch(`${baseUrl}/api/admin/gamification/challenges`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${admin.token}`,
      },
      body: JSON.stringify({
        role: 'rider',
        title: 'Weekend Safety Sprint',
        description: 'Complete 8 verified rides this week',
        cadence: 'weekly',
        metric: 'completed_rides',
        targetCount: 8,
        bonusPoints: 180,
      }),
    });
    assert.equal(newChgRes.status, 201);

    const finalizeRes = await fetch(`${baseUrl}/api/admin/gamification/awards/finalize`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${admin.token}`,
      },
      body: JSON.stringify({}),
    });
    assert.equal(finalizeRes.status, 201);
    const finalized = (await finalizeRes.json()) as any;
    assert.equal(finalized.awards.length, 2, 'Should finalize both Rider of the Month and Passenger of the Month');
    assert.ok(finalized.awards.some((a: any) => a.awardType === 'rider_of_the_month'));
    assert.ok(finalized.awards.some((a: any) => a.awardType === 'passenger_of_the_month'));

    // Finalizing same month twice should be idempotent (0 new duplicates)
    const finalizeAgainRes = await fetch(`${baseUrl}/api/admin/gamification/awards/finalize`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${admin.token}`,
      },
      body: JSON.stringify({}),
    });
    const finalizedAgain = (await finalizeAgainRes.json()) as any;
    assert.equal(finalizedAgain.awards.length, 0);
  } finally {
    cleanup();
  }
});

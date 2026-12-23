import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';
import { RIDER_COMPLIANCE_WINDOW_MS } from './store';

async function startTempServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `rider-compliance-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
  );
  const { app, store } = createRiderApp(tmpFile);
  const server = await new Promise<ReturnType<typeof app.listen>>((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : 0;
  const baseUrl = `http://127.0.0.1:${port}`;
  return {
    baseUrl,
    store,
    cleanup: () => {
      server.close();
      if (fs.existsSync(tmpFile)) fs.unlinkSync(tmpFile);
    },
  };
}

test('Rider registers with basic info, completes vehicle + compliance inside Rider Portal while operations stay locked, unlocks on Admin approval, and auto-deletes after 4 days', async () => {
  const { baseUrl, store, cleanup } = await startTempServer();
  try {
    // 1. Bootstrap Admin
    const adminRes = await fetch(`${baseUrl}/api/auth/bootstrap-admin`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Ops Admin',
        email: 'ops@tagoloan.ph',
        phone: '+639170001111',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminRes.status, 201);
    const adminData = (await adminRes.json()) as { token: string };

    // 2. Register Rider A with BASIC fields ONLY (no vehicle/compliance at registration!)
    const regRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        role: 'rider',
        fullName: 'Rico Dela Cruz',
        email: 'rico@rider.app',
        phone: '+639178880001',
        password: 'RiderPassword123!',
      }),
    });
    assert.equal(regRes.status, 201);
    const regData = (await regRes.json()) as any;
    assert.ok(regData.token);
    assert.equal(regData.user.status, 'pending_approval');
    assert.equal(regData.compliance.submittedDocTypes.length, 0);
    assert.equal(regData.compliance.missingDocTypes.length, 6);
    assert.ok(regData.compliance.missingDocTypes.includes('profile_photo'));
    assert.ok(regData.compliance.missingDocTypes.includes('government_id'));

    // 3. Rider A can open portal, but ALL operations (availability, GPS location) are LOCKED -> 403
    const onlineBlocked = await fetch(`${baseUrl}/api/rider/availability`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({ isOnline: true }),
    });
    assert.equal(onlineBlocked.status, 403);

    const locBlocked = await fetch(`${baseUrl}/api/rider/location`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({ lat: 8.54, lng: 124.75, mapX: 25, mapY: 44 }),
    });
    assert.equal(locBlocked.status, 403);

    // 4. Rider A fills Vehicle & Identity details INSIDE Rider Portal (/api/rider/onboarding)
    const onboardRes = await fetch(`${baseUrl}/api/rider/onboarding`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({
        categoryId: 'cat_motorcycle',
        vehicleMakeModel: 'Honda Click 160',
        plateNumber: 'K10-991',
        vehicleColor: 'Matte Black',
        licenseNumber: 'DL-10-9911',
        govIdNumber: 'PH-ID-9911',
      }),
    });
    assert.equal(onboardRes.status, 200);
    const onboardData = (await onboardRes.json()) as any;
    assert.equal(onboardData.compliance.submittedDocTypes.length, 3);
    assert.deepEqual(onboardData.compliance.missingDocTypes, [
      'profile_photo',
      'vehicle_photo',
      'franchise_permit',
    ]);

    // 5. Admin tries to approve early before remaining compliance docs (including profile_photo) -> 400 blocked
    const earlyApprove = await fetch(`${baseUrl}/api/admin/riders/${regData.user.id}/review`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${adminData.token}`,
      },
      body: JSON.stringify({ decision: 'approved', notes: 'Early check' }),
    });
    assert.equal(earlyApprove.status, 400);

    // 5b. Rider uploads clear face photo & valid ID images via /api/uploads/image
    const tinyPngDataUrl =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    const photoUpRes = await fetch(`${baseUrl}/api/uploads/image`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({ dataUrl: tinyPngDataUrl, purpose: 'rider_face' }),
    });
    assert.equal(photoUpRes.status, 201);
    const photoUp = (await photoUpRes.json()) as { url: string };
    assert.ok(photoUp.url.startsWith('/uploads/'));

    // Rider cannot bypass Admin to set avatarUrl directly via /auth/profile
    const origAvatar = regData.user.avatarUrl;
    const directAvatarRes = await fetch(`${baseUrl}/api/auth/profile`, {
      method: 'PATCH',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({ avatarUrl: photoUp.url }),
    });
    assert.equal(directAvatarRes.status, 200);
    const directAvatarData = (await directAvatarRes.json()) as any;
    assert.equal(directAvatarData.user.avatarUrl, origAvatar, 'Rider avatar must stay locked until Admin validates');

    // 6. Rider A submits clear profile_photo + remaining compliance requirements INSIDE Rider Portal
    for (const [docType, documentNumber, fileUrl] of [
      ['profile_photo', 'CLEAR-SELFIE-2026', photoUp.url],
      ['government_id', 'PH-ID-9911', photoUp.url],
      ['vehicle_photo', 'INSPECT-2026-01', photoUp.url],
      ['franchise_permit', 'MTOP-TAG-2026-77', photoUp.url],
    ]) {
      const subRes = await fetch(`${baseUrl}/api/rider/documents`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${regData.token}`,
        },
        body: JSON.stringify({ docType, documentNumber, fileUrl }),
      });
      assert.equal(subRes.status, 201);
    }

    // 7. Admin validates & approves Rider A -> 200 unlocked AND profile picture auto-set to validated photo!
    const approveOk = await fetch(`${baseUrl}/api/admin/riders/${regData.user.id}/review`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${adminData.token}`,
      },
      body: JSON.stringify({ decision: 'approved', notes: 'All requirements verified' }),
    });
    assert.equal(approveOk.status, 200);
    const approveData = (await approveOk.json()) as any;
    assert.equal(
      approveData.user.avatarUrl,
      photoUp.url,
      'Validated rider clear photo must automatically become rider profile picture',
    );

    // 7b. Passenger can freely customize account + upload optional clear photo and optional valid ID
    const pasRegRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'Lina Gomez',
        email: 'lina@passenger.ph',
        phone: '+639175558899',
        password: 'Password123!',
      }),
    });
    assert.equal(pasRegRes.status, 201);
    const pasData = (await pasRegRes.json()) as any;
    const pasCustomRes = await fetch(`${baseUrl}/api/auth/profile`, {
      method: 'PATCH',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${pasData.token}`,
      },
      body: JSON.stringify({
        fullName: 'Lina Gomez-Cruz',
        avatarUrl: photoUp.url,
        validIdNumber: 'PH-DL-88210',
        validIdImageUrl: photoUp.url,
      }),
    });
    assert.equal(pasCustomRes.status, 200);
    const pasCustom = (await pasCustomRes.json()) as any;
    assert.equal(pasCustom.user.fullName, 'Lina Gomez-Cruz');
    assert.equal(pasCustom.user.avatarUrl, photoUp.url);
    assert.equal(pasCustom.passengerProfile.validIdNumber, 'PH-DL-88210');
    assert.equal(pasCustom.passengerProfile.validIdImageUrl, photoUp.url);
    assert.equal(pasCustom.passengerProfile.validIdStatus, 'submitted');

    // 8. Rider A operations now UNLOCKED -> 200!
    const onlineOk = await fetch(`${baseUrl}/api/rider/availability`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${regData.token}`,
      },
      body: JSON.stringify({ isOnline: true }),
    });
    assert.equal(onlineOk.status, 200);

    // 9. Register Rider B who never completes requirements within 4 days -> auto-deleted & banned!
    const regB = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        role: 'rider',
        fullName: 'Expired Applicant',
        email: 'expired@rider.app',
        phone: '+639178880099',
        password: 'RiderPassword123!',
      }),
    });
    assert.equal(regB.status, 201);
    const dataB = (await regB.json()) as any;

    const purged = store.purgeExpiredUnverifiedRiders(Date.now() + RIDER_COMPLIANCE_WINDOW_MS + 60_000);
    assert.ok(purged.includes(dataB.user.id));
    assert.equal(store.findUserById(dataB.user.id), undefined);
    assert.ok(store.isIdentifierBanned('expired@rider.app'));
  } finally {
    cleanup();
  }
});

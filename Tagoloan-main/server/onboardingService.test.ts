import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createRiderApp } from '../server';

async function startTempServer() {
  const tmpFile = path.join(
    os.tmpdir(),
    `onboarding-test-${Date.now()}-${Math.random().toString(16).slice(2)}.json`,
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

test('Section 11 Backend Onboarding: role-specific 13/14 steps, resume, skip, cross-device/logout sync, reset, RBAC, and versioned incremental updates', async () => {
  const { baseUrl, cleanup } = await startTempServer();
  try {
    const authHeaders = (token: string) => ({
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    });

    // 1. Bootstrap Admin
    const adminRes = await fetch(`${baseUrl}/api/auth/bootstrap-admin`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Onboarding Admin',
        email: 'onbadmin@tagoloan.ph',
        phone: '+639179001111',
        password: 'AdminPassword123!',
      }),
    });
    assert.equal(adminRes.status, 201);
    const adminToken = ((await adminRes.json()) as { token: string }).token;

    // 2. Register brand-new Passenger (no email OTP flag so immediate session for test)
    const regPaxRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        role: 'passenger',
        fullName: 'New Passenger Ana',
        email: 'newpax.ana@tagoloan.ph',
        phone: '+639171001111',
        password: 'Password123!',
      }),
    });
    assert.equal(regPaxRes.status, 201);
    const paxToken = ((await regPaxRes.json()) as { token: string }).token;

    // 3. Register brand-new Rider
    const regRiderRes = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        role: 'rider',
        fullName: 'New Rider Carlo',
        email: 'newrider.carlo@tagoloan.ph',
        phone: '+639172002222',
        password: 'Password123!',
      }),
    });
    assert.equal(regRiderRes.status, 201);
    const riderToken = ((await regRiderRes.json()) as { token: string }).token;

    // Scenario 1 & 5: Newly registered Passenger sees 13 Passenger-specific steps
    const paxMeRes = await fetch(`${baseUrl}/api/onboarding/me`, {
      headers: authHeaders(paxToken),
    });
    assert.equal(paxMeRes.status, 200);
    const paxMe = (await paxMeRes.json()) as {
      shouldAutoShow: boolean;
      steps: Array<{ id: string; role: string; titleEn: string; titleCeb: string }>;
      progress: { status: string; currentStep: number };
      faqs: Array<{ id: string }>;
    };
    assert.equal(paxMe.shouldAutoShow, true);
    assert.equal(paxMe.steps.length, 13);
    assert.ok(paxMe.steps.every((s) => s.role === 'passenger'));
    assert.equal(paxMe.progress.status, 'not_started');
    assert.ok(paxMe.faqs.length >= 3);

    // Scenario 2 & 5: Newly registered Rider sees 14 Rider-specific steps (completely distinct)
    const riderMeRes = await fetch(`${baseUrl}/api/onboarding/me`, {
      headers: authHeaders(riderToken),
    });
    assert.equal(riderMeRes.status, 200);
    const riderMe = (await riderMeRes.json()) as {
      shouldAutoShow: boolean;
      steps: Array<{ id: string; role: string }>;
      progress: { status: string; currentStep: number };
    };
    assert.equal(riderMe.shouldAutoShow, true);
    assert.equal(riderMe.steps.length, 14);
    assert.ok(riderMe.steps.every((s) => s.role === 'rider'));
    assert.notEqual(paxMe.steps[0].id, riderMe.steps[0].id);

    // Scenario 7: User saves in-progress onboarding at step 5 & resumes
    const progRes = await fetch(`${baseUrl}/api/onboarding/progress`, {
      method: 'PATCH',
      headers: authHeaders(paxToken),
      body: JSON.stringify({
        status: 'in_progress',
        currentStep: 5,
        completedStepIds: paxMe.steps.slice(0, 5).map((s) => s.id),
        language: 'ceb',
      }),
    });
    assert.equal(progRes.status, 200);

    const paxResume = (await (
      await fetch(`${baseUrl}/api/onboarding/me`, { headers: authHeaders(paxToken) })
    ).json()) as {
      shouldAutoShow: boolean;
      progress: { status: string; currentStep: number; language: string };
    };
    assert.equal(paxResume.shouldAutoShow, true);
    assert.equal(paxResume.progress.status, 'in_progress');
    assert.equal(paxResume.progress.currentStep, 5);
    assert.equal(paxResume.progress.language, 'ceb');

    // Scenario 6: Rider skips tutorial -> returning Rider no longer auto-triggered (Scenario 4)
    const skipRes = await fetch(`${baseUrl}/api/onboarding/progress`, {
      method: 'PATCH',
      headers: authHeaders(riderToken),
      body: JSON.stringify({ status: 'skipped', currentStep: 2 }),
    });
    assert.equal(skipRes.status, 200);
    const riderAfterSkip = (await (
      await fetch(`${baseUrl}/api/onboarding/me`, { headers: authHeaders(riderToken) })
    ).json()) as { shouldAutoShow: boolean; progress: { status: string } };
    assert.equal(riderAfterSkip.shouldAutoShow, false);
    assert.equal(riderAfterSkip.progress.status, 'skipped');

    // Scenario 3, 8, 9: Passenger completes onboarding -> stays completed after fresh login (new token/device)
    const completeRes = await fetch(`${baseUrl}/api/onboarding/progress`, {
      method: 'PATCH',
      headers: authHeaders(paxToken),
      body: JSON.stringify({
        status: 'completed',
        currentStep: 12,
        guidedTourCompleted: true,
        practiceCompleted: true,
      }),
    });
    assert.equal(completeRes.status, 200);

    const reloginRes = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ identifier: 'newpax.ana@tagoloan.ph', password: 'Password123!' }),
    });
    assert.equal(reloginRes.status, 200);
    const freshDeviceToken = ((await reloginRes.json()) as { token: string }).token;

    const syncedMe = (await (
      await fetch(`${baseUrl}/api/onboarding/me`, { headers: authHeaders(freshDeviceToken) })
    ).json()) as { shouldAutoShow: boolean; progress: { status: string; completedVersion: number } };
    assert.equal(syncedMe.shouldAutoShow, false, 'Completed onboarding must stay synced across logout/login & devices');
    assert.equal(syncedMe.progress.status, 'completed');
    assert.equal(syncedMe.progress.completedVersion, 1);

    // Scenario 14: Admin RBAC + Version Bump introducing ONLY 1 new feature step without repeating old steps
    const nonAdminBlocked = await fetch(`${baseUrl}/api/admin/onboarding/config`, {
      headers: authHeaders(paxToken),
    });
    assert.equal(nonAdminBlocked.status, 403);

    const adminGetRes = await fetch(`${baseUrl}/api/admin/onboarding/config`, {
      headers: authHeaders(adminToken),
    });
    assert.equal(adminGetRes.status, 200);
    const adminCfg = (await adminGetRes.json()) as {
      config: { passengerSteps: Array<Record<string, unknown>> };
      analytics: { completedCount: number; skippedCount: number };
    };
    assert.equal(adminCfg.analytics.completedCount, 1);
    assert.equal(adminCfg.analytics.skippedCount, 1);

    const updatedSteps = [
      ...adminCfg.config.passengerSteps,
      {
        id: 'pax_14_v2_new_feature',
        role: 'passenger',
        order: 14,
        category: 'services',
        stepTag: 'NEW IN V2',
        titleEn: 'New Feature Highlight',
        titleCeb: 'Bag-ong Feature',
        descriptionEn: 'Learn about our new scheduled errand reminder.',
        descriptionCeb: 'Kat-oni ang bag-ong scheduled errand reminder.',
        bulletsEn: ['Only new lessons appear after an update!'],
        bulletsCeb: ['Bag-ong leksyon lang ang mogawas inig update!'],
        whereToGo: 'Rush Board',
        targetTabIndex: 0,
        iconKey: 'sparkles',
        accentHex: '#2563EB',
        enabled: true,
        minVersion: 2,
      },
    ];
    const adminPutRes = await fetch(`${baseUrl}/api/admin/onboarding/config`, {
      method: 'PUT',
      headers: authHeaders(adminToken),
      body: JSON.stringify({
        bumpVersion: true,
        passengerSteps: updatedSteps,
      }),
    });
    assert.equal(adminPutRes.status, 200);

    const afterV2 = (await (
      await fetch(`${baseUrl}/api/onboarding/me`, { headers: authHeaders(freshDeviceToken) })
    ).json()) as {
      shouldAutoShow: boolean;
      isUpdateOnly: boolean;
      unseenNewSteps: Array<{ id: string }>;
    };
    assert.equal(afterV2.shouldAutoShow, true);
    assert.equal(afterV2.isUpdateOnly, true);
    assert.equal(afterV2.unseenNewSteps.length, 1);
    assert.equal(afterV2.unseenNewSteps[0].id, 'pax_14_v2_new_feature');

    // Scenario 10: Restart tutorial from Settings resets status cleanly
    const resetRes = await fetch(`${baseUrl}/api/onboarding/reset`, {
      method: 'POST',
      headers: authHeaders(riderToken),
    });
    assert.equal(resetRes.status, 200);
    const riderReset = (await (
      await fetch(`${baseUrl}/api/onboarding/me`, { headers: authHeaders(riderToken) })
    ).json()) as { shouldAutoShow: boolean; progress: { status: string; currentStep: number } };
    assert.equal(riderReset.shouldAutoShow, true);
    assert.equal(riderReset.progress.status, 'not_started');
    assert.equal(riderReset.progress.currentStep, 0);
  } finally {
    cleanup();
  }
});

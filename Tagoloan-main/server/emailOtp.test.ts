import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import http from 'node:http';
import { createRiderApp } from '../server';

function requestJson(
  baseUrl: string,
  method: string,
  urlPath: string,
  token?: string,
  body?: unknown,
): Promise<{ status: number; data: any }> {
  return new Promise((resolve, reject) => {
    const payload = body !== undefined ? JSON.stringify(body) : undefined;
    const req = http.request(
      `${baseUrl}${urlPath}`,
      {
        method,
        headers: {
          'Content-Type': 'application/json',
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
          ...(payload ? { 'Content-Length': Buffer.byteLength(payload) } : {}),
        },
      },
      (res) => {
        const chunks: Buffer[] = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          const raw = Buffer.concat(chunks).toString('utf8');
          let parsed: any = raw;
          try {
            parsed = JSON.parse(raw);
          } catch {}
          resolve({ status: res.statusCode ?? 0, data: parsed });
        });
      },
    );
    req.on('error', reject);
    if (payload) req.write(payload);
    req.end();
  });
}

test('Separate-step Email OTP verification on registration, Login 2FA challenge token security, resend cooldown, and password reset email', async () => {
  // Never hit live SMTP/Brevo/Resend from automated unit tests
  delete process.env.SMTP_HOST;
  delete process.env.SMTP_USER;
  delete process.env.SMTP_PASS;
  delete process.env.BREVO_API_KEY;
  delete process.env.RESEND_API_KEY;
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'tagoloan-email-otp-test-'));
  const dbPath = path.join(tmpDir, 'db.json');
  const { app, hub } = createRiderApp(dbPath);
  const server = http.createServer(app);
  hub.attach(server);

  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address() as { port: number };
  const baseUrl = `http://127.0.0.1:${addr.port}`;

  try {
    // 1. Register new Passenger with requireEmailOtp=true -> receives challengeToken (NO bearer session token yet!)
    const regRes = await requestJson(baseUrl, 'POST', '/api/auth/register', undefined, {
      role: 'passenger',
      fullName: 'Liza Cruz',
      email: 'liza.cruz@tagoloan.ph',
      phone: '+639175551234',
      password: 'Password123!',
      requireEmailOtp: true,
    });
    assert.equal(regRes.status, 201);
    assert.equal(regRes.data.requiresOtp, true);
    assert.equal(regRes.data.purpose, 'verify_email');
    assert.equal(regRes.data.token, undefined);
    assert.ok(regRes.data.challengeToken);
    assert.match(regRes.data.maskedEmail, /li\*+@tagoloan\.ph/);
    assert.ok(regRes.data.devPreviewCode);

    // 2. Verify that challengeToken CANNOT be abused as a regular Bearer token!
    const abuseAttempt = await requestJson(
      baseUrl,
      'GET',
      '/api/auth/me',
      regRes.data.challengeToken,
    );
    assert.equal(abuseAttempt.status, 401);

    // 3. Immediate resend triggers 30s cooldown (429)
    const fastResend = await requestJson(
      baseUrl,
      'POST',
      '/api/auth/resend-challenge-otp',
      undefined,
      { challengeToken: regRes.data.challengeToken },
    );
    assert.equal(fastResend.status, 429);
    assert.ok(fastResend.data.retryAfterSec > 0);

    // 4. Wrong OTP rejected (401), valid OTP unlocks full session & marks emailVerified = true
    const wrongOtp = await requestJson(
      baseUrl,
      'POST',
      '/api/auth/verify-challenge-otp',
      undefined,
      { challengeToken: regRes.data.challengeToken, code: '000000' },
    );
    assert.equal(wrongOtp.status, 401);

    const verifyRes = await requestJson(
      baseUrl,
      'POST',
      '/api/auth/verify-challenge-otp',
      undefined,
      { challengeToken: regRes.data.challengeToken, code: regRes.data.devPreviewCode },
    );
    assert.equal(verifyRes.status, 200);
    assert.ok(verifyRes.data.token);
    assert.equal(verifyRes.data.user.emailVerified, true);
    assert.equal(verifyRes.data.user.twoFactorEnabled, false);

    // 5. Enable Email 2FA inside Profile Security
    const secRes = await requestJson(
      baseUrl,
      'PATCH',
      '/api/profile/security',
      verifyRes.data.token,
      { twoFactorEnabled: true },
    );
    assert.equal(secRes.status, 200);
    assert.equal(secRes.data.user.twoFactorEnabled, true);

    // 6. Password login now stops at Step 2 (requiresOtp: true, login_2fa) — NO session token until OTP verified!
    const login2fa = await requestJson(baseUrl, 'POST', '/api/auth/login', undefined, {
      identifier: 'liza.cruz@tagoloan.ph',
      password: 'Password123!',
    });
    assert.equal(login2fa.status, 200);
    assert.equal(login2fa.data.requiresOtp, true);
    assert.equal(login2fa.data.purpose, 'login_2fa');
    assert.equal(login2fa.data.token, undefined);

    const complete2fa = await requestJson(
      baseUrl,
      'POST',
      '/api/auth/verify-challenge-otp',
      undefined,
      { challengeToken: login2fa.data.challengeToken, code: login2fa.data.devPreviewCode },
    );
    assert.equal(complete2fa.status, 200);
    assert.ok(complete2fa.data.token);

    // 7. Forgot password flow dispatches email OTP & updates password cleanly
    const resetReq = await requestJson(baseUrl, 'POST', '/api/auth/request-otp', undefined, {
      identifier: 'liza.cruz@tagoloan.ph',
      purpose: 'reset',
    });
    assert.equal(resetReq.status, 200);
    assert.equal(resetReq.data.sent, true);

    const resetDone = await requestJson(baseUrl, 'POST', '/api/auth/reset-password', undefined, {
      identifier: 'liza.cruz@tagoloan.ph',
      code: resetReq.data.devPreviewCode,
      newPassword: 'NewStrongPassword99!',
    });
    assert.equal(resetDone.status, 200);
    assert.equal(resetDone.data.success, true);
  } finally {
    hub.close();
    server.close();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

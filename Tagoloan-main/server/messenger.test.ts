import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import http from 'node:http';
import { createRiderApp } from '../server';
import { signToken } from './auth';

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

// Valid 1x1 PNG (> 32 bytes)
const TINY_PNG_DATA_URL =
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

test('Messenger full end-to-end text/photo workflow, strict no-call/video policy, privacy locks, and audited admin moderation', async () => {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'tagoloan-messenger-test-'));
  const dbPath = path.join(tmpDir, 'db.json');
  const { app, store, hub } = createRiderApp(dbPath);
  const server = http.createServer(app);
  hub.attach(server);

  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address() as { port: number };
  const baseUrl = `http://127.0.0.1:${addr.port}`;

  try {
    const state = store.getState();
    const passenger = state.users.find((u) => u.role === 'passenger')!;
    const riders = state.users.filter((u) => u.role === 'rider');
    const riderA = riders[0];
    const riderB = riders[1];
    let admin = state.users.find((u) => u.role === 'admin');
    if (!admin) {
      admin = {
        id: 'usr_test_admin',
        role: 'admin',
        fullName: 'Test Admin',
        email: 'admin@test.app',
        phone: '+639179990001',
        passwordHash: 'test',
        avatarUrl: '',
        status: 'active',
        verified: true,
        permissions: ['*'],
        createdAt: new Date().toISOString(),
      };
      state.users.push(admin);
    }

    // Ensure riderA is approved and online
    const riderAProfile = state.riders.find((r) => r.userId === riderA.id)!;
    riderAProfile.verificationStatus = 'approved';
    riderAProfile.isOnline = true;
    store.save();

    const passToken = signToken(passenger.id, 'passenger');
    const riderAToken = signToken(riderA.id, 'rider');
    const riderBToken = signToken(riderB.id, 'rider');
    const adminToken = signToken(admin.id, 'admin');

    // 1. Create a new Pa-Ride booking & have Rider A accept -> auto-creates conversation
    const locs = state.presetsLocations;
    const createBookingRes = await requestJson(baseUrl, 'POST', '/api/bookings', passToken, {
      categoryId: state.rideCategories[0].id,
      pickup: locs[0],
      destination: locs[1],
      paymentMethod: 'cash',
    });
    assert.equal(createBookingRes.status, 201);
    const bookingId = createBookingRes.data.id;

    // Before accept, opening context returns 409 RIDER_NOT_ASSIGNED_YET
    const preAccept = await requestJson(
      baseUrl,
      'POST',
      '/api/messenger/conversations/context',
      passToken,
      { contextType: 'ride', contextId: bookingId },
    );
    assert.equal(preAccept.status, 409);

    const acceptRes = await requestJson(
      baseUrl,
      'POST',
      `/api/rider/bookings/${bookingId}/accept`,
      riderAToken,
    );
    assert.equal(acceptRes.status, 200);

    // 2. Open ride conversation for passenger
    const convRes = await requestJson(
      baseUrl,
      'POST',
      '/api/messenger/conversations/context',
      passToken,
      { contextType: 'ride', contextId: bookingId },
    );
    assert.equal(convRes.status, 200);
    const convId = convRes.data.conversation.id;
    assert.equal(convRes.data.conversation.status, 'active');

    // 3. Unrelated Rider B CANNOT read or send messages in this conversation
    const forbiddenRead = await requestJson(
      baseUrl,
      'GET',
      `/api/messenger/conversations/${convId}/messages`,
      riderBToken,
    );
    assert.equal(forbiddenRead.status, 403);

    const forbiddenSend = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages`,
      riderBToken,
      { body: 'Sneaking in' },
    );
    assert.equal(forbiddenSend.status, 403);

    // 4. Voice calls, video calls, audio, and video attachments are strictly REJECTED
    const voiceCallRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages`,
      passToken,
      { messageType: 'voice_call', body: 'calling' },
    );
    assert.equal(voiceCallRes.status, 400);

    const videoUploadRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages`,
      passToken,
      { photoDataUrl: 'data:video/mp4;base64,AAAAIGZ0eXBpc29t' },
    );
    assert.equal(videoUploadRes.status, 400);

    // 5. Passenger sends text + emoji message, Rider receives unread count + notification
    const textMsgRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages`,
      passToken,
      { body: 'Hi! Waiting by the Municipal Hall gate 👋', clientTempId: 'tmp_1' },
    );
    assert.equal(textMsgRes.status, 201);
    const msgId = textMsgRes.data.message.id;
    assert.equal(textMsgRes.data.message.messageType, 'text');

    // Duplicate clientTempId is idempotent (reconnect safety)
    const retryRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages`,
      passToken,
      { body: 'Hi! Waiting by the Municipal Hall gate 👋', clientTempId: 'tmp_1' },
    );
    assert.equal(retryRes.status, 201);
    assert.equal(retryRes.data.message.id, msgId);

    // Rider checks inbox -> sees unread count = 1
    const riderInbox = await requestJson(
      baseUrl,
      'GET',
      '/api/messenger/conversations',
      riderAToken,
    );
    assert.equal(riderInbox.status, 200);
    const riderConv = riderInbox.data.conversations.find((c: any) => c.id === convId);
    assert.equal(riderConv.unreadCount, 1);

    // 6. Rider reacts with ❤️ and marks conversation read -> read receipt updates!
    const reactRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages/${msgId}/react`,
      riderAToken,
      { reactionKey: 'heart' },
    );
    assert.equal(reactRes.status, 200);
    assert.equal(reactRes.data.message.reactions.length, 1);
    assert.equal(reactRes.data.message.reactions[0].emoji, '❤️');

    const readRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/read`,
      riderAToken,
    );
    assert.equal(readRes.status, 200);
    assert.ok(readRes.data.readMessageIds.includes(msgId));

    // 7. Rider sends a private photo attachment -> participant gets 200, Rider B gets 403, no-token gets 401
    const photoRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/messages`,
      riderAToken,
      { body: 'I am right here by the crossing 🏍️', photoDataUrl: TINY_PNG_DATA_URL },
    );
    assert.equal(photoRes.status, 201);
    const attUrl: string = photoRes.data.message.attachment.url;
    assert.ok(attUrl.startsWith('/api/messenger/attachments/'));

    const unauthPhoto = await requestJson(baseUrl, 'GET', attUrl);
    assert.equal(unauthPhoto.status, 401);

    const forbiddenPhoto = await requestJson(baseUrl, 'GET', attUrl, riderBToken);
    assert.equal(forbiddenPhoto.status, 403);

    const allowedPhoto = await requestJson(baseUrl, 'GET', attUrl, passToken);
    assert.equal(allowedPhoto.status, 200);

    // 8. Admin CANNOT inspect an unreported private conversation (privacy protection!)
    const adminBlocked = await requestJson(
      baseUrl,
      'POST',
      `/api/admin/messenger/conversations/${convId}/inspect`,
      adminToken,
      { auditReason: 'Checking random chat' },
    );
    assert.equal(adminBlocked.status, 403);

    // 9. Passenger files a moderation report -> Admin CAN now inspect with explicit audit reason
    const reportRes = await requestJson(
      baseUrl,
      'POST',
      `/api/messenger/conversations/${convId}/report`,
      passToken,
      { messageId: msgId, reason: 'Dispute verification', details: 'Testing audited moderation flow' },
    );
    assert.equal(reportRes.status, 201);
    const reportId = reportRes.data.report.id;

    const adminInspected = await requestJson(
      baseUrl,
      'POST',
      `/api/admin/messenger/conversations/${convId}/inspect`,
      adminToken,
      { auditReason: 'Investigating filed dispute report #1' },
    );
    assert.equal(adminInspected.status, 200);
    assert.ok(adminInspected.data.messages.length >= 2);
    assert.ok(
      store.getState().auditLogs.some((l) => l.action === 'ADMIN_INSPECTED_REPORTED_CONVERSATION'),
    );

    const resolveRes = await requestJson(
      baseUrl,
      'PATCH',
      `/api/admin/messenger/reports/${reportId}`,
      adminToken,
      { status: 'resolved', resolutionNotes: 'Reviewed and verified.', actionOnReportedUser: 'none' },
    );
    assert.equal(resolveRes.status, 200);
    assert.equal(resolveRes.data.report.status, 'resolved');

    // 10. Mute & archive preferences work cleanly
    const prefRes = await requestJson(
      baseUrl,
      'PATCH',
      `/api/messenger/conversations/${convId}/preferences`,
      passToken,
      { muted: true, archived: true },
    );
    assert.equal(prefRes.status, 200);
    assert.equal(prefRes.data.conversation.muted, true);
    assert.equal(prefRes.data.conversation.archived, true);
  } finally {
    hub.close();
    server.close();
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});

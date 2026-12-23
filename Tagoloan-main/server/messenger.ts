import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import type {
  Booking,
  ChatConversation,
  ChatMessage,
  ChatMessageType,
  ConversationContextType,
  ConversationStatus,
  MessageAttachment,
  MessageReport,
  MessengerConfig,
  PasugoRequest,
  ReactionKey,
} from '../src/shared/types';
import type { RealtimeHub } from './realtime';
import type { RiderStore } from './store';

export class MessengerError extends Error {
  constructor(
    message: string,
    public statusCode = 400,
    public code?: string,
  ) {
    super(message);
  }
}

export const REACTION_EMOJI_MAP: Record<ReactionKey, string> = {
  like: '👍',
  heart: '❤️',
  laugh: '😂',
  surprised: '😮',
  sad: '😢',
  angry: '😡',
};

const ALLOWED_IMAGE_MIME: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/jpg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

export class MessengerEngine {
  // In-memory sliding-window rate limiter & anti-spam tracker per userId
  private sendTimestamps = new Map<string, number[]>();
  private lastBodyByUser = new Map<string, { body: string; at: number }>();

  constructor(
    private store: RiderStore,
    private hub: RealtimeHub,
  ) {}

  private getPrivateUploadsDir(): string {
    const dir = path.resolve(process.cwd(), 'private_uploads', 'messenger');
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
    return dir;
  }

  private assertNotCallOrForbiddenMedia(body: Record<string, unknown>) {
    const rawType = String(body.messageType ?? body.type ?? '').toLowerCase();
    if (
      rawType.includes('video') ||
      rawType.includes('audio') ||
      rawType.includes('voice') ||
      rawType.includes('call')
    ) {
      throw new MessengerError(
        'Voice calls, video calls, audio messages, and video attachments are strictly disabled. Use text, emojis, or photos only.',
        400,
        'MEDIA_TYPE_FORBIDDEN',
      );
    }
    const rawMime = String(body.mimeType ?? '').toLowerCase();
    if (rawMime.startsWith('video/') || rawMime.startsWith('audio/')) {
      throw new MessengerError(
        'Video and audio attachments are not allowed in Tagoloan Ride Messenger. Only JPEG, PNG, and WEBP photos are permitted.',
        400,
        'UNSUPPORTED_MEDIA_TYPE',
      );
    }
  }

  private assertRateLimit(userId: string, bodyText: string) {
    const cfg = this.store.getState().messengerConfig;
    const now = Date.now();
    const windowMs = 60 * 1000;
    const history = (this.sendTimestamps.get(userId) ?? []).filter(
      (t) => now - t < windowMs,
    );
    if (history.length >= cfg.rateLimitPerMinute) {
      throw new MessengerError(
        `Slow down! You reached the limit of ${cfg.rateLimitPerMinute} messages per minute.`,
        429,
        'MESSENGER_RATE_LIMITED',
      );
    }
    const trimmed = bodyText.trim();
    if (trimmed.length > 0) {
      const prev = this.lastBodyByUser.get(userId);
      if (prev && prev.body === trimmed && now - prev.at < 1500) {
        throw new MessengerError(
          'Duplicate spam message detected. Please wait a moment before sending again.',
          429,
          'DUPLICATE_SPAM_BLOCKED',
        );
      }
      this.lastBodyByUser.set(userId, { body: trimmed, at: now });
    }
    history.push(now);
    this.sendTimestamps.set(userId, history);
  }

  private requireParticipant(
    conversationId: string,
    userId: string,
  ): { conversation: ChatConversation; participantIndex: number } {
    const conv = this.store
      .getState()
      .conversations.find((c) => c.id === conversationId);
    if (!conv) {
      throw new MessengerError('Conversation not found.', 404, 'CONVERSATION_NOT_FOUND');
    }
    const idx = conv.participants.findIndex((p) => p.userId === userId);
    if (idx < 0) {
      throw new MessengerError(
        'Forbidden: only the passenger and rider linked to this transaction can access this conversation.',
        403,
        'CONVERSATION_FORBIDDEN',
      );
    }
    return { conversation: conv, participantIndex: idx };
  }

  enrichConversationForUser(conv: ChatConversation, viewerId: string) {
    const state = this.store.getState();
    const myParticipant = conv.participants.find((p) => p.userId === viewerId);
    const otherId =
      conv.passengerId === viewerId ? conv.riderId : conv.passengerId;
    const otherUser = this.store.findUserById(otherId);
    const otherRider = state.riders.find((r) => r.userId === otherId);

    const passengerUser = this.store.findUserById(conv.passengerId);
    const riderUser = this.store.findUserById(conv.riderId);

    let contextSummary = conv.subtitle;
    let contextStatus: string = conv.status;
    if (conv.contextType === 'ride') {
      const b = state.bookings.find((x) => x.id === conv.contextId);
      if (b) {
        contextStatus = b.status;
        contextSummary = `${b.pickup.name} → ${b.destination.name} · ₱${b.finalFare.toFixed(2)}`;
      }
    } else if (conv.contextType === 'service_request') {
      const reqId = conv.contextId.split(':')[0];
      const sr = state.serviceRequests.find((x) => x.id === reqId);
      if (sr) {
        contextStatus = sr.status;
        contextSummary = `${sr.serviceType.toUpperCase()} · ${sr.pickupBarangay} → ${sr.destinationBarangay}${sr.status === 'booked' ? ' · BOOKED' : ''}`;
      }
    } else {
      const psg = state.pasugoRequests.find((x) => x.id === conv.contextId);
      if (psg) {
        contextStatus = psg.status;
        contextSummary = `${psg.storeName} → ${psg.deliveryLocation.name} (${psg.items.length} items)`;
      }
    }

    const maskCustomerForRider = Boolean(
      conv.anonymousMasked && viewerId === conv.riderId && otherId === conv.passengerId,
    );

    return {
      ...conv,
      unreadCount: myParticipant?.unreadCount ?? 0,
      muted: myParticipant?.muted ?? false,
      archived: myParticipant?.archived ?? false,
      notificationsEnabled: myParticipant?.notificationsEnabled ?? true,
      contextStatus,
      contextSummary,
      counterpart: otherUser
        ? {
            id: maskCustomerForRider ? 'anonymous' : otherUser.id,
            fullName: maskCustomerForRider ? 'Anonymous Customer' : otherUser.fullName,
            role: otherUser.role,
            avatarUrl: maskCustomerForRider ? '' : otherUser.avatarUrl,
            isOnline: otherRider ? otherRider.isOnline : true,
            rating: otherRider?.rating ?? 5.0,
          }
        : null,
      passengerName: maskCustomerForRider
        ? 'Anonymous Customer'
        : (passengerUser?.fullName ?? conv.passengerId),
      riderName: riderUser?.fullName ?? conv.riderId,
    };
  }

  /**
   * Automatically activates a conversation when a rider accepts a Pa-Ride booking.
   */
  ensureConversationForBooking(booking: Booking) {
    if (!booking.riderId) return null;
    const state = this.store.getState();
    const existing = state.conversations.find(
      (c) => c.contextType === 'ride' && c.contextId === booking.id,
    );
    if (existing) {
      if (existing.status !== 'active' && booking.status !== 'cancelled' && booking.status !== 'completed') {
        existing.status = 'active';
        existing.updatedAt = new Date().toISOString();
        this.store.save();
      }
      return existing;
    }

    const now = new Date().toISOString();
    const conv: ChatConversation = {
      id: this.store.createId('conv'),
      contextType: 'ride',
      contextId: booking.id,
      passengerId: booking.passengerId,
      riderId: booking.riderId,
      title: `Pa-Ride · ${booking.pickup.name} → ${booking.destination.name}`,
      subtitle: `Booking ${booking.id}`,
      status: 'active',
      participants: [
        {
          userId: booking.passengerId,
          role: 'passenger',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: null,
          joinedAt: now,
        },
        {
          userId: booking.riderId,
          role: 'rider',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: null,
          joinedAt: now,
        },
      ],
      lastMessagePreview: 'Ride accepted! Chat with your rider using text, emojis, or photos.',
      lastMessageAt: now,
      statusHistory: [
        {
          status: 'active',
          note: 'Conversation opened after rider accepted booking.',
          actorId: booking.riderId,
          timestamp: now,
        },
      ],
      createdAt: now,
      updatedAt: now,
    };

    const sysMsg: ChatMessage = {
      id: this.store.createId('msg'),
      conversationId: conv.id,
      senderId: 'system',
      senderName: 'Tagoloan Ride',
      senderRole: 'system',
      messageType: 'system',
      body: `Ride confirmed (${booking.pickup.name} → ${booking.destination.name}). Use text, emojis, or pickup landmark photos to coordinate safely.`,
      attachment: null,
      reactions: [],
      deliveryStatus: 'delivered',
      deliveredAt: now,
      readAt: null,
      createdAt: now,
    };

    state.conversations.unshift(conv);
    state.chatMessages.push(sysMsg);
    this.store.save();

    this.hub.sendToUser(
      booking.passengerId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, booking.passengerId),
    );
    this.hub.sendToUser(
      booking.riderId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, booking.riderId),
    );
    return conv;
  }

  /**
   * Opens or updates a private conversation for a Tagoloan Rush customer-choice
   * service request & rider response, enforcing anonymous customer masking until confirmed.
   */
  ensureConversationForServiceRequest(input: {
    requestId: string;
    responseId: string;
    customerId: string;
    riderId: string;
    title: string;
    subtitle: string;
    anonymousMasked: boolean;
  }): ChatConversation {
    const state = this.store.getState();
    const contextId = `${input.requestId}:${input.responseId}`;
    const existing = state.conversations.find(
      (c) => c.contextType === 'service_request' && c.contextId === contextId,
    );
    const now = new Date().toISOString();
    if (existing) {
      existing.title = input.title;
      existing.subtitle = input.subtitle;
      existing.anonymousMasked = input.anonymousMasked;
      existing.status = 'active';
      existing.updatedAt = now;
      this.store.save();
      return existing;
    }

    const conv: ChatConversation = {
      id: this.store.createId('conv'),
      contextType: 'service_request',
      contextId,
      passengerId: input.customerId,
      riderId: input.riderId,
      title: input.title,
      subtitle: input.subtitle,
      status: 'active',
      anonymousMasked: input.anonymousMasked,
      participants: [
        {
          userId: input.customerId,
          role: 'passenger',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: null,
          joinedAt: now,
        },
        {
          userId: input.riderId,
          role: 'rider',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: null,
          joinedAt: now,
        },
      ],
      lastMessagePreview: 'Private Tagoloan Rush chat opened. Coordinate details and confirm BOOKED.',
      lastMessageAt: now,
      statusHistory: [
        {
          status: 'active',
          note: 'Private conversation initiated for Tagoloan Rush service request.',
          actorId: input.customerId,
          timestamp: now,
        },
      ],
      createdAt: now,
      updatedAt: now,
    };

    const sysMsg: ChatMessage = {
      id: this.store.createId('msg'),
      conversationId: conv.id,
      senderId: 'system',
      senderName: 'Tagoloan Rush',
      senderRole: 'system',
      messageType: 'system',
      body: input.anonymousMasked
        ? 'Private chat started for an Anonymous Request. Customer details stay private until BOOKED confirmation.'
        : 'Private chat started for your Tagoloan Rush request. Coordinate details safely with text, emojis, or photos.',
      attachment: null,
      reactions: [],
      deliveryStatus: 'delivered',
      deliveredAt: now,
      readAt: null,
      createdAt: now,
    };

    state.conversations.unshift(conv);
    state.chatMessages.push(sysMsg);
    this.store.save();

    this.hub.sendToUser(
      input.customerId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, input.customerId),
    );
    this.hub.sendToUser(
      input.riderId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, input.riderId),
    );
    return conv;
  }

  postSystemMessage(conversationId: string, body: string): ChatMessage | null {
    const state = this.store.getState();
    const conv = state.conversations.find((c) => c.id === conversationId);
    if (!conv) return null;
    const now = new Date().toISOString();
    const msg: ChatMessage = {
      id: this.store.createId('msg'),
      conversationId,
      senderId: 'system',
      senderName: 'Tagoloan Rush',
      senderRole: 'system',
      messageType: 'system',
      body,
      attachment: null,
      reactions: [],
      deliveryStatus: 'delivered',
      deliveredAt: now,
      readAt: null,
      createdAt: now,
    };
    state.chatMessages.push(msg);
    conv.lastMessagePreview = body;
    conv.lastMessageAt = now;
    conv.updatedAt = now;
    this.store.save();
    for (const p of conv.participants) {
      this.hub.sendToUser(p.userId, 'messenger:message', {
        message: msg,
        conversation: this.enrichConversationForUser(conv, p.userId),
      });
    }
    return msg;
  }

  /**
   * Automatically activates a conversation when a rider accepts a Pa-Sugo Buy & Deliver request.
   */
  ensureConversationForPasugo(req: PasugoRequest) {
    if (!req.riderId) return null;
    const state = this.store.getState();
    const existing = state.conversations.find(
      (c) => c.contextType === 'pasugo' && c.contextId === req.id,
    );
    if (existing) return existing;

    const now = new Date().toISOString();
    const conv: ChatConversation = {
      id: this.store.createId('conv'),
      contextType: 'pasugo',
      contextId: req.id,
      passengerId: req.customerId,
      riderId: req.riderId,
      title: `Pa-Sugo · ${req.storeName}`,
      subtitle: `${req.items.length} item(s) → ${req.deliveryLocation.name}`,
      status: 'active',
      participants: [
        {
          userId: req.customerId,
          role: 'passenger',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: null,
          joinedAt: now,
        },
        {
          userId: req.riderId,
          role: 'rider',
          muted: false,
          archived: false,
          notificationsEnabled: true,
          unreadCount: 0,
          lastReadAt: null,
          joinedAt: now,
        },
      ],
      lastMessagePreview: `Pa-Sugo accepted for ${req.storeName}. Share item photos or delivery notes here.`,
      lastMessageAt: now,
      statusHistory: [
        {
          status: 'active',
          note: 'Conversation opened after rider accepted Pa-Sugo request.',
          actorId: req.riderId,
          timestamp: now,
        },
      ],
      createdAt: now,
      updatedAt: now,
    };

    const sysMsg: ChatMessage = {
      id: this.store.createId('msg'),
      conversationId: conv.id,
      senderId: 'system',
      senderName: 'Tagoloan Ride',
      senderRole: 'system',
      messageType: 'system',
      body: `Pa-Sugo errand started for ${req.storeName}. Riders can send photos of available or substitute items and customers can confirm delivery details here.`,
      attachment: null,
      reactions: [],
      deliveryStatus: 'delivered',
      deliveredAt: now,
      readAt: null,
      createdAt: now,
    };

    state.conversations.unshift(conv);
    state.chatMessages.push(sysMsg);
    this.store.save();

    this.hub.sendToUser(
      req.customerId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, req.customerId),
    );
    this.hub.sendToUser(
      req.riderId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, req.riderId),
    );
    return conv;
  }

  /**
   * Updates conversation status on ride/Pa-Sugo completion or cancellation while preserving full history.
   */
  updateContextStatus(
    contextType: ConversationContextType,
    contextId: string,
    nextStatus: ConversationStatus,
    note: string,
    actorId?: string,
  ) {
    const state = this.store.getState();
    const conv = state.conversations.find(
      (c) => c.contextType === contextType && c.contextId === contextId,
    );
    if (!conv) return null;

    const now = new Date().toISOString();
    conv.status = nextStatus;
    conv.updatedAt = now;
    conv.statusHistory.push({ status: nextStatus, note, actorId, timestamp: now });

    const sysMsg: ChatMessage = {
      id: this.store.createId('msg'),
      conversationId: conv.id,
      senderId: 'system',
      senderName: 'Tagoloan Ride',
      senderRole: 'system',
      messageType: 'system',
      body: note,
      attachment: null,
      reactions: [],
      deliveryStatus: 'delivered',
      deliveredAt: now,
      readAt: null,
      createdAt: now,
    };
    state.chatMessages.push(sysMsg);
    conv.lastMessagePreview = note;
    conv.lastMessageAt = now;
    this.store.save();

    this.hub.sendToUser(conv.passengerId, 'messenger:message', {
      conversationId: conv.id,
      message: sysMsg,
    });
    this.hub.sendToUser(conv.riderId, 'messenger:message', {
      conversationId: conv.id,
      message: sysMsg,
    });
    this.hub.sendToUser(
      conv.passengerId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, conv.passengerId),
    );
    this.hub.sendToUser(
      conv.riderId,
      'messenger:conversation_updated',
      this.enrichConversationForUser(conv, conv.riderId),
    );
    return conv;
  }

  listConversations(
    userId: string,
    opts?: { search?: string; includeArchived?: boolean },
  ) {
    const state = this.store.getState();
    // Auto-ensure conversations exist for any assigned/completed bookings or Pa-Sugo requests
    for (const b of state.bookings) {
      if (b.riderId && (b.passengerId === userId || b.riderId === userId)) {
        this.ensureConversationForBooking(b);
      }
    }
    for (const p of state.pasugoRequests) {
      if (p.riderId && (p.customerId === userId || p.riderId === userId)) {
        this.ensureConversationForPasugo(p);
      }
    }

    const q = (opts?.search ?? '').trim().toLowerCase();
    const list = state.conversations
      .filter((c) => c.participants.some((p) => p.userId === userId))
      .map((c) => this.enrichConversationForUser(c, userId))
      .filter((c) => (opts?.includeArchived ? true : !c.archived))
      .filter((c) => {
        if (!q) return true;
        const hay = `${c.title} ${c.subtitle} ${c.lastMessagePreview} ${c.counterpart?.fullName ?? ''} ${c.contextId}`.toLowerCase();
        return hay.includes(q);
      })
      .sort((a, b) =>
        (b.lastMessageAt ?? b.updatedAt).localeCompare(
          a.lastMessageAt ?? a.updatedAt,
        ),
      );

    const totalUnread = list.reduce((sum, c) => sum + c.unreadCount, 0);
    return {
      conversations: list,
      totalUnread,
      config: state.messengerConfig,
    };
  }

  openOrGetByContext(
    userId: string,
    contextType: ConversationContextType,
    contextId: string,
  ) {
    const state = this.store.getState();
    if (contextType === 'ride') {
      const booking = state.bookings.find((b) => b.id === contextId);
      if (!booking) {
        throw new MessengerError('Ride booking not found.', 404);
      }
      if (booking.passengerId !== userId && booking.riderId !== userId) {
        throw new MessengerError(
          'Forbidden: you are not a participant of this booking.',
          403,
        );
      }
      if (!booking.riderId) {
        throw new MessengerError(
          'Messaging unlocks automatically once a rider accepts your ride.',
          409,
          'RIDER_NOT_ASSIGNED_YET',
        );
      }
      const conv = this.ensureConversationForBooking(booking)!;
      return this.enrichConversationForUser(conv, userId);
    } else {
      const req = state.pasugoRequests.find((p) => p.id === contextId);
      if (!req) {
        throw new MessengerError('Pa-Sugo request not found.', 404);
      }
      if (req.customerId !== userId && req.riderId !== userId) {
        throw new MessengerError(
          'Forbidden: you are not a participant of this Pa-Sugo order.',
          403,
        );
      }
      if (!req.riderId) {
        throw new MessengerError(
          'Messaging unlocks automatically once a rider accepts your Pa-Sugo order.',
          409,
          'RIDER_NOT_ASSIGNED_YET',
        );
      }
      const conv = this.ensureConversationForPasugo(req)!;
      return this.enrichConversationForUser(conv, userId);
    }
  }

  getMessages(
    conversationId: string,
    userId: string,
    opts?: { limit?: number; beforeId?: string },
  ) {
    const { conversation } = this.requireParticipant(conversationId, userId);
    const state = this.store.getState();
    const now = new Date().toISOString();

    let all = state.chatMessages.filter(
      (m) => m.conversationId === conversationId,
    );

    // Mark incoming 'sent' messages as 'delivered' when recipient fetches history
    let mutated = false;
    for (const m of all) {
      if (m.senderId !== userId && m.senderId !== 'system' && m.deliveryStatus === 'sent') {
        m.deliveryStatus = 'delivered';
        m.deliveredAt = now;
        mutated = true;
      }
    }
    if (mutated) this.store.save();

    if (opts?.beforeId) {
      const idx = all.findIndex((m) => m.id === opts.beforeId);
      if (idx > 0) all = all.slice(0, idx);
    }
    const limit = Math.min(200, Math.max(10, Number(opts?.limit ?? 80)));
    const hasMore = all.length > limit;
    const page = hasMore ? all.slice(all.length - limit) : all;

    return {
      conversation: this.enrichConversationForUser(conversation, userId),
      messages: page,
      hasMore,
    };
  }

  uploadPrivatePhoto(
    conversationId: string,
    userId: string,
    dataUrl: string,
  ): MessageAttachment {
    this.requireParticipant(conversationId, userId);
    const cfg = this.store.getState().messengerConfig;
    if (!cfg.photoSharingEnabled) {
      throw new MessengerError(
        'Photo sharing is currently disabled by platform administrators.',
        403,
        'PHOTO_SHARING_DISABLED',
      );
    }

    const match = /^data:([a-zA-Z0-9/+.-]+);base64,(.+)$/.exec(dataUrl.trim());
    if (!match) {
      throw new MessengerError(
        'Invalid photo payload. Expected a base64 image data URL.',
        400,
      );
    }
    const rawMime = match[1].toLowerCase();
    if (rawMime.startsWith('video/') || rawMime.startsWith('audio/')) {
      throw new MessengerError(
        'Video and audio uploads are strictly prohibited. Only photos (JPEG, PNG, WEBP) are allowed.',
        400,
        'UNSUPPORTED_MEDIA_TYPE',
      );
    }
    const normalizedMime = rawMime === 'image/jpg' ? 'image/jpeg' : rawMime;
    const ext = ALLOWED_IMAGE_MIME[normalizedMime];
    if (!ext || !cfg.allowedMimeTypes.includes(normalizedMime)) {
      throw new MessengerError(
        `Unsupported image format (${rawMime}). Allowed: ${cfg.allowedMimeTypes.join(', ')}.`,
        400,
        'UNSUPPORTED_IMAGE_FORMAT',
      );
    }

    const buffer = Buffer.from(match[2], 'base64');
    const maxBytes = Math.round(cfg.maxPhotoSizeMb * 1024 * 1024);
    if (buffer.length < 32) {
      throw new MessengerError('Uploaded photo is empty or corrupted.', 400);
    }
    if (buffer.length > maxBytes) {
      throw new MessengerError(
        `Photo exceeds maximum allowed size of ${cfg.maxPhotoSizeMb} MB.`,
        413,
        'PHOTO_TOO_LARGE',
      );
    }

    const attachmentId = this.store.createId('att');
    const fileName = `${attachmentId}.${ext}`;
    fs.writeFileSync(path.join(this.getPrivateUploadsDir(), fileName), buffer);

    return {
      id: attachmentId,
      conversationId,
      fileName,
      mimeType: normalizedMime as MessageAttachment['mimeType'],
      sizeBytes: buffer.length,
      url: `/api/messenger/attachments/${attachmentId}`,
      createdAt: new Date().toISOString(),
    };
  }

  getAuthorizedAttachmentFile(
    attachmentId: string,
    requesterId: string,
    requesterRole: 'passenger' | 'rider' | 'admin',
  ): { fullPath: string; mimeType: string } {
    const state = this.store.getState();
    const msg = state.chatMessages.find((m) => m.attachment?.id === attachmentId);
    if (!msg || !msg.attachment) {
      throw new MessengerError('Attachment not found.', 404);
    }
    const conv = state.conversations.find((c) => c.id === msg.conversationId);
    if (!conv) {
      throw new MessengerError('Conversation not found.', 404);
    }

    const isParticipant = conv.participants.some((p) => p.userId === requesterId);
    const isAdminOnReported =
      requesterRole === 'admin' &&
      state.messageReports.some((r) => r.conversationId === conv.id);

    if (!isParticipant && !isAdminOnReported) {
      throw new MessengerError(
        'Forbidden: you do not have permission to view this private conversation photo.',
        403,
        'ATTACHMENT_FORBIDDEN',
      );
    }

    const fullPath = path.join(this.getPrivateUploadsDir(), msg.attachment.fileName);
    if (!fs.existsSync(fullPath)) {
      throw new MessengerError('Photo file no longer exists on server.', 404);
    }
    return { fullPath, mimeType: msg.attachment.mimeType };
  }

  sendMessage(
    conversationId: string,
    userId: string,
    input: {
      body?: string;
      messageType?: string;
      photoDataUrl?: string;
      clientTempId?: string;
    },
  ) {
    this.assertNotCallOrForbiddenMedia(input as Record<string, unknown>);
    const { conversation } = this.requireParticipant(conversationId, userId);

    const sender = this.store.findUserById(userId);
    if (!sender || (sender.role !== 'passenger' && sender.role !== 'rider')) {
      throw new MessengerError('Only authenticated passengers and riders can send messages.', 403);
    }

    const bodyText = typeof input.body === 'string' ? input.body.trim() : '';
    const hasPhoto = typeof input.photoDataUrl === 'string' && input.photoDataUrl.trim().length > 0;
    if (!bodyText && !hasPhoto) {
      throw new MessengerError('Message cannot be empty. Enter text, an emoji, or attach a photo.', 400);
    }
    if (bodyText.length > 2000) {
      throw new MessengerError('Message text cannot exceed 2,000 characters.', 400);
    }

    // Idempotency guard for reconnect retries (must run BEFORE duplicate-spam rate check!)
    const state = this.store.getState();
    if (input.clientTempId) {
      const existing = state.chatMessages.find(
        (m) =>
          m.conversationId === conversationId &&
          m.senderId === userId &&
          m.clientTempId === input.clientTempId,
      );
      if (existing) {
        return {
          message: existing,
          conversation: this.enrichConversationForUser(conversation, userId),
        };
      }
    }

    this.assertRateLimit(userId, bodyText);

    let attachment: MessageAttachment | null = null;
    if (hasPhoto) {
      attachment = this.uploadPrivatePhoto(
        conversationId,
        userId,
        input.photoDataUrl!,
      );
    }

    const emojiOnly =
      !hasPhoto &&
      bodyText.length > 0 &&
      bodyText.length <= 12 &&
      /^[\p{Extended_Pictographic}\u200D\uFE0F\s]+$/u.test(bodyText);

    const messageType: ChatMessageType = hasPhoto
      ? 'photo'
      : emojiOnly
        ? 'emoji'
        : 'text';

    const now = new Date().toISOString();
    const recipient = conversation.participants.find((p) => p.userId !== userId);
    const msg: ChatMessage = {
      id: this.store.createId('msg'),
      conversationId,
      senderId: userId,
      senderName: sender.fullName,
      senderRole: sender.role,
      messageType,
      body: bodyText,
      clientTempId: input.clientTempId,
      attachment,
      reactions: [],
      deliveryStatus: 'delivered',
      deliveredAt: now,
      readAt: null,
      createdAt: now,
    };

    state.chatMessages.push(msg);

    const preview = hasPhoto
      ? bodyText
        ? `📷 ${bodyText.slice(0, 80)}`
        : '📷 Sent a photo'
      : bodyText.slice(0, 100);
    conversation.lastMessagePreview = preview;
    conversation.lastMessageAt = now;
    conversation.updatedAt = now;

    if (recipient) {
      recipient.unreadCount += 1;
      // Unarchive for recipient when a new live message arrives
      recipient.archived = false;

      // Send deduplicated notification if not muted & notifications enabled
      if (!recipient.muted && recipient.notificationsEnabled) {
        const dedupKey = `chat_msg:${msg.id}`;
        if (!state.notificationDedupKeys.includes(dedupKey)) {
          state.notificationDedupKeys.push(dedupKey);
          const title =
            sender.role === 'rider'
              ? hasPhoto
                ? 'Your rider sent you a photo.'
                : 'You have a new message from your rider.'
              : hasPhoto
                ? 'Your passenger sent you a photo.'
                : 'Your passenger sent you a message.';
          this.store.addNotification({
            userId: recipient.userId,
            title,
            message: `${sender.fullName}: ${preview}`,
            kind: 'booking',
            relatedBookingId:
              conversation.contextType === 'ride'
                ? conversation.contextId
                : undefined,
          });
        }
      }
    }

    this.store.save();

    // Real-time WebSocket push to both participants
    const senderConv = this.enrichConversationForUser(conversation, userId);
    this.hub.sendToUser(userId, 'messenger:message', {
      conversationId,
      message: msg,
      conversation: senderConv,
    });
    if (recipient) {
      const recipConv = this.enrichConversationForUser(
        conversation,
        recipient.userId,
      );
      this.hub.sendToUser(recipient.userId, 'messenger:message', {
        conversationId,
        message: msg,
        conversation: recipConv,
      });
    }

    return { message: msg, conversation: senderConv };
  }

  markConversationRead(conversationId: string, userId: string) {
    const { conversation, participantIndex } = this.requireParticipant(
      conversationId,
      userId,
    );
    const state = this.store.getState();
    const now = new Date().toISOString();

    conversation.participants[participantIndex].unreadCount = 0;
    conversation.participants[participantIndex].lastReadAt = now;

    const readMessageIds: string[] = [];
    for (const m of state.chatMessages) {
      if (
        m.conversationId === conversationId &&
        m.senderId !== userId &&
        m.senderId !== 'system' &&
        m.deliveryStatus !== 'read'
      ) {
        m.deliveryStatus = 'read';
        m.deliveredAt ??= now;
        m.readAt = now;
        readMessageIds.push(m.id);
      }
    }

    this.store.save();

    const other = conversation.participants.find((p) => p.userId !== userId);
    if (other && readMessageIds.length > 0) {
      this.hub.sendToUser(other.userId, 'messenger:read', {
        conversationId,
        readerId: userId,
        readMessageIds,
        readAt: now,
      });
    }

    return {
      conversation: this.enrichConversationForUser(conversation, userId),
      readMessageIds,
    };
  }

  toggleReaction(
    conversationId: string,
    messageId: string,
    userId: string,
    reactionKey: ReactionKey,
  ) {
    const { conversation } = this.requireParticipant(conversationId, userId);
    const emoji = REACTION_EMOJI_MAP[reactionKey];
    if (!emoji) {
      throw new MessengerError(
        `Invalid reaction. Allowed: ${Object.keys(REACTION_EMOJI_MAP).join(', ')}.`,
        400,
      );
    }

    const msg = this.store
      .getState()
      .chatMessages.find(
        (m) => m.id === messageId && m.conversationId === conversationId,
      );
    if (!msg) {
      throw new MessengerError('Message not found.', 404);
    }
    const user = this.store.findUserById(userId);
    const existingIdx = msg.reactions.findIndex((r) => r.userId === userId);
    if (existingIdx >= 0 && msg.reactions[existingIdx].reactionKey === reactionKey) {
      // Toggle off same reaction
      msg.reactions.splice(existingIdx, 1);
    } else if (existingIdx >= 0) {
      msg.reactions[existingIdx] = {
        userId,
        userName: user?.fullName ?? userId,
        reactionKey,
        emoji,
        createdAt: new Date().toISOString(),
      };
    } else {
      msg.reactions.push({
        userId,
        userName: user?.fullName ?? userId,
        reactionKey,
        emoji,
        createdAt: new Date().toISOString(),
      });
    }

    this.store.save();

    for (const p of conversation.participants) {
      this.hub.sendToUser(p.userId, 'messenger:reaction', {
        conversationId,
        messageId,
        reactions: msg.reactions,
      });
    }
    return msg;
  }

  updatePreferences(
    conversationId: string,
    userId: string,
    prefs: { muted?: boolean; archived?: boolean; notificationsEnabled?: boolean },
  ) {
    const { conversation, participantIndex } = this.requireParticipant(
      conversationId,
      userId,
    );
    const p = conversation.participants[participantIndex];
    if (typeof prefs.muted === 'boolean') p.muted = prefs.muted;
    if (typeof prefs.archived === 'boolean') p.archived = prefs.archived;
    if (typeof prefs.notificationsEnabled === 'boolean') {
      p.notificationsEnabled = prefs.notificationsEnabled;
    }
    this.store.save();
    return this.enrichConversationForUser(conversation, userId);
  }

  reportConversation(
    conversationId: string,
    reporterId: string,
    input: { messageId?: string; reason: string; details?: string },
  ): MessageReport {
    const { conversation } = this.requireParticipant(conversationId, reporterId);
    const reason = input.reason?.trim();
    if (!reason) {
      throw new MessengerError('Report reason is required.', 400);
    }
    const other = conversation.participants.find((p) => p.userId !== reporterId);
    const now = new Date().toISOString();
    const report: MessageReport = {
      id: this.store.createId('mrpt'),
      conversationId,
      messageId: input.messageId ?? null,
      reporterId,
      reportedUserId: other?.userId ?? '',
      reason,
      details: input.details?.trim() ?? '',
      status: 'open',
      createdAt: now,
      updatedAt: now,
    };

    const state = this.store.getState();
    state.messageReports.unshift(report);
    conversation.status = 'reported';
    conversation.statusHistory.push({
      status: 'reported',
      note: `Reported for moderation: ${reason}`,
      actorId: reporterId,
      timestamp: now,
    });

    const reporter = this.store.findUserById(reporterId);
    this.store.addAuditLog({
      actorId: reporterId,
      actorName: reporter?.fullName ?? reporterId,
      actorRole: reporter?.role ?? 'passenger',
      action: 'MESSENGER_REPORT_FILED',
      targetType: 'conversation',
      targetId: conversationId,
      details: `Reported user ${report.reportedUserId} (${reason})`,
    });
    this.store.save();

    this.hub.sendToRole('admin', 'messenger:report_created', report);
    return report;
  }

  // ==================== AUDITED ADMIN MODERATION ====================

  adminOverview() {
    const state = this.store.getState();
    const totalConversations = state.conversations.length;
    const activeConversations = state.conversations.filter(
      (c) => c.status === 'active',
    ).length;
    const totalMessages = state.chatMessages.filter(
      (m) => m.senderRole !== 'system',
    ).length;
    const photoMessages = state.chatMessages.filter(
      (m) => m.messageType === 'photo',
    ).length;
    const openReports = state.messageReports.filter(
      (r) => r.status === 'open' || r.status === 'investigating',
    ).length;
    const resolvedReports = state.messageReports.filter(
      (r) => r.status === 'resolved' || r.status === 'dismissed',
    ).length;

    const reports = state.messageReports.map((r) => {
      const reporter = this.store.findUserById(r.reporterId);
      const reported = this.store.findUserById(r.reportedUserId);
      const conv = state.conversations.find((c) => c.id === r.conversationId);
      return {
        ...r,
        reporterName: reporter?.fullName ?? r.reporterId,
        reportedUserName: reported?.fullName ?? r.reportedUserId,
        reportedUserStatus: reported?.status ?? 'active',
        conversationTitle: conv?.title ?? r.conversationId,
        contextType: conv?.contextType ?? 'ride',
        contextId: conv?.contextId ?? '',
      };
    });

    return {
      stats: {
        totalConversations,
        activeConversations,
        totalMessages,
        photoMessages,
        openReports,
        resolvedReports,
      },
      config: state.messengerConfig,
      reports,
    };
  }

  /**
   * Privacy-preserving audited inspection: Admins can ONLY read conversation messages
   * when an active/filed report exists for that conversation AND an explicit audit reason is logged.
   */
  adminInspectReportedConversation(
    adminId: string,
    conversationId: string,
    auditReason: string,
  ) {
    const cleanReason = auditReason.trim();
    if (cleanReason.length < 6) {
      throw new MessengerError(
        'An explicit moderation/dispute audit reason (min 6 characters) is required to view reported messages.',
        400,
        'AUDIT_REASON_REQUIRED',
      );
    }
    const state = this.store.getState();
    const hasReport = state.messageReports.some(
      (r) => r.conversationId === conversationId,
    );
    if (!hasReport) {
      throw new MessengerError(
        'Privacy lock: Admins cannot read private conversations that have not been reported for dispute/moderation.',
        403,
        'UNREPORTED_CONVERSATION_PROTECTED',
      );
    }
    const conv = state.conversations.find((c) => c.id === conversationId);
    if (!conv) {
      throw new MessengerError('Conversation not found.', 404);
    }

    const adminUser = this.store.findUserById(adminId);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: adminUser?.fullName ?? adminId,
      actorRole: 'admin',
      action: 'ADMIN_INSPECTED_REPORTED_CONVERSATION',
      targetType: 'conversation',
      targetId: conversationId,
      details: `Authorized moderation review. Reason: ${cleanReason}`,
    });
    this.store.save();

    const messages = state.chatMessages.filter(
      (m) => m.conversationId === conversationId,
    );
    return {
      conversation: conv,
      messages,
      auditedAt: new Date().toISOString(),
    };
  }

  adminResolveReport(
    adminId: string,
    reportId: string,
    input: {
      status: 'investigating' | 'resolved' | 'dismissed';
      resolutionNotes?: string;
      actionOnReportedUser?: 'none' | 'warn' | 'suspend';
    },
  ) {
    const state = this.store.getState();
    const report = state.messageReports.find((r) => r.id === reportId);
    if (!report) {
      throw new MessengerError('Message report not found.', 404);
    }

    const now = new Date().toISOString();
    report.status = input.status;
    report.resolutionNotes = input.resolutionNotes?.trim() ?? '';
    report.resolvedBy = adminId;
    report.updatedAt = now;

    const reportedUser = this.store.findUserById(report.reportedUserId);
    if (reportedUser && input.actionOnReportedUser === 'suspend') {
      reportedUser.status = 'suspended';
      this.store.addNotification({
        userId: reportedUser.id,
        title: 'Account Suspended — Messaging Policy Violation',
        message:
          report.resolutionNotes ||
          'Your account was suspended following a messaging moderation review.',
        kind: 'system',
      });
    } else if (reportedUser && input.actionOnReportedUser === 'warn') {
      this.store.addNotification({
        userId: reportedUser.id,
        title: 'Messaging Safety Warning',
        message:
          report.resolutionNotes ||
          'Please maintain respectful, text-and-photo-only communication on Tagoloan Ride.',
        kind: 'system',
      });
    }

    const adminUser = this.store.findUserById(adminId);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: adminUser?.fullName ?? adminId,
      actorRole: 'admin',
      action: 'MESSENGER_REPORT_UPDATED',
      targetType: 'message_report',
      targetId: report.id,
      details: `Status -> ${report.status}, userAction -> ${input.actionOnReportedUser ?? 'none'}. ${report.resolutionNotes ?? ''}`,
    });
    this.store.save();
    return report;
  }

  adminUpdateConfig(adminId: string, patch: Partial<MessengerConfig>): MessengerConfig {
    const state = this.store.getState();
    const cfg = state.messengerConfig;
    if (typeof patch.photoSharingEnabled === 'boolean') {
      cfg.photoSharingEnabled = patch.photoSharingEnabled;
    }
    if (patch.maxPhotoSizeMb != null) {
      cfg.maxPhotoSizeMb = Math.min(10, Math.max(1, Number(patch.maxPhotoSizeMb)));
    }
    if (patch.retentionDays != null) {
      cfg.retentionDays = Math.min(730, Math.max(7, Math.round(Number(patch.retentionDays))));
    }
    if (patch.rateLimitPerMinute != null) {
      cfg.rateLimitPerMinute = Math.min(
        120,
        Math.max(5, Math.round(Number(patch.rateLimitPerMinute))),
      );
    }
    if (Array.isArray(patch.allowedMimeTypes) && patch.allowedMimeTypes.length > 0) {
      const safe = patch.allowedMimeTypes.filter((m) => Boolean(ALLOWED_IMAGE_MIME[m]));
      if (safe.length > 0) cfg.allowedMimeTypes = safe;
    }
    cfg.updatedAt = new Date().toISOString();

    const adminUser = this.store.findUserById(adminId);
    this.store.addAuditLog({
      actorId: adminId,
      actorName: adminUser?.fullName ?? adminId,
      actorRole: 'admin',
      action: 'MESSENGER_CONFIG_UPDATED',
      targetType: 'messenger_settings',
      targetId: 'default',
      details: `PhotoSharing=${cfg.photoSharingEnabled}, MaxMB=${cfg.maxPhotoSizeMb}, Retention=${cfg.retentionDays}d, RateLimit=${cfg.rateLimitPerMinute}/min`,
    });
    this.store.save();
    return cfg;
  }
}

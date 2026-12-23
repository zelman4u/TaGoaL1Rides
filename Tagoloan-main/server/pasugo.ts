import { haversineDistanceKm, roundCurrency } from '../src/shared/pricing';
import type {
  GeoPoint,
  PasugoConfig,
  PasugoItem,
  PasugoMessage,
  PasugoReceipt,
  PasugoRequest,
  PasugoStatus,
  PasugoSubstitution,
  PaymentMethod,
  UserRole,
} from '../src/shared/types';
import type { RealtimeHub } from './realtime';
import type { RiderStore } from './store';

export class PasugoError extends Error {
  constructor(
    message: string,
    public statusCode = 400,
    public code?: string,
    public extra?: Record<string, unknown>,
  ) {
    super(message);
  }
}

const VALID_RIDER_TRANSITIONS: Record<PasugoStatus, PasugoStatus[]> = {
  pending_request: ['searching_for_rider'],
  searching_for_rider: ['rider_assigned'],
  rider_assigned: ['rider_heading_to_store', 'arrived_at_store', 'unable_to_complete'],
  rider_heading_to_store: ['arrived_at_store', 'unable_to_complete'],
  arrived_at_store: ['purchasing_items', 'failed_purchase', 'unable_to_complete'],
  purchasing_items: [
    'waiting_for_customer_approval',
    'purchase_completed',
    'failed_purchase',
    'unable_to_complete',
  ],
  waiting_for_customer_approval: [
    'purchasing_items',
    'purchase_completed',
    'failed_purchase',
    'unable_to_complete',
  ],
  purchase_completed: ['heading_to_delivery', 'arrived_at_customer'],
  heading_to_delivery: ['arrived_at_customer', 'unable_to_complete'],
  arrived_at_customer: ['delivered', 'unable_to_complete'],
  delivered: ['completed'],
  completed: [],
  cancelled: [],
  failed_purchase: [],
  unable_to_complete: [],
  refunded: [],
};

const ACTIVE_PASUGO_STATUSES: PasugoStatus[] = [
  'pending_request',
  'searching_for_rider',
  'rider_assigned',
  'rider_heading_to_store',
  'arrived_at_store',
  'purchasing_items',
  'waiting_for_customer_approval',
  'purchase_completed',
  'heading_to_delivery',
  'arrived_at_customer',
  'delivered',
];

export class PasugoEngine {
  private claimingIds = new Set<string>();

  constructor(
    private store: RiderStore,
    private hub: RealtimeHub,
  ) {}

  private notifyOnce(
    userId: string,
    dedupKey: string,
    title: string,
    message: string,
  ) {
    const state = this.store.getState();
    if (state.notificationDedupKeys.includes(dedupKey)) return;
    state.notificationDedupKeys.push(dedupKey);
    if (state.notificationDedupKeys.length > 3000) {
      state.notificationDedupKeys.splice(0, state.notificationDedupKeys.length - 3000);
    }
    this.store.addNotification({
      userId,
      title,
      message,
      kind: 'booking',
    });
  }

  private assertPermittedGoods(items: Array<{ name: string; instructions?: string }>, category: string) {
    const cfg = this.store.getState().pasugoConfig;
    if (
      cfg.permittedCategories.length > 0 &&
      !cfg.permittedCategories.includes(category)
    ) {
      throw new PasugoError(
        `Category "${category}" is not permitted for Pa-Sugo. Allowed: ${cfg.permittedCategories.join(', ')}.`,
        400,
        'CATEGORY_NOT_PERMITTED',
      );
    }
    for (const item of items) {
      const hay = `${item.name} ${item.instructions ?? ''}`.toLowerCase();
      for (const kw of cfg.prohibitedKeywords) {
        if (kw && hay.includes(kw.toLowerCase())) {
          throw new PasugoError(
            `Restricted/prohibited item detected ("${item.name}"). Illegal or dangerous goods are strictly prohibited on Pa-Sugo.`,
            400,
            'PROHIBITED_ITEM',
          );
        }
      }
    }
  }

  estimateOrder(input: {
    storeLocation: GeoPoint;
    deliveryLocation: GeoPoint;
    items: Array<{ quantity: number; estimatedPrice: number }>;
    serviceMode?: 'standard' | 'group';
  }) {
    const cfg = this.store.getState().pasugoConfig;
    const distanceKm = haversineDistanceKm(input.storeLocation, input.deliveryLocation);
    const estimatedItemsCost = roundCurrency(
      input.items.reduce(
        (sum, it) => sum + Math.max(1, Number(it.quantity) || 1) * Math.max(0, Number(it.estimatedPrice) || 0),
        0,
      ),
    );
    const serviceFee = roundCurrency(cfg.serviceFee);
    const deliveryFee = roundCurrency(
      cfg.baseDeliveryFee + Math.max(0.5, distanceKm) * cfg.perKmDeliveryRate,
    );
    const additionalFee = input.serviceMode === 'group' ? roundCurrency(cfg.groupHandlingFee) : 0;
    const feesTotal = roundCurrency(serviceFee + deliveryFee + additionalFee);
    const commission = roundCurrency(feesTotal * (cfg.riderCommissionPct / 100));
    const riderNetEarnings = roundCurrency(feesTotal - commission);
    const estimatedTotal = roundCurrency(estimatedItemsCost + feesTotal);

    return {
      distanceKm,
      estimatedItemsCost,
      serviceFee,
      deliveryFee,
      additionalFee,
      estimatedTotal,
      riderNetEarnings,
      maxPurchaseLimit: cfg.maxPurchaseLimit,
    };
  }

  enrichRequest(req: PasugoRequest) {
    const state = this.store.getState();
    const customer = this.store.findUserById(req.customerId);
    const riderUser = req.riderId ? this.store.findUserById(req.riderId) : null;
    const riderProfile = req.riderId
      ? state.riders.find((r) => r.userId === req.riderId) ?? null
      : null;
    const vehicle = req.riderId
      ? state.vehicles.find((v) => v.riderId === req.riderId) ?? null
      : null;
    const messages = state.pasugoMessages.filter((m) => m.requestId === req.id);

    return {
      ...req,
      customer: customer
        ? {
            id: customer.id,
            fullName: customer.fullName,
            phone: customer.phone,
            avatarUrl: customer.avatarUrl,
          }
        : null,
      rider:
        riderUser && riderProfile
          ? {
              id: riderUser.id,
              fullName: riderUser.fullName,
              phone: riderUser.phone,
              avatarUrl: riderUser.avatarUrl,
              rating: riderProfile.rating,
              currentLocation: riderProfile.currentLocation,
              vehicle,
            }
          : null,
      messages,
    };
  }

  createRequest(
    customerId: string,
    body: {
      serviceMode?: 'standard' | 'group';
      category?: string;
      storeId?: string;
      storeName: string;
      storeLocation: GeoPoint;
      deliveryLocation: GeoPoint;
      customerContact?: string;
      deliveryInstructions?: string;
      preferredDeliveryNotes?: string;
      scheduledFor?: string;
      maxBudget?: number;
      allowRiderContact?: boolean;
      allowSubstitutions?: boolean;
      requireApprovalForSubs?: boolean;
      paymentMethod?: PaymentMethod;
      items: Array<{
        name: string;
        quantity?: number;
        variantSize?: string;
        estimatedPrice?: number;
        instructions?: string;
      }>;
    },
  ) {
    const state = this.store.getState();
    const cfg = state.pasugoConfig;
    const customer = this.store.findUserById(customerId);
    if (!customer || customer.role !== 'passenger') {
      throw new PasugoError('Only authenticated passengers can submit Pa-Sugo requests.', 403);
    }

    if (!body.storeName?.trim() || !body.storeLocation?.name || !body.deliveryLocation?.name) {
      throw new PasugoError('Store name, pickup location, and delivery address are required.');
    }
    if (!Array.isArray(body.items) || body.items.length === 0) {
      throw new PasugoError('Add at least one item to purchase.');
    }

    const cleanItems: PasugoItem[] = body.items.map((it) => {
      if (!it.name || !it.name.trim()) {
        throw new PasugoError('Every requested item must have a name.');
      }
      return {
        id: this.store.createId('psi'),
        name: it.name.trim(),
        quantity: Math.max(1, Math.min(50, Math.round(Number(it.quantity) || 1))),
        variantSize: typeof it.variantSize === 'string' ? it.variantSize.trim() : '',
        estimatedPrice: roundCurrency(Math.max(0, Number(it.estimatedPrice) || 0)),
        instructions: typeof it.instructions === 'string' ? it.instructions.trim() : '',
        status: 'pending',
      };
    });

    const category = body.category?.trim() || 'Food & Drinks';
    this.assertPermittedGoods(cleanItems, category);

    const serviceMode: 'standard' | 'group' = body.serviceMode === 'group' ? 'group' : 'standard';
    const est = this.estimateOrder({
      storeLocation: body.storeLocation,
      deliveryLocation: body.deliveryLocation,
      items: cleanItems,
      serviceMode,
    });

    const maxBudget = roundCurrency(
      Math.max(est.estimatedItemsCost, Number(body.maxBudget) || est.estimatedItemsCost || 500),
    );
    if (maxBudget > cfg.maxPurchaseLimit) {
      throw new PasugoError(
        `Maximum purchase budget (₱${maxBudget.toFixed(2)}) exceeds the platform limit of ₱${cfg.maxPurchaseLimit.toFixed(2)}.`,
        400,
        'MAX_BUDGET_EXCEEDED',
      );
    }

    const paymentMethod: PaymentMethod =
      body.paymentMethod === 'ewallet' || body.paymentMethod === 'gateway'
        ? body.paymentMethod
        : 'cash';

    if (paymentMethod === 'ewallet') {
      const pas = state.passengers.find((p) => p.userId === customerId);
      if (!pas || pas.walletBalance < est.estimatedTotal) {
        throw new PasugoError(
          `Insufficient wallet balance (₱${(pas?.walletBalance ?? 0).toFixed(2)}) for estimated Pa-Sugo total (₱${est.estimatedTotal.toFixed(2)}). Top up or choose Cash.`,
        );
      }
    }

    const now = new Date().toISOString();
    const request: PasugoRequest = {
      id: this.store.createId('psg'),
      customerId,
      riderId: null,
      serviceMode,
      category,
      storeId: body.storeId,
      storeName: body.storeName.trim(),
      storeLocation: body.storeLocation,
      deliveryLocation: body.deliveryLocation,
      customerContact: body.customerContact?.trim() || customer.phone,
      deliveryInstructions: body.deliveryInstructions?.trim() || '',
      preferredDeliveryNotes: body.preferredDeliveryNotes?.trim() || '',
      scheduledFor: body.scheduledFor?.trim() || now,
      maxBudget,
      allowRiderContact: body.allowRiderContact !== false,
      allowSubstitutions: body.allowSubstitutions !== false,
      requireApprovalForSubs: body.requireApprovalForSubs !== false,
      distanceKm: est.distanceKm,
      estimatedItemsCost: est.estimatedItemsCost,
      actualItemsCost: null,
      serviceFee: est.serviceFee,
      deliveryFee: est.deliveryFee,
      additionalFee: est.additionalFee,
      estimatedTotal: est.estimatedTotal,
      finalTotal: null,
      riderNetEarnings: est.riderNetEarnings,
      paymentMethod,
      paymentStatus: 'unpaid',
      status: 'searching_for_rider',
      declinedByRiderIds: [],
      items: cleanItems,
      substitutions: [],
      receipt: null,
      timeline: [
        { status: 'pending_request', timestamp: now, note: 'Pa-Sugo order created', actorId: customerId },
        {
          status: 'searching_for_rider',
          timestamp: now,
          note: `Notified nearby available riders (${cleanItems.length} item${cleanItems.length === 1 ? '' : 's'} from ${body.storeName.trim()})`,
        },
      ],
      createdAt: now,
      updatedAt: now,
    };

    state.pasugoRequests.unshift(request);
    this.notifyOnce(
      customerId,
      `psg:created:${request.id}`,
      'Pa-Sugo Request Submitted',
      `Searching for an available rider to buy ${cleanItems.length} item(s) at ${request.storeName}.`,
    );

    for (const r of state.riders) {
      if (r.verificationStatus === 'approved' && r.isOnline) {
        this.notifyOnce(
          r.userId,
          `psg:new:${request.id}:${r.userId}`,
          'New Pa-Sugo Errand Nearby!',
          `Buy ${cleanItems.length} item(s) at ${request.storeName} → ${request.deliveryLocation.name} (Est. Earn ₱${request.riderNetEarnings.toFixed(2)})`,
        );
      }
    }

    this.store.addAuditLog({
      actorId: customerId,
      actorName: customer.fullName,
      actorRole: 'passenger',
      action: 'PASUGO_CREATED',
      targetType: 'pasugo_request',
      targetId: request.id,
      details: `${serviceMode.toUpperCase()} Pa-Sugo at ${request.storeName} (${cleanItems.length} items, max budget ₱${maxBudget.toFixed(2)})`,
    });
    this.store.save();

    const enriched = this.enrichRequest(request);
    this.hub.sendToRole('rider', 'pasugo:created', enriched);
    this.hub.sendToRole('admin', 'pasugo:created', enriched);
    this.hub.sendToUser(customerId, 'pasugo:updated', enriched);
    return enriched;
  }

  acceptRequest(riderId: string, requestId: string) {
    const state = this.store.getState();
    const rider = state.riders.find((r) => r.userId === riderId);
    const riderUser = this.store.findUserById(riderId);
    if (!rider || !riderUser) throw new PasugoError('Rider profile not found.', 404);
    if (rider.verificationStatus !== 'approved') {
      throw new PasugoError('Unapproved riders cannot accept Pa-Sugo requests.', 403);
    }
    if (!rider.isOnline) {
      throw new PasugoError('Switch to Online mode before accepting Pa-Sugo requests.', 400);
    }

    const activePasugo = state.pasugoRequests.find(
      (p) => p.riderId === riderId && ACTIVE_PASUGO_STATUSES.includes(p.status),
    );
    if (activePasugo) {
      throw new PasugoError('Complete your current active Pa-Sugo errand before accepting another.', 409);
    }

    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);

    if (this.claimingIds.has(req.id)) {
      throw new PasugoError(
        'Another rider is already claiming this Pa-Sugo request.',
        409,
        'PASUGO_CLAIM_IN_PROGRESS',
      );
    }

    this.claimingIds.add(req.id);
    try {
      if (req.status !== 'searching_for_rider' || req.riderId !== null) {
        const winner = req.riderId ? this.store.findUserById(req.riderId) : null;
        throw new PasugoError(
          winner
            ? `Too late! ${winner.fullName} already accepted this Pa-Sugo request.`
            : 'This Pa-Sugo request was already accepted or cancelled.',
          409,
          'PASUGO_ALREADY_CLAIMED',
          { claimedByRiderId: req.riderId, claimedByRiderName: winner?.fullName ?? null },
        );
      }

      const now = new Date().toISOString();
      req.riderId = riderId;
      req.status = 'rider_assigned';
      req.updatedAt = now;
      req.timeline.push({
        status: 'rider_assigned',
        timestamp: now,
        note: `Accepted by ${riderUser.fullName}`,
        actorId: riderId,
      });

      this.notifyOnce(
        req.customerId,
        `psg:assigned:${req.id}`,
        'Pa-Sugo Rider Assigned!',
        `${riderUser.fullName} accepted your errand for ${req.storeName}.`,
      );
      this.store.addAuditLog({
        actorId: riderId,
        actorName: riderUser.fullName,
        actorRole: 'rider',
        action: 'PASUGO_ACCEPTED',
        targetType: 'pasugo_request',
        targetId: req.id,
        details: `Accepted Pa-Sugo order at ${req.storeName}`,
      });
      this.store.save();

      const enriched = this.enrichRequest(req);
      this.hub.sendToRole('rider', 'pasugo:claimed', {
        requestId: req.id,
        riderId,
        riderName: riderUser.fullName,
      });
      this.hub.sendToUser(req.customerId, 'pasugo:updated', enriched);
      this.hub.sendToRole('rider', 'pasugo:updated', enriched);
      this.hub.sendToRole('admin', 'pasugo:updated', enriched);
      return enriched;
    } finally {
      this.claimingIds.delete(req.id);
    }
  }

  declineRequest(riderId: string, requestId: string) {
    const state = this.store.getState();
    const rider = state.riders.find((r) => r.userId === riderId);
    if (rider?.isOnline) {
      throw new PasugoError(
        'You are currently Available and committed to serving customer orders. Declining requests is disabled while Available.',
        403,
        'DECLINE_NOT_ALLOWED_WHILE_AVAILABLE',
      );
    }
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (!req.declinedByRiderIds.includes(riderId)) {
      req.declinedByRiderIds.push(riderId);
      this.store.save();
    }
    return { success: true };
  }

  updateRiderStatus(riderId: string, requestId: string, nextStatus: PasugoStatus, note?: string) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (req.riderId !== riderId) {
      throw new PasugoError('Only the assigned rider can update this Pa-Sugo order.', 403);
    }

    const allowed = VALID_RIDER_TRANSITIONS[req.status] ?? [];
    if (!allowed.includes(nextStatus)) {
      throw new PasugoError(`Cannot transition Pa-Sugo order from ${req.status} to ${nextStatus}.`);
    }
    if (nextStatus === 'purchase_completed' && !req.receipt) {
      throw new PasugoError('Upload the store purchase receipt and actual amount before marking Purchase Completed.');
    }
    if (
      nextStatus === 'heading_to_delivery' &&
      req.substitutions.some((s) => s.status === 'pending') &&
      req.requireApprovalForSubs
    ) {
      throw new PasugoError('Waiting for customer approval on pending item substitutions.');
    }

    const rider = state.riders.find((r) => r.userId === riderId)!;
    const riderUser = this.store.findUserById(riderId)!;
    const now = new Date().toISOString();

    req.status = nextStatus;
    req.updatedAt = now;

    if (nextStatus === 'arrived_at_store') {
      rider.currentLocation = {
        lat: req.storeLocation.lat,
        lng: req.storeLocation.lng,
        mapX: req.storeLocation.mapX,
        mapY: req.storeLocation.mapY,
        updatedAt: now,
      };
    } else if (nextStatus === 'arrived_at_customer' || nextStatus === 'delivered') {
      rider.currentLocation = {
        lat: req.deliveryLocation.lat,
        lng: req.deliveryLocation.lng,
        mapX: req.deliveryLocation.mapX,
        mapY: req.deliveryLocation.mapY,
        updatedAt: now,
      };
    }

    const statusNotes: Partial<Record<PasugoStatus, [string, string]>> = {
      rider_heading_to_store: ['Rider Heading to Store', `${riderUser.fullName} is on the way to ${req.storeName}.`],
      arrived_at_store: ['Rider Arrived at Store', `${riderUser.fullName} has arrived at ${req.storeName}.`],
      purchasing_items: ['Purchasing Your Items', `${riderUser.fullName} is now purchasing your items at ${req.storeName}.`],
      heading_to_delivery: ['Heading to Delivery Location', `${riderUser.fullName} is delivering your Pa-Sugo order to ${req.deliveryLocation.name}.`],
      arrived_at_customer: ['Rider Arrived at Destination', `${riderUser.fullName} has arrived at ${req.deliveryLocation.name}.`],
      delivered: ['Pa-Sugo Items Delivered', `Your items have been delivered! Review the receipt and confirm payment.`],
      failed_purchase: ['Purchase Failed', note || `Unable to complete purchase at ${req.storeName}.`],
      unable_to_complete: ['Errand Unable to Complete', note || 'Rider reported unable to complete this errand.'],
    };

    const meta = statusNotes[nextStatus];
    req.timeline.push({
      status: nextStatus,
      timestamp: now,
      note: note?.trim() || meta?.[1] || `Updated status to ${nextStatus}`,
      actorId: riderId,
    });

    if (meta) {
      this.notifyOnce(req.customerId, `psg:st:${req.id}:${nextStatus}`, meta[0], meta[1]);
    }

    this.store.save();
    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(req.customerId, 'pasugo:updated', enriched);
    this.hub.sendToUser(riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  reportUnavailableAndSuggest(
    riderId: string,
    requestId: string,
    itemId: string,
    body: { proposedName?: string; proposedPrice?: number; notes?: string },
  ) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (req.riderId !== riderId) throw new PasugoError('Unauthorized rider.', 403);

    const item = req.items.find((it) => it.id === itemId);
    if (!item) throw new PasugoError('Requested item not found.', 404);

    const now = new Date().toISOString();
    item.status = 'unavailable';

    let sub: PasugoSubstitution | null = null;
    if (body.proposedName && body.proposedName.trim()) {
      if (!req.allowSubstitutions) {
        throw new PasugoError('Customer disabled item substitutions for this request.', 400);
      }
      this.assertPermittedGoods([{ name: body.proposedName.trim(), instructions: body.notes }], req.category);

      sub = {
        id: this.store.createId('psub'),
        itemId: item.id,
        originalItemName: item.name,
        proposedName: body.proposedName.trim(),
        proposedPrice: roundCurrency(Math.max(0, Number(body.proposedPrice) || item.estimatedPrice)),
        notes: body.notes?.trim() || '',
        status: req.requireApprovalForSubs ? 'pending' : 'approved',
        createdAt: now,
        respondedAt: req.requireApprovalForSubs ? undefined : now,
      };
      req.substitutions.push(sub);

      if (req.requireApprovalForSubs) {
        req.status = 'waiting_for_customer_approval';
        req.timeline.push({
          status: 'waiting_for_customer_approval',
          timestamp: now,
          note: `"${item.name}" unavailable. Suggested "${sub.proposedName}" (₱${sub.proposedPrice.toFixed(2)}) — awaiting customer approval.`,
          actorId: riderId,
        });
        this.notifyOnce(
          req.customerId,
          `psg:sub:${sub.id}`,
          'Alternative Item Awaiting Approval',
          `"${item.name}" is unavailable. Rider suggests "${sub.proposedName}" (₱${sub.proposedPrice.toFixed(2)}). Tap to approve or reject.`,
        );
      } else {
        item.status = 'substituted';
        item.actualPrice = sub.proposedPrice;
      }

      const riderUser = this.store.findUserById(riderId);
      state.pasugoMessages.push({
        id: this.store.createId('pmsg'),
        requestId: req.id,
        senderId: riderId,
        senderName: riderUser?.fullName ?? 'Rider',
        senderRole: 'rider',
        message: `"${item.name}" is unavailable. Alternative suggestion: ${sub.proposedName} (₱${sub.proposedPrice.toFixed(2)}). ${sub.notes}`,
        messageType: 'substitution',
        createdAt: now,
      });
    } else {
      this.notifyOnce(
        req.customerId,
        `psg:unavail:${item.id}`,
        'Item Unavailable',
        `"${item.name}" is currently unavailable at ${req.storeName}.`,
      );
    }

    req.updatedAt = now;
    this.store.save();
    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(req.customerId, 'pasugo:updated', enriched);
    this.hub.sendToUser(riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  respondToSubstitution(
    customerId: string,
    requestId: string,
    subId: string,
    approved: boolean,
  ) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (req.customerId !== customerId) throw new PasugoError('Unauthorized customer.', 403);

    const sub = req.substitutions.find((s) => s.id === subId);
    if (!sub) throw new PasugoError('Substitution proposal not found.', 404);
    if (sub.status !== 'pending') {
      throw new PasugoError(`Substitution already ${sub.status}.`);
    }

    const now = new Date().toISOString();
    sub.status = approved ? 'approved' : 'rejected';
    sub.respondedAt = now;

    const item = req.items.find((it) => it.id === sub.itemId);
    if (item && approved) {
      item.status = 'substituted';
      item.actualPrice = sub.proposedPrice;
    }

    const stillPending = req.substitutions.some((s) => s.status === 'pending');
    if (!stillPending && req.status === 'waiting_for_customer_approval') {
      req.status = 'purchasing_items';
      req.timeline.push({
        status: 'purchasing_items',
        timestamp: now,
        note: `Customer ${approved ? 'approved' : 'rejected'} alternative "${sub.proposedName}".`,
        actorId: customerId,
      });
    }

    if (req.riderId) {
      this.notifyOnce(
        req.riderId,
        `psg:subresp:${sub.id}`,
        approved ? 'Alternative Item Approved!' : 'Alternative Item Rejected',
        `Customer ${approved ? 'approved' : 'rejected'} "${sub.proposedName}" (₱${sub.proposedPrice.toFixed(2)}).`,
      );
    }

    req.updatedAt = now;
    this.store.save();
    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(customerId, 'pasugo:updated', enriched);
    if (req.riderId) this.hub.sendToUser(req.riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  submitReceipt(
    riderId: string,
    requestId: string,
    body: {
      receiptImageUrl: string;
      actualPurchaseAmount: number;
      storeName?: string;
      itemBreakdown?: Array<{ name: string; quantity: number; actualPrice: number }>;
    },
  ) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (req.riderId !== riderId) throw new PasugoError('Only the assigned rider can upload the receipt.', 403);
    if (
      req.substitutions.some((s) => s.status === 'pending') &&
      req.requireApprovalForSubs
    ) {
      throw new PasugoError('Customer approval is required on pending substitutions before finalizing purchase.');
    }
    if (!body.receiptImageUrl || !body.receiptImageUrl.trim()) {
      throw new PasugoError('A clear photo of the actual store receipt is required.');
    }

    const actualAmt = roundCurrency(Number(body.actualPurchaseAmount));
    if (!Number.isFinite(actualAmt) || actualAmt <= 0) {
      throw new PasugoError('Actual purchase amount must be greater than ₱0.');
    }
    const maxAllowed = Math.max(req.maxBudget, state.pasugoConfig.maxPurchaseLimit);
    if (actualAmt > state.pasugoConfig.maxPurchaseLimit) {
      throw new PasugoError(
        `Actual purchase amount (₱${actualAmt.toFixed(2)}) exceeds platform limit (₱${state.pasugoConfig.maxPurchaseLimit.toFixed(2)}).`,
      );
    }

    const now = new Date().toISOString();
    const breakdown =
      Array.isArray(body.itemBreakdown) && body.itemBreakdown.length > 0
        ? body.itemBreakdown
        : req.items
            .filter((i) => i.status !== 'unavailable')
            .map((i) => ({
              name: i.name,
              quantity: i.quantity,
              actualPrice: i.actualPrice ?? i.estimatedPrice,
            }));

    const receipt: PasugoReceipt = {
      id: this.store.createId('psrc'),
      requestId: req.id,
      riderId,
      storeName: body.storeName?.trim() || req.storeName,
      receiptImageUrl: body.receiptImageUrl.trim(),
      actualPurchaseAmount: actualAmt,
      itemBreakdown: breakdown,
      verifiedByAdmin: false,
      discrepancyFlagged: actualAmt > maxAllowed * 1.15,
      uploadedAt: now,
    };

    for (const it of req.items) {
      if (it.status === 'pending') it.status = 'purchased';
    }

    // Service fee and delivery fee remain strictly locked to server calculation
    req.receipt = receipt;
    req.actualItemsCost = actualAmt;
    req.finalTotal = roundCurrency(actualAmt + req.serviceFee + req.deliveryFee + req.additionalFee);
    req.status = 'purchase_completed';
    req.updatedAt = now;
    req.timeline.push({
      status: 'purchase_completed',
      timestamp: now,
      note: `Receipt uploaded. Actual items: ₱${actualAmt.toFixed(2)} · Final Total: ₱${req.finalTotal.toFixed(2)}`,
      actorId: riderId,
    });

    this.notifyOnce(
      req.customerId,
      `psg:receipt:${req.id}`,
      'Purchase Completed & Receipt Uploaded',
      `Actual items cost ₱${actualAmt.toFixed(2)} + ₱${(req.serviceFee + req.deliveryFee + req.additionalFee).toFixed(2)} fees = Final Total ₱${req.finalTotal.toFixed(2)}.`,
    );

    const riderUser = this.store.findUserById(riderId);
    this.store.addAuditLog({
      actorId: riderId,
      actorName: riderUser?.fullName ?? riderId,
      actorRole: 'rider',
      action: 'PASUGO_RECEIPT_UPLOADED',
      targetType: 'pasugo_request',
      targetId: req.id,
      details: `Uploaded store receipt for ${receipt.storeName}: actual ₱${actualAmt.toFixed(2)}, final total ₱${req.finalTotal.toFixed(2)}`,
    });
    this.store.save();

    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(req.customerId, 'pasugo:updated', enriched);
    this.hub.sendToUser(riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  confirmDeliveryAndPay(customerId: string, requestId: string) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (req.customerId !== customerId) throw new PasugoError('Unauthorized customer.', 403);
    if (req.status !== 'delivered' && req.status !== 'arrived_at_customer') {
      throw new PasugoError('Delivery can only be confirmed once the rider has arrived or delivered the items.');
    }

    const total = req.finalTotal ?? req.estimatedTotal;
    const now = new Date().toISOString();

    if (req.paymentMethod === 'ewallet' && req.paymentStatus !== 'paid') {
      const pas = state.passengers.find((p) => p.userId === customerId);
      if (!pas || pas.walletBalance < total) {
        throw new PasugoError(
          `Insufficient E-Wallet balance (₱${(pas?.walletBalance ?? 0).toFixed(2)}) for final total ₱${total.toFixed(2)}.`,
        );
      }
      pas.walletBalance = roundCurrency(pas.walletBalance - total);
    }

    req.paymentStatus = 'paid';
    req.status = 'completed';
    req.finalTotal = total;
    req.updatedAt = now;
    req.timeline.push({
      status: 'completed',
      timestamp: now,
      note: `Customer confirmed receipt & settled ₱${total.toFixed(2)} (${req.paymentMethod.toUpperCase()})`,
      actorId: customerId,
    });

    const payId = this.store.createId('pay');
    const receiptNo = `PSG-${Math.floor(100000 + Math.random() * 900000)}`;
    state.payments.unshift({
      id: payId,
      bookingId: req.id,
      userId: customerId,
      type: 'ride_fare',
      method: req.paymentMethod,
      amount: total,
      status: 'paid',
      receiptNumber: receiptNo,
      createdAt: now,
      paidAt: now,
    });

    const feesTotal = roundCurrency(req.serviceFee + req.deliveryFee + req.additionalFee);
    const commission = roundCurrency(feesTotal - req.riderNetEarnings);
    state.transactions.unshift(
      {
        id: this.store.createId('tx'),
        paymentId: payId,
        bookingId: req.id,
        userId: customerId,
        riderId: req.riderId,
        direction: 'debit',
        category: 'fare',
        amount: total,
        description: `Pa-Sugo order (${req.storeName}) — ${receiptNo}`,
        createdAt: now,
      },
      {
        id: this.store.createId('tx'),
        paymentId: payId,
        bookingId: req.id,
        userId: req.riderId ?? customerId,
        riderId: req.riderId,
        direction: 'credit',
        category: 'rider_payout',
        amount: req.riderNetEarnings,
        description: `Pa-Sugo rider earnings (${req.storeName})`,
        createdAt: now,
      },
      {
        id: this.store.createId('tx'),
        paymentId: payId,
        bookingId: req.id,
        userId: req.riderId ?? customerId,
        riderId: req.riderId,
        direction: 'debit',
        category: 'commission',
        amount: commission,
        description: `Pa-Sugo platform commission`,
        createdAt: now,
      },
    );

    if (req.riderId) {
      const rider = state.riders.find((r) => r.userId === req.riderId);
      if (rider) {
        rider.completedTrips += 1;
        // Post-service automatic 1-minute cooldown break (rider may insist early via availability toggle)
        const cooldownUntil = new Date(Date.now() + 60_000).toISOString();
        rider.isOnline = false;
        rider.lastCompletedServiceAt = now;
        rider.cooldownUntil = cooldownUntil;
        rider.currentLocation.updatedAt = now;
        this.hub.broadcastAll('rider:availability', {
          riderId: rider.userId,
          isOnline: false,
          cooldownUntil,
          cooldownReason: 'post_service_break',
          currentLocation: rider.currentLocation,
        });
      }
      this.notifyOnce(
        req.riderId,
        `psg:done:${req.id}`,
        'Pa-Sugo Completed! 1-Min Break Started',
        `Customer confirmed delivery! ₱${req.riderNetEarnings.toFixed(2)} credited. Automatic 1-minute cooldown break started (you may override early if you insist).`,
      );
    }

    const customer = this.store.findUserById(customerId);
    this.store.addAuditLog({
      actorId: customerId,
      actorName: customer?.fullName ?? customerId,
      actorRole: 'passenger',
      action: 'PASUGO_COMPLETED',
      targetType: 'pasugo_request',
      targetId: req.id,
      details: `Completed Pa-Sugo order (${receiptNo}, final ₱${total.toFixed(2)})`,
    });
    this.store.save();

    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(customerId, 'pasugo:updated', enriched);
    if (req.riderId) this.hub.sendToUser(req.riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  cancelRequest(actorId: string, actorRole: UserRole, requestId: string, reason: string) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (actorRole === 'passenger' && req.customerId !== actorId) {
      throw new PasugoError('You cannot cancel another customer request.', 403);
    }
    if (actorRole === 'rider' && req.riderId !== actorId) {
      throw new PasugoError('Only the assigned rider can cancel this errand.', 403);
    }
    if (
      ['purchase_completed', 'heading_to_delivery', 'arrived_at_customer', 'delivered', 'completed', 'cancelled', 'refunded'].includes(
        req.status,
      ) &&
      actorRole !== 'admin'
    ) {
      throw new PasugoError(
        'Items have already been purchased. Contact support/administrator for dispute resolution.',
      );
    }

    const now = new Date().toISOString();
    req.status = 'cancelled';
    req.cancellationReason = reason.trim() || 'Cancelled by user';
    req.updatedAt = now;
    req.timeline.push({
      status: 'cancelled',
      timestamp: now,
      note: `Cancelled (${req.cancellationReason})`,
      actorId,
    });

    this.notifyOnce(
      req.customerId,
      `psg:cancel:c:${req.id}`,
      'Pa-Sugo Request Cancelled',
      `Your Pa-Sugo order for ${req.storeName} was cancelled (${req.cancellationReason}).`,
    );
    if (req.riderId) {
      this.notifyOnce(
        req.riderId,
        `psg:cancel:r:${req.id}`,
        'Pa-Sugo Request Cancelled',
        `Order ${req.id} (${req.storeName}) was cancelled (${req.cancellationReason}).`,
      );
    }
    this.store.save();

    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(req.customerId, 'pasugo:updated', enriched);
    if (req.riderId) this.hub.sendToUser(req.riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  sendMessage(senderId: string, senderRole: UserRole, requestId: string, text: string) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (
      senderRole !== 'admin' &&
      req.customerId !== senderId &&
      req.riderId !== senderId
    ) {
      throw new PasugoError('You are not a participant in this Pa-Sugo order.', 403);
    }
    if (!text.trim()) throw new PasugoError('Message cannot be empty.');

    const sender = this.store.findUserById(senderId);
    const msg: PasugoMessage = {
      id: this.store.createId('pmsg'),
      requestId: req.id,
      senderId,
      senderName: sender?.fullName ?? senderRole,
      senderRole,
      message: text.trim(),
      messageType: 'text',
      createdAt: new Date().toISOString(),
    };
    state.pasugoMessages.push(msg);

    const recipientId = senderId === req.customerId ? req.riderId : req.customerId;
    if (recipientId) {
      this.notifyOnce(
        recipientId,
        `psg:msg:${msg.id}`,
        `Pa-Sugo Message from ${msg.senderName}`,
        msg.message.slice(0, 110),
      );
      this.hub.sendToUser(recipientId, 'pasugo:message', msg);
    }
    this.hub.sendToUser(senderId, 'pasugo:message', msg);
    this.store.save();
    return msg;
  }

  getAdminOverview(filters?: {
    status?: string;
    barangay?: string;
    riderId?: string;
    customerId?: string;
    dateFrom?: string;
    dateTo?: string;
  }) {
    const state = this.store.getState();
    let list = [...state.pasugoRequests];
    if (filters?.status && filters.status !== 'all') {
      list = list.filter((r) => r.status === filters.status);
    }
    if (filters?.barangay && filters.barangay.trim()) {
      const bq = filters.barangay.trim().toLowerCase();
      list = list.filter(
        (r) =>
          r.deliveryLocation.district.toLowerCase().includes(bq) ||
          r.deliveryLocation.name.toLowerCase().includes(bq) ||
          r.storeLocation.district.toLowerCase().includes(bq),
      );
    }
    if (filters?.riderId && filters.riderId.trim()) {
      list = list.filter((r) => r.riderId === filters.riderId!.trim());
    }
    if (filters?.customerId && filters.customerId.trim()) {
      list = list.filter((r) => r.customerId === filters.customerId!.trim());
    }
    if (filters?.dateFrom && filters.dateFrom.trim()) {
      list = list.filter((r) => r.createdAt >= filters.dateFrom!.trim());
    }
    if (filters?.dateTo && filters.dateTo.trim()) {
      list = list.filter((r) => r.createdAt <= `${filters.dateTo!.trim()}T23:59:59Z`);
    }

    const all = state.pasugoRequests;
    const activeCount = all.filter((r) => ACTIVE_PASUGO_STATUSES.includes(r.status)).length;
    const completed = all.filter((r) => r.status === 'completed');
    const cancelledCount = all.filter((r) =>
      ['cancelled', 'failed_purchase', 'unable_to_complete', 'refunded'].includes(r.status),
    ).length;
    const totalVolume = roundCurrency(
      completed.reduce((s, r) => s + (r.finalTotal ?? r.estimatedTotal), 0),
    );
    const totalFees = roundCurrency(
      completed.reduce((s, r) => s + r.serviceFee + r.deliveryFee + r.additionalFee, 0),
    );
    const discrepancies = all.filter((r) => r.receipt?.discrepancyFlagged).length;

    return {
      kpis: {
        totalRequests: all.length,
        activeRequests: activeCount,
        completedRequests: completed.length,
        cancelledRequests: cancelledCount,
        totalVolume,
        totalFees,
        discrepancies,
      },
      config: state.pasugoConfig,
      stores: state.pasugoStores,
      requests: list.map((r) => this.enrichRequest(r)),
    };
  }

  adminVerifyReceipt(
    adminId: string,
    requestId: string,
    body: { verified: boolean; discrepancyFlagged?: boolean; adminNotes?: string },
  ) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req || !req.receipt) throw new PasugoError('Pa-Sugo receipt not found.', 404);
    req.receipt.verifiedByAdmin = body.verified;
    if (typeof body.discrepancyFlagged === 'boolean') {
      req.receipt.discrepancyFlagged = body.discrepancyFlagged;
    }
    if (typeof body.adminNotes === 'string') {
      req.receipt.adminNotes = body.adminNotes.trim();
    }
    const admin = this.store.findUserById(adminId)!;
    this.store.addAuditLog({
      actorId: admin.id,
      actorName: admin.fullName,
      actorRole: 'admin',
      action: 'PASUGO_RECEIPT_AUDITED',
      targetType: 'pasugo_request',
      targetId: req.id,
      details: `Verified=${req.receipt.verifiedByAdmin}, Discrepancy=${req.receipt.discrepancyFlagged}`,
    });
    this.store.save();
    return this.enrichRequest(req);
  }

  adminRefundRequest(adminId: string, requestId: string, notes: string) {
    const state = this.store.getState();
    const req = state.pasugoRequests.find((p) => p.id === requestId);
    if (!req) throw new PasugoError('Pa-Sugo request not found.', 404);
    if (req.status === 'refunded') throw new PasugoError('Order is already refunded.');

    const refundAmt = req.finalTotal ?? req.estimatedTotal;
    const pas = state.passengers.find((p) => p.userId === req.customerId);
    if (pas) {
      pas.walletBalance = roundCurrency(pas.walletBalance + refundAmt);
    }

    const now = new Date().toISOString();
    req.paymentStatus = 'refunded';
    req.status = 'refunded';
    req.updatedAt = now;
    req.timeline.push({
      status: 'refunded',
      timestamp: now,
      note: `Admin processed refund of ₱${refundAmt.toFixed(2)}: ${notes || 'Dispute resolution'}`,
      actorId: adminId,
    });
    state.transactions.unshift({
      id: this.store.createId('tx'),
      paymentId: null,
      bookingId: req.id,
      userId: req.customerId,
      riderId: null,
      direction: 'credit',
      category: 'refund',
      amount: refundAmt,
      description: `Pa-Sugo refund for ${req.storeName} (${req.id})`,
      createdAt: now,
    });

    const admin = this.store.findUserById(adminId)!;
    this.store.addAuditLog({
      actorId: admin.id,
      actorName: admin.fullName,
      actorRole: 'admin',
      action: 'PASUGO_REFUNDED',
      targetType: 'pasugo_request',
      targetId: req.id,
      details: `Refunded ₱${refundAmt.toFixed(2)} to passenger wallet (${notes || 'dispute'})`,
    });
    this.store.save();

    const enriched = this.enrichRequest(req);
    this.hub.sendToUser(req.customerId, 'pasugo:updated', enriched);
    if (req.riderId) this.hub.sendToUser(req.riderId, 'pasugo:updated', enriched);
    this.hub.sendToRole('admin', 'pasugo:updated', enriched);
    return enriched;
  }

  adminUpdateConfig(adminId: string, body: Partial<PasugoConfig>) {
    const state = this.store.getState();
    const cur = state.pasugoConfig;
    state.pasugoConfig = {
      ...cur,
      serviceFee: body.serviceFee !== undefined ? Math.max(0, Number(body.serviceFee)) : cur.serviceFee,
      baseDeliveryFee: body.baseDeliveryFee !== undefined ? Math.max(0, Number(body.baseDeliveryFee)) : cur.baseDeliveryFee,
      perKmDeliveryRate: body.perKmDeliveryRate !== undefined ? Math.max(0, Number(body.perKmDeliveryRate)) : cur.perKmDeliveryRate,
      groupHandlingFee: body.groupHandlingFee !== undefined ? Math.max(0, Number(body.groupHandlingFee)) : cur.groupHandlingFee,
      maxPurchaseLimit: body.maxPurchaseLimit !== undefined ? Math.max(100, Number(body.maxPurchaseLimit)) : cur.maxPurchaseLimit,
      riderCommissionPct: body.riderCommissionPct !== undefined ? Math.min(40, Math.max(0, Number(body.riderCommissionPct))) : cur.riderCommissionPct,
      permittedCategories: Array.isArray(body.permittedCategories) && body.permittedCategories.length > 0
        ? body.permittedCategories.map(String)
        : cur.permittedCategories,
      updatedAt: new Date().toISOString(),
    };
    const admin = this.store.findUserById(adminId)!;
    this.store.addAuditLog({
      actorId: admin.id,
      actorName: admin.fullName,
      actorRole: 'admin',
      action: 'PASUGO_CONFIG_UPDATED',
      targetType: 'pasugo_config',
      targetId: 'global',
      details: `ServiceFee ₱${state.pasugoConfig.serviceFee}, BaseDel ₱${state.pasugoConfig.baseDeliveryFee}, MaxLimit ₱${state.pasugoConfig.maxPurchaseLimit}`,
    });
    this.store.save();
    return state.pasugoConfig;
  }

  /**
   * Unlimited passenger order history & smart Buy-Again / Nearest-Store recommendations.
   * Never caps or deletes previous orders. Surfaces:
   *  - buyAgainOrders: all past orders with frequency count, store, items & delivery pin
   *  - savedItems: unlimited deduplicated catalog of previously ordered items
   *  - sameItemAlternativeStores: same items matched to different preferred or nearest Tagoloan stores
   *  - recentDeliveryLocations: unlimited previously used delivery locations
   */
  getPassengerRecommendations(
    customerId: string,
    refLat?: number,
    refLng?: number,
  ) {
    const state = this.store.getState();
    const myPasugo = state.pasugoRequests
      .filter((r) => r.customerId === customerId && r.status !== 'cancelled')
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt));

    const myRushOrders = (state.serviceRequests ?? [])
      .filter(
        (r) =>
          r.customerId === customerId &&
          r.status !== 'cancelled' &&
          (r.serviceType === 'pabili' ||
            r.serviceType === 'pasugo' ||
            r.serviceType === 'pickup'),
      )
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt));

    const stores = state.pasugoStores ?? [];

    // Reference coordinates for nearest-store matching
    const latestLoc = myPasugo[0]?.deliveryLocation;
    const anchorLat =
      typeof refLat === 'number' && Number.isFinite(refLat)
        ? refLat
        : (latestLoc?.lat ?? 8.5394);
    const anchorLng =
      typeof refLng === 'number' && Number.isFinite(refLng)
        ? refLng
        : (latestLoc?.lng ?? 124.7538);

    // 1. Unlimited Buy-Again orders (grouped signature frequency + full history kept)
    const sigCount = new Map<string, number>();
    for (const r of myPasugo) {
      const sig = `${r.storeName.toLowerCase()}::${r.items
        .map((i) => i.name.toLowerCase())
        .sort()
        .join('|')}`;
      sigCount.set(sig, (sigCount.get(sig) ?? 0) + 1);
    }

    const buyAgainOrders = myPasugo.map((r) => {
      const sig = `${r.storeName.toLowerCase()}::${r.items
        .map((i) => i.name.toLowerCase())
        .sort()
        .join('|')}`;
      const distanceFromRefKm = roundCurrency(
        haversineDistanceKm(
          anchorLat,
          anchorLng,
          r.storeLocation.lat,
          r.storeLocation.lng,
        ),
      );
      return {
        orderId: r.id,
        source: 'pasugo' as const,
        storeId: r.storeId,
        storeName: r.storeName,
        category: r.category,
        storeLocation: r.storeLocation,
        deliveryLocation: r.deliveryLocation,
        deliveryInstructions: r.deliveryInstructions,
        paymentMethod: r.paymentMethod,
        maxBudget: r.maxBudget,
        items: r.items.map((it) => ({
          name: it.name,
          quantity: it.quantity,
          sizeOrVariant: it.sizeOrVariant,
          estimatedPrice: it.estimatedPrice,
          instructions: it.instructions,
        })),
        orderCount: sigCount.get(sig) ?? 1,
        distanceFromRefKm,
        status: r.status,
        lastOrderedAt: r.createdAt,
      };
    });

    // Also include Rush Pabili/Pasugo/Pick-Up past orders so nothing is ever lost
    for (const rr of myRushOrders) {
      const itemText = rr.itemInstructions?.trim() || rr.title;
      buyAgainOrders.push({
        orderId: rr.id,
        source: 'rush' as unknown as 'pasugo',
        storeId: null,
        storeName: rr.storeName?.trim() || rr.pickupLocation.name,
        category: rr.serviceType === 'pabili' ? 'Food & Drinks' : 'Essentials & Errands',
        storeLocation: rr.pickupLocation,
        deliveryLocation: rr.destinationLocation ?? rr.pickupLocation,
        deliveryInstructions: rr.additionalInstructions ?? '',
        paymentMethod: 'cash',
        maxBudget: null,
        items: [
          {
            name: itemText,
            quantity: 1,
            sizeOrVariant: '',
            estimatedPrice: 150,
            instructions: rr.description,
          },
        ],
        orderCount: 1,
        distanceFromRefKm: roundCurrency(
          haversineDistanceKm(
            anchorLat,
            anchorLng,
            rr.pickupLocation.lat,
            rr.pickupLocation.lng,
          ),
        ),
        status: rr.status as unknown as PasugoStatus,
        lastOrderedAt: rr.createdAt,
      });
    }

    // 2. Unlimited deduplicated saved items catalog
    const itemMap = new Map<
      string,
      {
        key: string;
        name: string;
        sizeOrVariant: string;
        estimatedPrice: number;
        instructions: string;
        category: string;
        lastStoreId: string | null;
        lastStoreName: string;
        orderCount: number;
        lastOrderedAt: string;
      }
    >();

    for (const ord of buyAgainOrders) {
      for (const it of ord.items) {
        const cleanName = (it.name ?? '').trim();
        const cleanVariant = (it.sizeOrVariant ?? '').trim();
        const key = `${cleanName.toLowerCase()}::${cleanVariant.toLowerCase()}`;
        const existing = itemMap.get(key);
        if (!existing) {
          itemMap.set(key, {
            key,
            name: cleanName,
            sizeOrVariant: cleanVariant,
            estimatedPrice: it.estimatedPrice ?? 0,
            instructions: (it.instructions ?? '').trim(),
            category: ord.category,
            lastStoreId: ord.storeId,
            lastStoreName: ord.storeName,
            orderCount: 1,
            lastOrderedAt: ord.lastOrderedAt,
          });
        } else {
          existing.orderCount += 1;
        }
      }
    }
    const savedItems = Array.from(itemMap.values()).sort(
      (a, b) => b.orderCount - a.orderCount || b.lastOrderedAt.localeCompare(a.lastOrderedAt),
    );

    // 3. Same Item -> Different Preferred or Nearest Store Recommendations
    const storesWithDist = stores
      .filter((s) => s.active)
      .map((s) => ({
        store: s,
        location: {
          name: s.name,
          district: s.barangay,
          address: s.address,
          lat: s.lat,
          lng: s.lng,
          mapX: s.mapX,
          mapY: s.mapY,
        } as GeoPoint,
        distanceKm: roundCurrency(
          haversineDistanceKm(anchorLat, anchorLng, s.lat, s.lng),
        ),
      }))
      .sort((a, b) => a.distanceKm - b.distanceKm);

    const sameItemAlternativeStores: Array<{
      itemName: string;
      sizeOrVariant: string;
      estimatedPrice: number;
      previousStoreName: string;
      recommendedStoreId: string;
      recommendedStoreName: string;
      recommendedCategory: string;
      recommendedLocation: GeoPoint;
      distanceKm: number;
      reason: string;
      isNearestStore: boolean;
    }> = [];

    for (const item of savedItems) {
      // Find matching category stores (different from previous store first, else nearest branch)
      const sameCategoryDiffStore = storesWithDist.filter(
        (sw) =>
          sw.store.category.toLowerCase() === item.category.toLowerCase() &&
          sw.store.name.toLowerCase() !== item.lastStoreName.toLowerCase(),
      );
      const anyDiffStore = storesWithDist.filter(
        (sw) => sw.store.name.toLowerCase() !== item.lastStoreName.toLowerCase(),
      );
      const candidates =
        sameCategoryDiffStore.length > 0
          ? sameCategoryDiffStore
          : anyDiffStore.length > 0
            ? anyDiffStore
            : storesWithDist;

      for (const cand of candidates.slice(0, 2)) {
        const isNearest =
          storesWithDist.length > 0 && cand.store.id === storesWithDist[0].store.id;
        sameItemAlternativeStores.push({
          itemName: item.name,
          sizeOrVariant: item.sizeOrVariant,
          estimatedPrice: item.estimatedPrice,
          previousStoreName: item.lastStoreName,
          recommendedStoreId: cand.store.id,
          recommendedStoreName: cand.store.name,
          recommendedCategory: cand.store.category,
          recommendedLocation: cand.location,
          distanceKm: cand.distanceKm,
          reason: isNearest
            ? `Nearest store (${cand.distanceKm.toFixed(1)} km away) for "${item.name}"`
            : `Alternative ${cand.store.category} store (${cand.distanceKm.toFixed(1)} km away) instead of ${item.lastStoreName}`,
          isNearestStore: isNearest,
        });
      }
    }

    // 4. Unlimited recent delivery locations
    const locMap = new Map<string, { location: GeoPoint; useCount: number; lastUsedAt: string }>();
    for (const ord of buyAgainOrders) {
      const k = ord.deliveryLocation.name.trim().toLowerCase();
      const prev = locMap.get(k);
      if (!prev) {
        locMap.set(k, {
          location: ord.deliveryLocation,
          useCount: 1,
          lastUsedAt: ord.lastOrderedAt,
        });
      } else {
        prev.useCount += 1;
      }
    }
    const recentDeliveryLocations = Array.from(locMap.values()).sort(
      (a, b) => b.useCount - a.useCount || b.lastUsedAt.localeCompare(a.lastUsedAt),
    );

    return {
      hasPreviousOrders: buyAgainOrders.length > 0,
      totalSavedOrders: buyAgainOrders.length,
      totalSavedItems: savedItems.length,
      buyAgainOrders,
      savedItems,
      sameItemAlternativeStores,
      recentDeliveryLocations,
      nearestStores: storesWithDist.map((sw) => ({
        ...sw.store,
        distanceKm: sw.distanceKm,
      })),
    };
  }

  exportCsvReport(): string {
    const state = this.store.getState();
    const header = [
      'OrderID',
      'Date',
      'Mode',
      'Category',
      'Store',
      'Customer',
      'DeliveryBarangay',
      'Rider',
      'EstimatedItems',
      'ActualItems',
      'ServiceFee',
      'DeliveryFee',
      'FinalTotal',
      'PaymentMethod',
      'PaymentStatus',
      'Status',
    ].join(',');
    const rows = state.pasugoRequests.map((r) => {
      const cust = this.store.findUserById(r.customerId)?.fullName ?? r.customerId;
      const rdr = r.riderId ? this.store.findUserById(r.riderId)?.fullName ?? r.riderId : 'Unassigned';
      return [
        r.id,
        r.createdAt,
        r.serviceMode,
        `"${r.category.replace(/"/g, '""')}"`,
        `"${r.storeName.replace(/"/g, '""')}"`,
        `"${cust.replace(/"/g, '""')}"`,
        `"${r.deliveryLocation.district.replace(/"/g, '""')}"`,
        `"${rdr.replace(/"/g, '""')}"`,
        r.estimatedItemsCost.toFixed(2),
        r.actualItemsCost !== null ? r.actualItemsCost.toFixed(2) : '',
        r.serviceFee.toFixed(2),
        r.deliveryFee.toFixed(2),
        (r.finalTotal ?? r.estimatedTotal).toFixed(2),
        r.paymentMethod,
        r.paymentStatus,
        r.status,
      ].join(',');
    });
    return [header, ...rows].join('\n');
  }
}

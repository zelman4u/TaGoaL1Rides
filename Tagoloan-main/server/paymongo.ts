import crypto from 'node:crypto';

export type PayMongoMode = 'live' | 'test' | 'unconfigured';

export interface PayMongoStatus {
  configured: boolean;
  mode: PayMongoMode;
  webhookSecured: boolean;
}

export interface CreateGcashCheckoutInput {
  amountPhp: number;
  receiptNumber: string;
  paymentId: string;
  userId: string;
  customerName: string;
  customerEmail: string;
  customerPhone: string;
  publicBaseUrl: string;
}

export interface CreateGcashCheckoutResult {
  checkoutSessionId: string;
  checkoutUrl: string;
  mode: PayMongoMode;
}

export interface PayMongoSessionVerification {
  status: 'paid' | 'failed' | 'cancelled' | 'pending';
  paidAmountPhp?: number;
  gatewayPaymentId?: string;
  failureCode?: string;
  failureReason?: string;
  rawStatus?: string;
}

export interface PayMongoClientOverride {
  getStatus?: () => PayMongoStatus;
  createGcashCheckout?: (
    input: CreateGcashCheckoutInput,
  ) => Promise<CreateGcashCheckoutResult>;
  retrieveCheckoutSession?: (
    checkoutSessionId: string,
  ) => Promise<PayMongoSessionVerification>;
}

let testOverride: PayMongoClientOverride | null = null;

/** Test hook to simulate PayMongo Live/Sandbox paid, insufficient_funds, and cancelled responses cleanly. */
export function setPayMongoClientForTests(override: PayMongoClientOverride | null) {
  testOverride = override;
}

function getSecretKey(): string {
  return (process.env.PAYMONGO_SECRET_KEY ?? '').trim();
}

function getWebhookSecret(): string {
  return (process.env.PAYMONGO_WEBHOOK_SECRET ?? '').trim();
}

export function getPayMongoStatus(): PayMongoStatus {
  if (testOverride?.getStatus) {
    return testOverride.getStatus();
  }
  const key = getSecretKey();
  if (!key) {
    return {
      configured: false,
      mode: 'unconfigured',
      webhookSecured: Boolean(getWebhookSecret()),
    };
  }
  const mode: PayMongoMode = key.startsWith('sk_live_') ? 'live' : 'test';
  return {
    configured: true,
    mode,
    webhookSecured: Boolean(getWebhookSecret()),
  };
}

function authHeader(secretKey: string): string {
  return `Basic ${Buffer.from(`${secretKey}:`).toString('base64')}`;
}

export function mapGcashFailureReason(code?: string, message?: string): string {
  const combined = `${code ?? ''} ${message ?? ''}`.toLowerCase();
  if (
    combined.includes('insufficient') ||
    combined.includes('low_balance') ||
    combined.includes('not enough') ||
    combined.includes('balance')
  ) {
    return 'GCash payment failed: Insufficient GCash funds. Please cash in to your GCash wallet and try again.';
  }
  if (combined.includes('expired') || combined.includes('timeout')) {
    return 'GCash payment session expired before confirmation. No amount was deducted or added.';
  }
  if (combined.includes('cancel')) {
    return 'GCash top-up was cancelled before payment completed.';
  }
  if (combined.includes('declined') || combined.includes('reject') || combined.includes('failed')) {
    return `GCash payment was declined (${message || code || 'transaction rejected'}). No amount was added.`;
  }
  if (message && message.trim().length > 0) {
    return `GCash payment failed: ${message.trim()}`;
  }
  return 'GCash payment failed or could not be completed. No amount was added to your wallet.';
}

export async function createGcashCheckoutSession(
  input: CreateGcashCheckoutInput,
): Promise<CreateGcashCheckoutResult> {
  if (testOverride?.createGcashCheckout) {
    return testOverride.createGcashCheckout(input);
  }

  const secretKey = getSecretKey();
  if (!secretKey) {
    throw new Error(
      'GCash 1-Tap Checkout is not connected yet. Ask Admin to set PAYMONGO_SECRET_KEY in Railway Variables.',
    );
  }

  const amountCentavos = Math.round(input.amountPhp * 100);
  if (!Number.isFinite(amountCentavos) || amountCentavos < 2000) {
    throw new Error('Minimum GCash top-up amount is ₱20.00.');
  }

  const cleanBase = input.publicBaseUrl.replace(/\/+$/, '');
  const successUrl = `${cleanBase}/api/payments/paymongo/return?paymentId=${encodeURIComponent(input.paymentId)}`;
  const cancelUrl = `${cleanBase}/api/payments/paymongo/cancel?paymentId=${encodeURIComponent(input.paymentId)}`;

  const payload = {
    data: {
      attributes: {
        billing: {
          name: input.customerName || 'Tagoloan Rides Passenger',
          email: input.customerEmail || undefined,
          phone: input.customerPhone || undefined,
        },
        send_email_receipt: true,
        show_description: true,
        show_line_items: true,
        description: `Tagoloan Rides E-Wallet Top-Up (${input.receiptNumber})`,
        reference_number: input.receiptNumber,
        payment_method_types: ['gcash'],
        line_items: [
          {
            currency: 'PHP',
            amount: amountCentavos,
            name: 'Tagoloan Rides E-Wallet Top-Up',
            description: `Instant GCash wallet credit (${input.receiptNumber})`,
            quantity: 1,
          },
        ],
        metadata: {
          paymentId: input.paymentId,
          userId: input.userId,
          receiptNumber: input.receiptNumber,
          type: 'wallet_topup',
        },
        success_url: successUrl,
        cancel_url: cancelUrl,
      },
    },
  };

  const resp = await fetch('https://api.paymongo.com/v1/checkout_sessions', {
    method: 'POST',
    headers: {
      Authorization: authHeader(secretKey),
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    body: JSON.stringify(payload),
    signal: AbortSignal.timeout(15000),
  });

  const body = (await resp.json().catch(() => ({}))) as {
    data?: { id?: string; attributes?: { checkout_url?: string } };
    errors?: Array<{ detail?: string; code?: string }>;
  };

  if (!resp.ok || !body.data?.id || !body.data.attributes?.checkout_url) {
    const detail =
      body.errors?.map((e) => e.detail || e.code).filter(Boolean).join('; ') ||
      `PayMongo HTTP ${resp.status}`;
    throw new Error(`Could not start GCash Checkout: ${detail}`);
  }

  return {
    checkoutSessionId: body.data.id,
    checkoutUrl: body.data.attributes.checkout_url,
    mode: secretKey.startsWith('sk_live_') ? 'live' : 'test',
  };
}

export async function retrieveGcashCheckoutSession(
  checkoutSessionId: string,
): Promise<PayMongoSessionVerification> {
  if (testOverride?.retrieveCheckoutSession) {
    return testOverride.retrieveCheckoutSession(checkoutSessionId);
  }

  const secretKey = getSecretKey();
  if (!secretKey) {
    return {
      status: 'failed',
      failureCode: 'gateway_unconfigured',
      failureReason: 'GCash payment gateway is not configured on the server.',
    };
  }

  const resp = await fetch(
    `https://api.paymongo.com/v1/checkout_sessions/${encodeURIComponent(checkoutSessionId)}`,
    {
      method: 'GET',
      headers: {
        Authorization: authHeader(secretKey),
        Accept: 'application/json',
      },
      signal: AbortSignal.timeout(12000),
    },
  );

  const body = (await resp.json().catch(() => ({}))) as {
    data?: {
      id?: string;
      attributes?: {
        status?: string;
        payment_intent?: {
          id?: string;
          attributes?: {
            status?: string;
            amount?: number;
            last_payment_error?: {
              code?: string;
              sub_code?: string;
              failed_message?: string;
              detail?: string;
            } | null;
          };
        };
        payments?: Array<{
          id?: string;
          attributes?: {
            status?: string;
            amount?: number;
            failed_code?: string;
            failed_message?: string;
          };
        }>;
      };
    };
  };

  if (!resp.ok || !body.data?.attributes) {
    return {
      status: 'pending',
      rawStatus: `http_${resp.status}`,
    };
  }

  const attrs = body.data.attributes;
  const payments = Array.isArray(attrs.payments) ? attrs.payments : [];
  const intent = attrs.payment_intent?.attributes;

  // 1. Confirmed real paid transaction inside PayMongo payments[]
  const paidPayment = payments.find((p) => p.attributes?.status === 'paid');
  if (paidPayment) {
    const centavos = Number(paidPayment.attributes?.amount ?? intent?.amount ?? 0);
    return {
      status: 'paid',
      paidAmountPhp: Math.round((centavos / 100) * 100) / 100,
      gatewayPaymentId: paidPayment.id ?? attrs.payment_intent?.id,
      rawStatus: 'paid',
    };
  }

  // 2. Payment Intent succeeded
  if (intent?.status === 'succeeded') {
    const centavos = Number(intent.amount ?? 0);
    return {
      status: 'paid',
      paidAmountPhp: Math.round((centavos / 100) * 100) / 100,
      gatewayPaymentId: attrs.payment_intent?.id,
      rawStatus: 'succeeded',
    };
  }

  // 3. Explicit GCash failure (e.g., low balance / insufficient funds / declined)
  const failedPayment = payments.find((p) => p.attributes?.status === 'failed');
  if (failedPayment) {
    const code = failedPayment.attributes?.failed_code ?? 'payment_failed';
    const msg = failedPayment.attributes?.failed_message ?? '';
    return {
      status: 'failed',
      failureCode: code,
      failureReason: mapGcashFailureReason(code, msg),
      rawStatus: 'failed',
    };
  }

  if (intent?.last_payment_error) {
    const err = intent.last_payment_error;
    const code = err.sub_code || err.code || 'payment_failed';
    const msg = err.failed_message || err.detail || '';
    return {
      status: 'failed',
      failureCode: code,
      failureReason: mapGcashFailureReason(code, msg),
      rawStatus: intent.status ?? 'failed',
    };
  }

  // 4. Expired / cancelled checkout session
  if (attrs.status === 'expired' || attrs.status === 'cancelled') {
    return {
      status: 'cancelled',
      failureCode: attrs.status,
      failureReason: mapGcashFailureReason(attrs.status),
      rawStatus: attrs.status,
    };
  }

  return {
    status: 'pending',
    rawStatus: intent?.status || attrs.status || 'active',
  };
}

/**
 * Verifies official PayMongo HMAC-SHA256 webhook signature header:
 * `Paymongo-Signature: t=1700000000,te=<hex>,li=<hex>`
 */
export function verifyPayMongoWebhookSignature(
  rawBody: string,
  signatureHeader: string | undefined,
): boolean {
  const webhookSecret = getWebhookSecret();
  if (!webhookSecret) {
    // Allow webhook processing if secret wasn't configured yet,
    // because routes.ts ALWAYS double-checks the session directly with PayMongo API before crediting!
    return true;
  }
  if (!signatureHeader || !rawBody) return false;

  const parts = new Map<string, string>();
  for (const item of signatureHeader.split(',')) {
    const eq = item.indexOf('=');
    if (eq > 0) {
      parts.set(item.slice(0, eq).trim(), item.slice(eq + 1).trim());
    }
  }
  const timestamp = parts.get('t');
  if (!timestamp) return false;

  const expected = crypto
    .createHmac('sha256', webhookSecret)
    .update(`${timestamp}.${rawBody}`)
    .digest('hex');

  const candidates = [parts.get('li'), parts.get('te')].filter(
    (v): v is string => Boolean(v && v.length === expected.length),
  );
  const expectedBuf = Buffer.from(expected, 'hex');
  return candidates.some((cand) => {
    try {
      const candBuf = Buffer.from(cand, 'hex');
      return (
        candBuf.length === expectedBuf.length &&
        crypto.timingSafeEqual(candBuf, expectedBuf)
      );
    } catch {
      return false;
    }
  });
}

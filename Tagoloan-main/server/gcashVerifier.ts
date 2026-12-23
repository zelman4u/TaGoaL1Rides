import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import type { GcashMerchantConfig, PaymentRecord } from '../src/shared/types';
import { resolveDataDir, resolveUploadsDir } from './store';

export interface GcashVerificationInput {
  proofImageUrl: string;
  claimedAmount: number;
  claimedReferenceNumber: string;
  officialMerchant?: GcashMerchantConfig;
  existingPayments: PaymentRecord[];
}

export interface GcashVerificationResult {
  verified: boolean;
  httpStatus: number;
  method: 'auto_vision' | 'auto_ocr';
  proofImageHash?: string;
  extractedReference?: string;
  extractedAmount?: number;
  summary: string;
  reasons: string[];
}

type OcrExtractorFn = (buffer: Buffer, mimeType: string) => Promise<string>;
let customOcrExtractor: OcrExtractorFn | null = null;

/** Test hook to supply deterministic OCR text in unit tests without downloading WASM lang data. */
export function setGcashOcrExtractorForTests(fn: OcrExtractorFn | null) {
  customOcrExtractor = fn;
}

interface DecodedImage {
  buffer: Buffer;
  mimeType: 'image/jpeg' | 'image/png' | 'image/webp';
  width: number;
  height: number;
}

function detectMimeAndDimensions(buffer: Buffer): Omit<DecodedImage, 'buffer'> | null {
  if (buffer.length < 32) return null;

  // PNG: 89 50 4E 47 0D 0A 1A 0A, IHDR width@16..19 height@20..23
  if (
    buffer[0] === 0x89 &&
    buffer[1] === 0x50 &&
    buffer[2] === 0x4e &&
    buffer[3] === 0x47
  ) {
    const width = buffer.readUInt32BE(16);
    const height = buffer.readUInt32BE(20);
    return { mimeType: 'image/png', width, height };
  }

  // JPEG: FF D8 FF, scan SOF0..SOF3 / SOF5..SOF7 / SOF9..SOF11 / SOF13..SOF15
  if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
    let offset = 2;
    while (offset + 9 < buffer.length) {
      if (buffer[offset] !== 0xff) break;
      const marker = buffer[offset + 1];
      offset += 2;
      if (marker === 0xd9 || marker === 0xda) break;
      if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd8)) continue;
      const segLen = buffer.readUInt16BE(offset);
      if (segLen < 2 || offset + segLen > buffer.length) break;
      const isSof =
        (marker >= 0xc0 && marker <= 0xc3) ||
        (marker >= 0xc5 && marker <= 0xc7) ||
        (marker >= 0xc9 && marker <= 0xcb) ||
        (marker >= 0xcd && marker <= 0xcf);
      if (isSof && offset + 7 < buffer.length) {
        const height = buffer.readUInt16BE(offset + 3);
        const width = buffer.readUInt16BE(offset + 5);
        return { mimeType: 'image/jpeg', width, height };
      }
      offset += segLen;
    }
    return { mimeType: 'image/jpeg', width: 0, height: 0 };
  }

  // WebP: RIFF....WEBP
  if (
    buffer.toString('ascii', 0, 4) === 'RIFF' &&
    buffer.toString('ascii', 8, 12) === 'WEBP'
  ) {
    const chunk = buffer.toString('ascii', 12, 16);
    if (chunk === 'VP8X' && buffer.length >= 30) {
      const width = 1 + buffer.readUIntLE(24, 3);
      const height = 1 + buffer.readUIntLE(27, 3);
      return { mimeType: 'image/webp', width, height };
    }
    if (chunk === 'VP8 ' && buffer.length >= 30) {
      const width = buffer.readUInt16LE(26) & 0x3fff;
      const height = buffer.readUInt16LE(28) & 0x3fff;
      return { mimeType: 'image/webp', width, height };
    }
    if (chunk === 'VP8L' && buffer.length >= 25) {
      const bits = buffer.readUInt32LE(21);
      const width = (bits & 0x3fff) + 1;
      const height = ((bits >> 14) & 0x3fff) + 1;
      return { mimeType: 'image/webp', width, height };
    }
    return { mimeType: 'image/webp', width: 0, height: 0 };
  }

  return null;
}

function loadProofImage(proofImageUrl: string): { image?: DecodedImage; error?: string } {
  const clean = proofImageUrl.trim();
  let buffer: Buffer | null = null;

  if (clean.startsWith('/uploads/')) {
    const uploadsDir = resolveUploadsDir();
    const filename = clean.slice('/uploads/'.length);
    if (!filename || filename.includes('..') || filename.includes('/') || filename.includes('\\')) {
      return { error: 'Invalid GCash receipt file path.' };
    }
    const fullPath = path.resolve(uploadsDir, filename);
    if (!fullPath.startsWith(uploadsDir) || !fs.existsSync(fullPath)) {
      return { error: 'Uploaded GCash receipt image could not be found on the server. Please re-upload.' };
    }
    buffer = fs.readFileSync(fullPath);
  } else if (clean.startsWith('data:image/')) {
    const match = /^data:image\/(jpeg|jpg|png|webp);base64,([A-Za-z0-9+/=]+)$/i.exec(clean);
    if (!match) {
      return { error: 'GCash receipt must be a valid JPG, PNG, or WebP screenshot.' };
    }
    buffer = Buffer.from(match[2], 'base64');
  } else {
    return {
      error: 'GCash receipt must be uploaded directly from your device (external links are not accepted).',
    };
  }

  if (!buffer || buffer.length < 2000) {
    return {
      error:
        'Uploaded GCash receipt image is too small or empty. Please upload the full, uncropped GCash receipt screenshot.',
    };
  }

  const meta = detectMimeAndDimensions(buffer);
  if (!meta) {
    return {
      error: 'Uploaded file is not a valid JPG, PNG, or WebP image.',
    };
  }

  if (meta.width < 200 || meta.height < 200) {
    return {
      error: `GCash receipt resolution (${meta.width}x${meta.height}px) is too low to verify. Upload a clear, full-screen GCash receipt screenshot.`,
    };
  }

  return {
    image: {
      buffer,
      mimeType: meta.mimeType,
      width: meta.width,
      height: meta.height,
    },
  };
}

function normalizeOcrDigits(raw: string): string {
  return raw
    .replace(/[Oo]/g, '0')
    .replace(/[Il|]/g, '1')
    .replace(/[Ss]/g, '5')
    .replace(/[^\d]/g, '');
}

function extractAmountsFromText(text: string): number[] {
  const results = new Set<number>();
  // Matches formats like 100.00, 1,250.00, PHP 250, ₱ 500.00, P 150.00, Amount 100
  const decimalMatches = text.matchAll(/(?:₱|PHP|Php|P\s*\.?)?\s*(\d{1,3}(?:,\d{3})+|\d{2,5})\.(\d{2})\b/g);
  for (const m of decimalMatches) {
    const num = Number(`${m[1].replace(/,/g, '')}.${m[2]}`);
    if (Number.isFinite(num) && num >= 1 && num <= 50000) {
      results.add(Math.round(num * 100) / 100);
    }
  }
  // Matches currency-prefixed whole numbers like ₱100 or PHP 250 or Amount: 500
  const prefixedMatches = text.matchAll(/(?:₱|PHP|Php|Amount|Total(?:\s+Amount)?(?:\s+Sent)?)\s*[:\-]?\s*(?:PHP|Php|₱|P)?\s*(\d{1,3}(?:,\d{3})+|\d{2,5})(?:\.(\d{2}))?\b/gi);
  for (const m of prefixedMatches) {
    const num = Number(`${m[1].replace(/,/g, '')}.${m[2] ?? '00'}`);
    if (Number.isFinite(num) && num >= 1 && num <= 50000) {
      results.add(Math.round(num * 100) / 100);
    }
  }
  return Array.from(results);
}

function textMatchesReference(text: string, claimedRef: string): boolean {
  const cleanRef = claimedRef.replace(/\s+/g, '');
  if (!cleanRef) return false;

  // 1. Direct stripped digit stream check (handles spaced GCash refs like "9012 345 678901")
  const digitsOnly = text.replace(/[^\d]/g, '');
  if (digitsOnly.includes(cleanRef)) return true;

  // 2. Per-line OCR-tolerant digit check (handles O->0 / I->1 OCR noise on ref lines)
  for (const line of text.split(/\r?\n/)) {
    const norm = normalizeOcrDigits(line);
    if (norm.includes(cleanRef)) return true;
  }

  return false;
}

function textMatchesMerchant(text: string, merchant?: GcashMerchantConfig): boolean {
  if (!merchant) return true;
  const rawMobile = (merchant.mobileNumber ?? '').replace(/[^\d]/g, '');
  const rawName = (merchant.accountName ?? '').trim();
  // If admin hasn't configured an official receiving GCash number yet, do not falsely fail recipient check
  if (!rawMobile && !rawName) return true;

  const lower = text.toLowerCase();
  const digitsOnly = text.replace(/[^\d]/g, '');

  if (rawMobile.length >= 10) {
    const last10 = rawMobile.slice(-10); // e.g. 9171234567
    const local11 = rawMobile.length === 11 ? rawMobile : `0${last10}`;
    const last4 = last10.slice(-4); // e.g. 4567
    const prefix3 = last10.slice(0, 3); // e.g. 917

    if (digitsOnly.includes(last10) || digitsOnly.includes(local11)) {
      return true;
    }
    // GCash masks middle digits on receipts like "+63 917 ••• 4567" or "0917***4567"
    const maskedRegex = new RegExp(
      `(?:0|\\+?63)\\s*${prefix3}[\\s\\*•xX\\-·]{1,8}${last4}`,
    );
    if (maskedRegex.test(text)) {
      return true;
    }
    // Also allow prefix3 + last4 appearing on the same line
    for (const line of text.split(/\r?\n/)) {
      const ld = line.replace(/[^\d]/g, '');
      if (ld.includes(prefix3) && ld.endsWith(last4)) {
        return true;
      }
    }
  }

  // Fallback: check configured merchant account name tokens (ignoring generic words)
  if (rawName) {
    const tokens = rawName
      .toLowerCase()
      .split(/\s+/)
      .filter((t) => t.length >= 4 && !['official', 'gcash', 'account'].includes(t));
    if (tokens.length > 0 && tokens.some((t) => lower.includes(t))) {
      return true;
    }
  }

  return false;
}

function evaluateExtractedReceiptText(
  text: string,
  input: GcashVerificationInput,
  proofImageHash: string,
): GcashVerificationResult {
  const lower = text.toLowerCase();
  const reasons: string[] = [];

  // 1. Reject failed, pending, or unsubmitted preview screens
  const negativeSignals = [
    'transaction failed',
    'payment failed',
    'unsuccessful',
    'insufficient balance',
    'request money',
    'you are about to send',
    'tap to confirm',
    'slide to send',
  ];
  const hitNegative = negativeSignals.find((sig) => lower.includes(sig));
  if (hitNegative) {
    reasons.push(
      `Receipt appears to be incomplete or failed ("${hitNegative}"). Only completed GCash transfers are accepted.`,
    );
  }

  // 2. Authentic GCash receipt signals (must match at least 2 distinct receipt indicators)
  const gcashSignals = [
    /\bgcash\b/i,
    /express\s*send/i,
    /successfully\s*sent|sent\s*via\s*gcash|money\s*sent|payment\s*successful/i,
    /\bref(?:erence)?\s*(?:no\.?|number|#)?/i,
    /total\s*amount\s*sent|amount\s*sent|\bamount\b/i,
    /instapay|pay\s*qr|send\s*money/i,
  ];
  const matchedSignals = gcashSignals.filter((re) => re.test(text)).length;
  if (matchedSignals < 2) {
    reasons.push(
      'Uploaded image could not be verified as an authentic completed GCash transfer receipt. Please upload a clear, full-screen GCash receipt screenshot.',
    );
  }

  // 3. Reference Number MUST appear on the receipt
  const cleanRef = input.claimedReferenceNumber.replace(/\s+/g, '');
  const refFound = textMatchesReference(text, cleanRef);
  if (!refFound) {
    reasons.push(
      `GCash Reference Number "${cleanRef}" was not found on the uploaded receipt image.`,
    );
  }

  // 4. Claimed Peso Amount MUST appear on the receipt (within ₱0.01)
  const extractedAmounts = extractAmountsFromText(text);
  const matchedAmount = extractedAmounts.find(
    (a) => Math.abs(a - input.claimedAmount) <= 0.01,
  );
  if (matchedAmount === undefined) {
    reasons.push(
      `Claimed amount ₱${input.claimedAmount.toFixed(2)} does not match any amount printed on the GCash receipt.`,
    );
  }

  // 5. Official Receiving GCash Account match (when configured by Admin)
  if (!textMatchesMerchant(text, input.officialMerchant)) {
    reasons.push(
      `Recipient on the GCash receipt does not match the official Tagoloan Rides GCash account (${input.officialMerchant?.mobileNumber || input.officialMerchant?.accountName}).`,
    );
  }

  if (reasons.length > 0) {
    return {
      verified: false,
      httpStatus: 422,
      method: 'auto_ocr',
      proofImageHash,
      extractedReference: refFound ? cleanRef : undefined,
      extractedAmount: matchedAmount,
      summary: `Automated GCash receipt scan rejected (${reasons.length} issue${reasons.length > 1 ? 's' : ''}).`,
      reasons,
    };
  }

  return {
    verified: true,
    httpStatus: 200,
    method: 'auto_ocr',
    proofImageHash,
    extractedReference: cleanRef,
    extractedAmount: matchedAmount ?? input.claimedAmount,
    summary: `Automatically verified GCash receipt (Ref #${cleanRef}, ₱${input.claimedAmount.toFixed(2)}) via real-time OCR scan.`,
    reasons: [],
  };
}

async function runGeminiVisionVerification(
  image: DecodedImage,
  input: GcashVerificationInput,
  proofImageHash: string,
  apiKey: string,
): Promise<GcashVerificationResult | null> {
  try {
    const prompt = [
      'You are a strict financial fraud & receipt verification auditor for Tagoloan Rides (Philippines).',
      'Inspect this uploaded image and determine if it is an authentic, completed GCash Express Send / Pay QR money transfer receipt screenshot.',
      'Return ONLY a single valid JSON object with these exact keys:',
      '{',
      '  "isAuthenticGcashReceipt": boolean,',
      '  "isSuccessfulTransfer": boolean,',
      '  "extractedReferenceNumber": string,',
      '  "extractedAmountPhp": number,',
      '  "extractedRecipientNumber": string,',
      '  "extractedRecipientName": string,',
      '  "tamperFlags": string[],',
      '  "summary": string',
      '}',
      'Rules:',
      '- Set isAuthenticGcashReceipt=false if it is a selfie, random photo, blank image, non-GCash screen, confirmation preview before sending, or visibly edited/photoshopped.',
      '- Set isSuccessfulTransfer=false if status is failed, pending, cancelled, or request money.',
      '- extractedReferenceNumber must contain ONLY digits extracted from the receipt Ref No.',
      '- extractedAmountPhp must be the exact numeric Philippine Peso amount sent.',
    ].join('\n');

    const resp = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${encodeURIComponent(apiKey)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              parts: [
                { text: prompt },
                {
                  inlineData: {
                    mimeType: image.mimeType,
                    data: image.buffer.toString('base64'),
                  },
                },
              ],
            },
          ],
          generationConfig: {
            responseMimeType: 'application/json',
            temperature: 0,
          },
        }),
        signal: AbortSignal.timeout(15000),
      },
    );
    if (!resp.ok) return null;
    const data = (await resp.json()) as {
      candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
    };
    const rawJson = data.candidates?.[0]?.content?.parts?.[0]?.text;
    if (!rawJson) return null;
    const parsed = JSON.parse(rawJson) as {
      isAuthenticGcashReceipt?: boolean;
      isSuccessfulTransfer?: boolean;
      extractedReferenceNumber?: string;
      extractedAmountPhp?: number;
      extractedRecipientNumber?: string;
      extractedRecipientName?: string;
      tamperFlags?: string[];
      summary?: string;
    };

    const reasons: string[] = [];
    const cleanClaimedRef = input.claimedReferenceNumber.replace(/\s+/g, '');
    const extractedRef = String(parsed.extractedReferenceNumber ?? '').replace(/[^\d]/g, '');
    const extractedAmt = Number(parsed.extractedAmountPhp ?? 0);

    if (!parsed.isAuthenticGcashReceipt) {
      reasons.push('Image is not an authentic GCash receipt screenshot.');
    }
    if (!parsed.isSuccessfulTransfer) {
      reasons.push('GCash transfer status is not marked as completed/sent.');
    }
    if (Array.isArray(parsed.tamperFlags) && parsed.tamperFlags.length > 0) {
      reasons.push(`Possible receipt tampering detected: ${parsed.tamperFlags.join(', ')}`);
    }
    if (!extractedRef || extractedRef !== cleanClaimedRef) {
      reasons.push(
        `GCash Reference Number mismatch: receipt shows "${extractedRef || 'unreadable'}" but you entered "${cleanClaimedRef}".`,
      );
    }
    if (!Number.isFinite(extractedAmt) || Math.abs(extractedAmt - input.claimedAmount) > 0.01) {
      reasons.push(
        `Amount mismatch: receipt shows ₱${Number.isFinite(extractedAmt) ? extractedAmt.toFixed(2) : '0.00'} but you entered ₱${input.claimedAmount.toFixed(2)}.`,
      );
    }
    const recipientText = `${parsed.extractedRecipientNumber ?? ''} ${parsed.extractedRecipientName ?? ''}`;
    if (!textMatchesMerchant(recipientText, input.officialMerchant)) {
      reasons.push(
        `Recipient on receipt ("${recipientText.trim() || 'unknown'}") does not match the official Tagoloan Rides GCash account.`,
      );
    }

    if (reasons.length > 0) {
      return {
        verified: false,
        httpStatus: 422,
        method: 'auto_vision',
        proofImageHash,
        extractedReference: extractedRef || undefined,
        extractedAmount: Number.isFinite(extractedAmt) ? extractedAmt : undefined,
        summary: parsed.summary || 'Automated GCash Vision scan rejected the receipt.',
        reasons,
      };
    }

    return {
      verified: true,
      httpStatus: 200,
      method: 'auto_vision',
      proofImageHash,
      extractedReference: extractedRef,
      extractedAmount: extractedAmt,
      summary:
        parsed.summary ||
        `Automatically verified authentic GCash receipt (Ref #${extractedRef}, ₱${extractedAmt.toFixed(2)}).`,
      reasons: [],
    };
  } catch {
    // Fall back to self-hosted Tesseract OCR if Vision API is unreachable
    return null;
  }
}

async function runTesseractOcr(buffer: Buffer): Promise<string> {
  const { createWorker } = await import('tesseract.js');
  const cacheDir = path.resolve(resolveDataDir(), 'ocr-cache');
  if (!fs.existsSync(cacheDir)) {
    fs.mkdirSync(cacheDir, { recursive: true });
  }
  const worker = await createWorker('eng', 1, {
    cachePath: cacheDir,
    logger: () => {},
  });
  try {
    const result = await worker.recognize(buffer);
    return result?.data?.text ?? '';
  } finally {
    await worker.terminate();
  }
}

/**
 * Thoroughly scans and verifies a real-money GCash top-up receipt automatically
 * in real time — zero manual Admin confirmation required.
 *
 * Guarantees:
 * 1. Validates actual uploaded image bytes & minimum resolution.
 * 2. Blocks reused/duplicate receipt screenshots via SHA-256 hash replay protection.
 * 3. Blocks reused/duplicate GCash Reference Numbers.
 * 4. Runs deep receipt inspection (Gemini Vision if GEMINI_API_KEY is configured,
 *    otherwise 100% free self-hosted Tesseract.js OCR) verifying authentic GCash
 *    receipt markers, exact Reference Number, exact Peso amount, and official
 *    Tagoloan Rides GCash recipient account.
 */
export async function verifyGcashReceiptProof(
  input: GcashVerificationInput,
): Promise<GcashVerificationResult> {
  const cleanRef = input.claimedReferenceNumber.replace(/\s+/g, '').trim();

  // 1. Duplicate Reference Number check (before expensive OCR)
  const duplicateRef = input.existingPayments.find(
    (p) =>
      p.type === 'wallet_topup' &&
      p.status !== 'rejected' &&
      (p.gcashReferenceNumber ?? '').replace(/\s+/g, '') === cleanRef,
  );
  if (duplicateRef) {
    return {
      verified: false,
      httpStatus: 409,
      method: 'auto_ocr',
      summary: 'Duplicate GCash Reference Number blocked.',
      reasons: [
        'This GCash Reference Number has already been credited. Each real GCash transfer can only be used once.',
      ],
    };
  }

  // 2. Load & inspect real image bytes + dimensions
  const loaded = loadProofImage(input.proofImageUrl);
  if (!loaded.image) {
    return {
      verified: false,
      httpStatus: 422,
      method: 'auto_ocr',
      summary: loaded.error ?? 'Invalid receipt image.',
      reasons: [loaded.error ?? 'Invalid GCash receipt image.'],
    };
  }
  const image = loaded.image;

  // 3. SHA-256 anti-replay check (blocks re-uploading the same screenshot)
  const proofImageHash = crypto
    .createHash('sha256')
    .update(image.buffer)
    .digest('hex');
  const duplicateImage = input.existingPayments.find(
    (p) =>
      p.type === 'wallet_topup' &&
      p.status !== 'rejected' &&
      p.proofImageHash === proofImageHash,
  );
  if (duplicateImage) {
    return {
      verified: false,
      httpStatus: 409,
      method: 'auto_ocr',
      proofImageHash,
      summary: 'Duplicate GCash receipt screenshot blocked.',
      reasons: [
        'This exact GCash receipt screenshot has already been used for a previous top-up.',
      ],
    };
  }

  // 4. Prefer Gemini Vision when GEMINI_API_KEY is configured (and not running custom OCR test hook)
  const geminiKey = (process.env.GEMINI_API_KEY ?? '').trim();
  if (geminiKey && !customOcrExtractor) {
    const visionResult = await runGeminiVisionVerification(
      image,
      input,
      proofImageHash,
      geminiKey,
    );
    if (visionResult) {
      return visionResult;
    }
  }

  // 5. Free self-hosted Tesseract.js OCR scan (zero API keys, zero Admin wait)
  try {
    const text = customOcrExtractor
      ? await customOcrExtractor(image.buffer, image.mimeType)
      : await runTesseractOcr(image.buffer);
    return evaluateExtractedReceiptText(text, input, proofImageHash);
  } catch (err) {
    return {
      verified: false,
      httpStatus: 422,
      method: 'auto_ocr',
      proofImageHash,
      summary: 'Automated GCash OCR scanner could not read the receipt image.',
      reasons: [
        `Could not read text from the uploaded GCash receipt (${err instanceof Error ? err.message : 'unreadable image'}). Please upload a sharper, uncropped GCash screenshot.`,
      ],
    };
  }
}

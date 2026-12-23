import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import type { Request, Response, NextFunction } from 'express';
import type { PublicUser, User, UserRole } from '../src/shared/types';

function loadOrCreatePersistentSecret(): string {
  const fromEnv = process.env.SESSION_SECRET?.trim();
  if (fromEnv && fromEnv.length >= 16) {
    return fromEnv;
  }
  try {
    const dataDir =
      process.env.RAILWAY_VOLUME_MOUNT_PATH?.trim() ||
      process.env.DATA_DIR?.trim() ||
      path.resolve(process.cwd(), 'data');
    if (!fs.existsSync(dataDir)) {
      fs.mkdirSync(dataDir, { recursive: true });
    }
    const keyPath = path.join(dataDir, 'session-secret.key');
    if (fs.existsSync(keyPath)) {
      const existing = fs.readFileSync(keyPath, 'utf8').trim();
      if (existing.length >= 32) return existing;
    }
    const generated = crypto.randomBytes(32).toString('hex');
    fs.writeFileSync(keyPath, generated, { encoding: 'utf8', mode: 0o600 });
    return generated;
  } catch {
    return crypto.randomBytes(32).toString('hex');
  }
}

export function getRuntimeSecret(): string {
  return RUNTIME_SECRET;
}

const RUNTIME_SECRET = loadOrCreatePersistentSecret();

export interface TokenPayload {
  sub: string;
  role: UserRole;
  exp: number;
}

export type OtpPurpose = 'login' | 'verify' | 'reset' | 'verify_email' | 'login_2fa';

export interface OtpChallengeTokenPayload {
  kind: 'otp_challenge';
  sub: string;
  purpose: 'verify_email' | 'login_2fa';
  exp: number;
}

export function signChallengeToken(
  userId: string,
  purpose: 'verify_email' | 'login_2fa',
  ttlSeconds = 60 * 5,
): string {
  const payload: OtpChallengeTokenPayload = {
    kind: 'otp_challenge',
    sub: userId,
    purpose,
    exp: Math.floor(Date.now() / 1000) + ttlSeconds,
  };
  const encoded = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const sig = crypto
    .createHmac('sha256', RUNTIME_SECRET)
    .update(`challenge:${encoded}`)
    .digest('base64url');
  return `${encoded}.${sig}`;
}

export function verifyChallengeToken(token: string): OtpChallengeTokenPayload | null {
  try {
    const parts = token.split('.');
    if (parts.length !== 2) return null;
    const [encoded, sig] = parts;
    const expectedSig = crypto
      .createHmac('sha256', RUNTIME_SECRET)
      .update(`challenge:${encoded}`)
      .digest('base64url');
    const a = Buffer.from(sig);
    const b = Buffer.from(expectedSig);
    if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
    const payload = JSON.parse(
      Buffer.from(encoded, 'base64url').toString('utf8'),
    ) as OtpChallengeTokenPayload;
    if (
      payload.kind !== 'otp_challenge' ||
      !payload.sub ||
      (payload.purpose !== 'verify_email' && payload.purpose !== 'login_2fa') ||
      !payload.exp
    ) {
      return null;
    }
    if (payload.exp < Math.floor(Date.now() / 1000)) return null;
    return payload;
  } catch {
    return null;
  }
}

export function hashPassword(password: string): string {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

export function verifyPassword(password: string, storedHash: string): boolean {
  const parts = storedHash.split(':');
  if (parts.length !== 2) return false;
  const [salt, keyHex] = parts;
  if (!salt || !keyHex) return false;
  const expected = Buffer.from(keyHex, 'hex');
  const actual = crypto.scryptSync(password, salt, 64);
  if (expected.length !== actual.length) return false;
  return crypto.timingSafeEqual(expected, actual);
}

export function signToken(userId: string, role: UserRole, ttlSeconds = 60 * 60 * 24 * 7): string {
  const payload: TokenPayload = {
    sub: userId,
    role,
    exp: Math.floor(Date.now() / 1000) + ttlSeconds,
  };
  const encoded = Buffer.from(JSON.stringify(payload)).toString('base64url');
  const sig = crypto
    .createHmac('sha256', RUNTIME_SECRET)
    .update(encoded)
    .digest('base64url');
  return `${encoded}.${sig}`;
}

export function verifyToken(token: string): TokenPayload | null {
  try {
    const parts = token.split('.');
    if (parts.length !== 2) return null;
    const [encoded, sig] = parts;
    const expectedSig = crypto
      .createHmac('sha256', RUNTIME_SECRET)
      .update(encoded)
      .digest('base64url');
    const a = Buffer.from(sig);
    const b = Buffer.from(expectedSig);
    if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
      return null;
    }
    const payload = JSON.parse(
      Buffer.from(encoded, 'base64url').toString('utf8'),
    ) as TokenPayload;
    if (!payload.sub || !payload.role || !payload.exp) return null;
    if (payload.exp < Math.floor(Date.now() / 1000)) return null;
    return payload;
  } catch {
    return null;
  }
}

export function toPublicUser(user: User): PublicUser {
  return {
    id: user.id,
    role: user.role,
    fullName: user.fullName,
    email: user.email,
    phone: user.phone,
    avatarUrl: user.avatarUrl,
    status: user.status,
    verified: user.verified,
    emailVerified: user.emailVerified ?? true,
    twoFactorEnabled: user.twoFactorEnabled ?? false,
    permissions: user.permissions,
    createdAt: user.createdAt,
  };
}

export interface AuthedRequest extends Request {
  auth?: {
    userId: string;
    role: UserRole;
  };
}

export function extractBearerToken(req: Request): string | null {
  const header = req.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) return null;
  return header.slice('Bearer '.length).trim();
}

export function createRateLimiter(maxRequests: number, windowMs: number) {
  const hits = new Map<string, number[]>();
  return (req: Request, res: Response, next: NextFunction) => {
    const key = req.ip || req.socket.remoteAddress || 'unknown';
    const now = Date.now();
    const recent = (hits.get(key) ?? []).filter((t) => now - t < windowMs);
    if (recent.length >= maxRequests) {
      res.status(429).json({ error: 'Too many requests. Please wait a moment and try again.' });
      return;
    }
    recent.push(now);
    hits.set(key, recent);
    next();
  };
}

export interface OtpChallenge {
  identifier: string;
  codeHash: string;
  purpose: OtpPurpose;
  issuedAt: number;
  expiresAt: number;
  attempts: number;
}

export class OtpStore {
  private challenges = new Map<string, OtpChallenge>();
  private readonly cooldownMs = 30 * 1000;

  private hashCode(code: string): string {
    return crypto.createHash('sha256').update(`${RUNTIME_SECRET}:${code.trim()}`).digest('hex');
  }

  cooldownRemainingSec(identifier: string, purpose: OtpPurpose): number {
    const key = `${purpose}:${identifier.toLowerCase()}`;
    const entry = this.challenges.get(key);
    if (!entry) return 0;
    const elapsed = Date.now() - entry.issuedAt;
    if (elapsed >= this.cooldownMs) return 0;
    return Math.ceil((this.cooldownMs - elapsed) / 1000);
  }

  issue(identifier: string, purpose: OtpPurpose): string {
    const code = String(crypto.randomInt(100000, 1000000));
    const now = Date.now();
    this.challenges.set(`${purpose}:${identifier.toLowerCase()}`, {
      identifier: identifier.toLowerCase(),
      codeHash: this.hashCode(code),
      purpose,
      issuedAt: now,
      expiresAt: now + 5 * 60 * 1000,
      attempts: 0,
    });
    return code;
  }

  verify(identifier: string, purpose: OtpPurpose, code: string): boolean {
    const key = `${purpose}:${identifier.toLowerCase()}`;
    const entry = this.challenges.get(key);
    if (!entry) return false;
    if (Date.now() > entry.expiresAt) {
      this.challenges.delete(key);
      return false;
    }
    entry.attempts += 1;
    if (entry.attempts > 5) {
      this.challenges.delete(key);
      return false;
    }
    const a = Buffer.from(entry.codeHash, 'hex');
    const b = Buffer.from(this.hashCode(code), 'hex');
    if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) {
      return false;
    }
    this.challenges.delete(key);
    return true;
  }
}

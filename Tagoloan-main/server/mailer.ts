import fs from 'node:fs';
import path from 'node:path';
import nodemailer from 'nodemailer';
import { resolveDataDir } from './store';

export interface EmailSendResult {
  delivered: boolean;
  channel: 'smtp' | 'https_api' | 'local_outbox';
  messageId: string;
  recipient: string;
  error?: string;
}

export interface OutboxEmailRecord {
  id: string;
  to: string;
  subject: string;
  text: string;
  html: string;
  channel: 'smtp' | 'https_api' | 'local_outbox';
  createdAt: string;
}

export function maskEmailAddress(email: string): string {
  const clean = email.trim();
  const atIdx = clean.indexOf('@');
  if (atIdx <= 1) return clean;
  const local = clean.slice(0, atIdx);
  const domain = clean.slice(atIdx + 1);
  const visible = local.length <= 2 ? local[0] : local.slice(0, 2);
  return `${visible}${'*'.repeat(Math.max(2, local.length - visible.length))}@${domain}`;
}

export class MailerService {
  private transporter: nodemailer.Transporter | null = null;
  private smtpConfigured = false;
  private resendApiKey = '';
  private brevoApiKey = '';
  private fromAddress: string;
  private outboxPath: string;

  constructor(outboxPath = path.resolve(resolveDataDir(), 'email-outbox.json')) {
    this.outboxPath = outboxPath;
    const host = (process.env.SMTP_HOST ?? '').trim();
    const port = Number(process.env.SMTP_PORT ?? 587);
    const user = (process.env.SMTP_USER ?? '').trim();
    const pass = (process.env.SMTP_PASS ?? '').trim();
    const secure = process.env.SMTP_SECURE === 'true' || port === 465;

    this.resendApiKey = (process.env.RESEND_API_KEY ?? '').trim();
    this.brevoApiKey = (process.env.BREVO_API_KEY ?? '').trim();

    this.fromAddress =
      (process.env.SMTP_FROM ?? '').trim().replace(/^["']|["']$/g, '') ||
      (user
        ? `Tagoloan Ride Security <${user}>`
        : 'Tagoloan Ride Security <onboarding@resend.dev>');

    if (host && user && pass) {
      this.smtpConfigured = true;
      this.transporter = nodemailer.createTransport({
        host,
        port,
        secure,
        auth: { user, pass },
        connectionTimeout: 8000,
        greetingTimeout: 6000,
        socketTimeout: 9000,
      });
    }
  }

  isSmtpConfigured(): boolean {
    return Boolean(this.resendApiKey || this.brevoApiKey || this.smtpConfigured);
  }

  getStatusSummary() {
    const provider = this.resendApiKey
      ? 'resend_https'
      : this.brevoApiKey
        ? 'brevo_https'
        : this.smtpConfigured
          ? 'smtp'
          : 'local_outbox';
    return {
      smtpConfigured: this.isSmtpConfigured(),
      provider,
      smtpHost: this.smtpConfigured ? (process.env.SMTP_HOST ?? '').trim() : null,
      fromAddress: this.fromAddress,
      mode: this.isSmtpConfigured() ? 'live_email' : 'local_outbox',
      requireLoginOtpEnv: process.env.REQUIRE_LOGIN_OTP === 'true',
    };
  }

  private recordLocalOutbox(record: OutboxEmailRecord) {
    try {
      const dir = path.dirname(this.outboxPath);
      if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
      let list: OutboxEmailRecord[] = [];
      if (fs.existsSync(this.outboxPath)) {
        const parsed = JSON.parse(fs.readFileSync(this.outboxPath, 'utf8'));
        if (Array.isArray(parsed)) list = parsed;
      }
      list.unshift(record);
      if (list.length > 100) list = list.slice(0, 100);
      fs.writeFileSync(this.outboxPath, JSON.stringify(list, null, 2), 'utf8');
    } catch {
      // Non-fatal local audit write
    }
  }

  async sendEmail(input: {
    to: string;
    subject: string;
    text: string;
    html: string;
  }): Promise<EmailSendResult> {
    const recipient = input.to.trim().toLowerCase();
    const nowIso = new Date().toISOString();

    // 1. Resend HTTPS API (Port 443 — works on ALL Railway plans including Free/Trial)
    if (this.resendApiKey) {
      try {
        const resp = await fetch('https://api.resend.com/emails', {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${this.resendApiKey}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            from: this.fromAddress,
            to: [recipient],
            subject: input.subject,
            text: input.text,
            html: input.html,
          }),
          signal: AbortSignal.timeout(9000),
        });
        const data = (await resp.json().catch(() => ({}))) as { id?: string; message?: string };
        if (resp.ok) {
          return {
            delivered: true,
            channel: 'https_api',
            messageId: data.id || `resend_${Date.now()}`,
            recipient,
          };
        }
        console.error('[Mailer] Resend API error:', resp.status, data);
      } catch (err) {
        console.error('[Mailer] Resend HTTPS exception:', err);
      }
    }

    // 2. Brevo HTTPS API (Port 443 — works on ALL Railway plans including Free/Trial)
    if (this.brevoApiKey) {
      try {
        const emailMatch = /<([^>]+)>/.exec(this.fromAddress);
        const senderEmail = emailMatch ? emailMatch[1].trim() : this.fromAddress;
        const senderName = emailMatch
          ? this.fromAddress.replace(emailMatch[0], '').trim() || 'Tagoloan Ride Security'
          : 'Tagoloan Ride Security';
        const resp = await fetch('https://api.brevo.com/v3/smtp/email', {
          method: 'POST',
          headers: {
            'api-key': this.brevoApiKey,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            sender: { name: senderName, email: senderEmail },
            to: [{ email: recipient }],
            subject: input.subject,
            textContent: input.text,
            htmlContent: input.html,
          }),
          signal: AbortSignal.timeout(9000),
        });
        const data = (await resp.json().catch(() => ({}))) as { messageId?: string; message?: string };
        if (resp.ok) {
          return {
            delivered: true,
            channel: 'https_api',
            messageId: data.messageId || `brevo_${Date.now()}`,
            recipient,
          };
        }
        console.error('[Mailer] Brevo API error:', resp.status, data);
      } catch (err) {
        console.error('[Mailer] Brevo HTTPS exception:', err);
      }
    }

    // 3. Direct SMTP (Gmail / Custom SMTP — works on local + Railway Hobby/Pro)
    if (this.smtpConfigured && this.transporter) {
      try {
        const info = await this.transporter.sendMail({
          from: this.fromAddress,
          to: recipient,
          subject: input.subject,
          text: input.text,
          html: input.html,
        });
        return {
          delivered: true,
          channel: 'smtp',
          messageId: info.messageId || `smtp_${Date.now()}`,
          recipient,
        };
      } catch (err) {
        const errMsg = err instanceof Error ? err.message : 'SMTP delivery failed';
        console.error('[Mailer] SMTP delivery failed:', errMsg);
        const fallbackId = `outbox_err_${Date.now()}`;
        this.recordLocalOutbox({
          id: fallbackId,
          to: recipient,
          subject: input.subject,
          text: input.text,
          html: input.html,
          channel: 'local_outbox',
          createdAt: nowIso,
        });
        return {
          delivered: false,
          channel: 'local_outbox',
          messageId: fallbackId,
          recipient,
          error: errMsg,
        };
      }
    }

    // Local development outbox mode when email credentials are not configured yet
    const localId = `local_mail_${Date.now()}`;
    this.recordLocalOutbox({
      id: localId,
      to: recipient,
      subject: input.subject,
      text: input.text,
      html: input.html,
      channel: 'local_outbox',
      createdAt: nowIso,
    });
    return {
      delivered: true,
      channel: 'local_outbox',
      messageId: localId,
      recipient,
    };
  }

  async sendOtpEmail(input: {
    to: string;
    fullName: string;
    code: string;
    purpose: 'verify_email' | 'login_2fa' | 'reset';
  }): Promise<EmailSendResult> {
    const titles: Record<typeof input.purpose, { subject: string; heading: string; intro: string }> = {
      verify_email: {
        subject: `${input.code} is your Tagoloan Ride Email Verification Code`,
        heading: 'Verify Your Email Address',
        intro: 'Welcome to Tagoloan Ride! Enter this 6-digit code to verify your email and activate account security.',
      },
      login_2fa: {
        subject: `${input.code} is your Tagoloan Ride Sign-In Security Code`,
        heading: 'Two-Factor Sign-In Verification',
        intro: 'A sign-in attempt with your password requires email verification. Enter this 6-digit code to continue.',
      },
      reset: {
        subject: `${input.code} is your Tagoloan Ride Password Reset Code`,
        heading: 'Reset Your Password',
        intro: 'Use this 6-digit verification code to reset your Tagoloan Ride password.',
      },
    };
    const meta = titles[input.purpose];
    const safeName = input.fullName.trim() || 'Tagoloan Ride User';

    const text = [
      `Hi ${safeName},`,
      '',
      meta.intro,
      '',
      `Your 6-digit OTP code: ${input.code}`,
      'This code expires in 5 minutes and can only be used once.',
      '',
      'Security Warning: Never share this code with anyone, including riders, passengers, or staff.',
      'If you did not request this code, ignore this email or change your password immediately.',
      '',
      '— Tagoloan Ride Security Team',
    ].join('\n');

    const html = `
      <div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;padding:24px;background:#f8fafc;border-radius:16px;">
        <div style="background:#0f172a;color:#ffffff;padding:18px 22px;border-radius:12px;">
          <h2 style="margin:0;font-size:18px;">Tagoloan Ride · Account Security</h2>
        </div>
        <div style="background:#ffffff;padding:22px;border-radius:12px;margin-top:14px;border:1px solid #e2e8f0;">
          <h3 style="margin:0 0 8px 0;color:#0f172a;">${meta.heading}</h3>
          <p style="color:#475569;font-size:14px;line-height:1.5;">Hi <strong>${safeName}</strong>, ${meta.intro}</p>
          <div style="margin:20px 0;padding:16px;text-align:center;background:#eff6ff;border:1px dashed #2563eb;border-radius:12px;">
            <span style="font-family:monospace;font-size:30px;font-weight:800;letter-spacing:8px;color:#1d4ed8;">${input.code}</span>
          </div>
          <p style="color:#64748b;font-size:12px;">Expires in <strong>5 minutes</strong>. Maximum 5 attempts.</p>
          <p style="color:#be123c;font-size:12px;font-weight:700;">Never share this OTP code with anyone.</p>
        </div>
      </div>
    `;

    return this.sendEmail({
      to: input.to,
      subject: meta.subject,
      text,
      html,
    });
  }

  async sendSecurityAlertEmail(input: {
    to: string;
    fullName: string;
    eventTitle: string;
    details: string;
  }): Promise<EmailSendResult> {
    const safeName = input.fullName.trim() || 'Tagoloan Ride User';
    const text = `Hi ${safeName},\n\n${input.eventTitle}\n${input.details}\n\nIf you did not perform this action, contact Tagoloan Ride Support immediately.\n\n— Tagoloan Ride Security`;
    const html = `
      <div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;padding:20px;background:#f8fafc;border-radius:14px;">
        <h3 style="color:#0f172a;margin:0 0 8px 0;">${input.eventTitle}</h3>
        <p style="color:#475569;font-size:14px;">Hi <strong>${safeName}</strong>,</p>
        <p style="color:#334155;font-size:14px;">${input.details}</p>
        <p style="color:#64748b;font-size:12px;">If you did not perform this action, please reset your password immediately.</p>
      </div>
    `;
    return this.sendEmail({
      to: input.to,
      subject: `Tagoloan Ride Security Notice: ${input.eventTitle}`,
      text,
      html,
    });
  }
}

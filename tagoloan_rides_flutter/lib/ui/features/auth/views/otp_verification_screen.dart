import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/modern_ui.dart';

/// Standalone Email OTP Verification Screen — strictly OUTSIDE the Login page.
/// Shown only AFTER passing Step 1 (Password Sign-In with 2FA or New Account Registration).
class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.api,
    required this.challenge,
    required this.onVerified,
  });

  final ApiClient api;
  final OtpChallengeResponse challenge;
  final ValueChanged<AuthSession> onVerified;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _codeCtrl = TextEditingController();
  late OtpChallengeResponse _challenge;
  bool _verifying = false;
  bool _resending = false;
  int _cooldownSec = 0;
  String? _error;
  String? _notice;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _challenge = widget.challenge;
    _notice = _challenge.message;
    _startCooldown(_challenge.resendCooldownSec);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSec = seconds);
    if (seconds <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldownSec <= 1) {
        t.cancel();
        setState(() => _cooldownSec = 0);
      } else {
        setState(() => _cooldownSec -= 1);
      }
    });
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Please enter the 6-digit verification code.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final session = await widget.api.verifyChallengeOtp(
        challengeToken: _challenge.challengeToken,
        code: code,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onVerified(session);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    if (_cooldownSec > 0 || _resending) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final next = await widget.api.resendChallengeOtp(
        _challenge.challengeToken,
      );
      if (!mounted) return;
      setState(() {
        _challenge = next;
        _notice = next.message;
      });
      _startCooldown(next.resendCooldownSec);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = AppResponsive.isCompactPhone(context);
    final isEmailVerify = _challenge.purpose == 'verify_email';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEmailVerify ? 'Verify Your Email' : 'Two-Factor Verification',
          style: AppTheme.displayStyle(fontSize: 17),
        ),
      ),
      body: ResponsivePortalBody(
        maxWidth: 480,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 14 : 22),
          child: GlassCard(
            padding: EdgeInsets.all(compact ? 16 : 24),
            borderRadius: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      gradient: BrandColors.primaryGradient,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      isEmailVerify
                          ? Icons.mark_email_read_rounded
                          : Icons.verified_user_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isEmailVerify
                      ? 'Confirm Your Email Address'
                      : 'Enter Your Email Security Code',
                  textAlign: TextAlign.center,
                  style: AppTheme.displayStyle(
                    fontSize: compact ? 18 : 21,
                    color: isDark ? Colors.white : BrandColors.navy,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isEmailVerify
                      ? 'We sent a 6-digit verification code to ${_challenge.maskedEmail}. Your account is NOT created yet — enter the code below to finalize creation. If you go back now, your email and phone will not be taken.'
                      : 'We sent a 6-digit one-time passcode to ${_challenge.maskedEmail}. Never share this code with anyone.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (isEmailVerify && !_challenge.accountCreated)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: BrandColors.amber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'PENDING · ACCOUNT NOT CREATED YET',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: BrandColors.amber,
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (_challenge.deliveryChannel == 'smtp'
                                    ? BrandColors.emerald
                                    : BrandColors.primary)
                                .withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _challenge.deliveryChannel == 'smtp'
                            ? 'SENT TO EMAIL INBOX'
                            : 'LOCAL DEV EMAIL OUTBOX',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: _challenge.deliveryChannel == 'smtp'
                              ? BrandColors.emerald
                              : BrandColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_challenge.devPreviewCode != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: BrandColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: BrandColors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.mail_outline_rounded,
                          size: 18,
                          color: BrandColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Dev Email Preview OTP: ${_challenge.devPreviewCode}',
                            style: AppTheme.monoStyle(
                              fontSize: 12.5,
                              color: BrandColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: BrandColors.rose,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ] else if (_notice != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _notice!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: BrandColors.emerald,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                TextField(
                  controller: _codeCtrl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: AppTheme.monoStyle(fontSize: 24),
                  decoration: const InputDecoration(
                    labelText: '6-Digit Email OTP Code',
                    hintText: '• • • • • •',
                    counterText: '',
                  ),
                  onSubmitted: (_) => _verify(),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _verifying ? null : _verify,
                  icon: _verifying
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_rounded, size: 18),
                  label: Text(
                    _verifying
                        ? (isEmailVerify
                              ? 'Creating Account...'
                              : 'Verifying Code...')
                        : (isEmailVerify
                              ? 'Verify & Create Account'
                              : 'Verify & Sign In'),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: (_cooldownSec > 0 || _resending) ? null : _resend,
                  child: Text(
                    _resending
                        ? 'Sending new email code...'
                        : (_cooldownSec > 0
                              ? 'Resend Email Code in ${_cooldownSec}s'
                              : 'Resend Email Code'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

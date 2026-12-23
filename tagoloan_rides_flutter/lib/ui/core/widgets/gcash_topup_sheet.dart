import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../data/models/models.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/external_url_launcher.dart';
import '../../../domain/use_cases/pricing_engine.dart';
import '../theme/app_theme.dart';
import 'modern_ux_kit.dart';

/// 1-Tap Mobile-Game Style GCash Direct Checkout Sheet (PayMongo).
/// Zero reference number typing, zero receipt screenshot uploads:
/// 1. Pick amount & tap "Pay with GCash".
/// 2. Opens live GCash Checkout / GCash App directly.
/// 3. Automatically verifies real balance outcome on return:
///    - Enough GCash funds -> Guaranteed real transaction & instant wallet credit
///    - Low GCash funds / declined -> Payment Failed (₱0 added)
///    - Cancelled -> Top-Up Cancelled / Not Requested (₱0 added)
Future<bool?> showGcashTopupSheet(
  BuildContext context, {
  required ApiClient api,
  required GcashGatewayStatus? gatewayStatus,
  double initialAmount = 100.0,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _GcashTopupSheet(
      api: api,
      gatewayStatus: gatewayStatus,
      initialAmount: initialAmount,
    ),
  );
}

enum _CheckoutStage { selectAmount, waitingGcash, paid, failed, cancelled }

class _GcashTopupSheet extends StatefulWidget {
  const _GcashTopupSheet({
    required this.api,
    required this.gatewayStatus,
    required this.initialAmount,
  });

  final ApiClient api;
  final GcashGatewayStatus? gatewayStatus;
  final double initialAmount;

  @override
  State<_GcashTopupSheet> createState() => _GcashTopupSheetState();
}

class _GcashTopupSheetState extends State<_GcashTopupSheet>
    with WidgetsBindingObserver {
  late final TextEditingController _amountCtrl;
  _CheckoutStage _stage = _CheckoutStage.selectAmount;
  bool _busy = false;
  bool _checking = false;
  String? _error;

  String? _paymentId;
  String? _checkoutUrl;
  String? _receiptNumber;
  double _activeAmount = 0;
  double? _newWalletBalance;
  String? _statusMessage;
  Timer? _pollTimer;

  static const _presets = <double>[50, 100, 200, 500, 1000];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _amountCtrl = TextEditingController(
      text: widget.initialAmount.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Immediately verify real GCash outcome the millisecond the user returns from GCash!
    if (state == AppLifecycleState.resumed &&
        _stage == _CheckoutStage.waitingGcash &&
        _paymentId != null) {
      _verifyLiveStatus(silent: false);
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_stage == _CheckoutStage.waitingGcash && _paymentId != null) {
        _verifyLiveStatus(silent: true);
      }
    });
  }

  Future<void> _startOneTapGcashCheckout() async {
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amount < 20 || amount > 10000) {
      setState(
        () => _error = 'Enter a top-up amount between ₱20 and ₱10,000.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final session = await widget.api.startGcashCheckout(amount);
      if (!mounted) return;
      setState(() {
        _paymentId = session.payment.id;
        _checkoutUrl = session.checkoutUrl;
        _receiptNumber = session.payment.receiptNumber;
        _activeAmount = amount;
        _stage = _CheckoutStage.waitingGcash;
        _statusMessage =
            'Confirm your payment inside GCash using your MPIN & OTP. Your wallet will update automatically when you return.';
      });
      _startPolling();

      final launched = await openExternalCheckoutUrl(session.checkoutUrl);
      if (!launched && mounted) {
        showModernToast(
          context,
          'Checkout link copied. Open it in your browser to finish GCash payment.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyLiveStatus({required bool silent}) async {
    final pid = _paymentId;
    if (pid == null || _checking) return;
    if (!silent) {
      setState(() => _checking = true);
    } else {
      _checking = true;
    }

    try {
      final res = await widget.api.verifyGcashTopup(pid);
      if (!mounted) return;

      if (res.status == 'paid' && res.credited) {
        _pollTimer?.cancel();
        setState(() {
          _stage = _CheckoutStage.paid;
          _newWalletBalance = res.walletBalance;
          _statusMessage = res.message.isNotEmpty
              ? res.message
              : 'GCash payment confirmed! ${formatPhp(_activeAmount)} has been credited to your wallet.';
        });
        showModernToast(
          context,
          'GCash Top-Up Confirmed! ${formatPhp(_activeAmount)} added.',
          isSuccess: true,
          title: 'Payment Successful',
        );
      } else if (res.status == 'failed' || res.status == 'rejected') {
        _pollTimer?.cancel();
        setState(() {
          _stage = _CheckoutStage.failed;
          _statusMessage =
              res.failureReason ??
              'GCash payment failed (Insufficient GCash funds or declined). No amount was added.';
        });
      } else if (res.status == 'cancelled') {
        _pollTimer?.cancel();
        setState(() {
          _stage = _CheckoutStage.cancelled;
          _statusMessage =
              res.failureReason ??
              'Top-up was cancelled before payment completed. No amount was added.';
        });
      } else if (!silent) {
        showModernToast(
          context,
          'Still waiting for GCash confirmation. Complete payment inside GCash then return here.',
        );
      }
    } catch (e) {
      if (!silent && mounted) {
        showModernToast(context, e.toString(), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      } else {
        _checking = false;
      }
    }
  }

  Future<void> _cancelActiveTopup() async {
    final pid = _paymentId;
    _pollTimer?.cancel();
    if (pid != null) {
      try {
        await widget.api.cancelGcashTopup(pid);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _stage = _CheckoutStage.cancelled;
      _statusMessage =
          'Top-up cancelled before completion. No amount was deducted or added.';
    });
  }

  void _resetToAmountPicker() {
    _pollTimer?.cancel();
    setState(() {
      _stage = _CheckoutStage.selectAmount;
      _error = null;
      _paymentId = null;
      _checkoutUrl = null;
      _statusMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    const gcashBlue = Color(0xFF007DFE);
    final gw = widget.gatewayStatus;
    final parsedAmt = double.tryParse(_amountCtrl.text.trim()) ?? 0;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: gcashBlue.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.wallet,
                      color: gcashBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '1-Tap GCash Top-Up',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.displayStyle(
                            fontSize: 16.5,
                            color: isDark ? Colors.white : BrandColors.navy,
                          ),
                        ),
                        Text(
                          gw?.isLive == true
                              ? 'GCash Direct · Live Real-Time Balance Check'
                              : (gw?.isTest == true
                                    ? 'GCash Sandbox Mode · Instant Balance Check'
                                    : 'Instant GCash Direct Checkout'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(_stage == _CheckoutStage.paid),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
                child: _buildStageBody(
                  context,
                  isDark: isDark,
                  gcashBlue: gcashBlue,
                  parsedAmt: parsedAmt,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageBody(
    BuildContext context, {
    required bool isDark,
    required Color gcashBlue,
    required double parsedAmt,
  }) {
    switch (_stage) {
      case _CheckoutStage.selectAmount:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: gcashBlue.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: gcashBlue.withValues(alpha: 0.25)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(LucideIcons.zap, size: 18, color: Color(0xFF007DFE)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No screenshots or reference numbers needed. Tap Pay with GCash, confirm with your GCash MPIN + OTP, and your wallet credits automatically. Low GCash balance returns Failed immediately.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'SELECT TOP-UP AMOUNT',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _presets)
                  ChoiceChip(
                    label: Text(
                      '₱${preset.toStringAsFixed(0)}',
                      style: AppTheme.monoStyle(fontSize: 13),
                    ),
                    selected: (parsedAmt - preset).abs() < 0.01,
                    selectedColor: gcashBlue.withValues(alpha: 0.18),
                    onSelected: (_) => setState(() {
                      _amountCtrl.text = preset.toStringAsFixed(0);
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() => _error = null),
              decoration: const InputDecoration(
                labelText: 'Top-Up Amount (₱20 – ₱10,000)',
                prefixIcon: Icon(LucideIcons.philippinePeso, size: 18),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: BrandColors.rose.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: BrandColors.rose.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: BrandColors.rose,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                backgroundColor: gcashBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: _busy ? null : _startOneTapGcashCheckout,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(LucideIcons.externalLink, size: 18),
              label: Text(
                _busy
                    ? 'Connecting to GCash...'
                    : 'Pay ${parsedAmt >= 20 ? formatPhp(parsedAmt) : ''} with GCash',
              ),
            ),
          ],
        );

      case _CheckoutStage.waitingGcash:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: gcashBlue.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: gcashBlue.withValues(alpha: 0.30)),
              ),
              child: Column(
                children: [
                  const SizedBox(
                    width: 34,
                    height: 34,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Waiting for GCash Confirmation',
                    textAlign: TextAlign.center,
                    style: AppTheme.displayStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatPhp(_activeAmount),
                    style: AppTheme.monoStyle(fontSize: 22, color: gcashBlue),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage ??
                        'Finish paying in GCash. Your wallet refreshes automatically the moment you return.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_receiptNumber != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Session: $_receiptNumber',
                      style: AppTheme.monoStyle(
                        fontSize: 11,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: gcashBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: _checking ? null : () => _verifyLiveStatus(silent: false),
              icon: const Icon(LucideIcons.refreshCw, size: 17),
              label: Text(
                _checking ? 'Checking GCash...' : 'Check Payment Status Now',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (_checkoutUrl != null && _checkoutUrl!.isNotEmpty)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => openExternalCheckoutUrl(_checkoutUrl!),
                      icon: const Icon(LucideIcons.externalLink, size: 15),
                      label: const Text('Re-Open GCash'),
                    ),
                  ),
                if (_checkoutUrl != null && _checkoutUrl!.isNotEmpty)
                  const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BrandColors.rose,
                    ),
                    onPressed: _cancelActiveTopup,
                    icon: const Icon(LucideIcons.x, size: 15),
                    label: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ],
        );

      case _CheckoutStage.paid:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: BrandColors.emerald.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: BrandColors.emerald.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: BrandColors.emerald,
                    size: 48,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'GCash Payment Successful!',
                    textAlign: TextAlign.center,
                    style: AppTheme.displayStyle(
                      fontSize: 18,
                      color: BrandColors.emerald,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '+${formatPhp(_activeAmount)}',
                    style: AppTheme.monoStyle(
                      fontSize: 26,
                      color: BrandColors.emerald,
                    ),
                  ),
                  if (_newWalletBalance != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'New Wallet Balance: ${formatPhp(_newWalletBalance!)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage ??
                        'Real GCash transaction verified and added to your wallet.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: BrandColors.emerald,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('Done · Back to Wallet'),
            ),
          ],
        );

      case _CheckoutStage.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: BrandColors.rose.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: BrandColors.rose.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.error_rounded,
                    color: BrandColors.rose,
                    size: 46,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'GCash Payment Failed',
                    textAlign: TextAlign.center,
                    style: AppTheme.displayStyle(
                      fontSize: 18,
                      color: BrandColors.rose,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage ??
                        'Insufficient GCash funds or payment declined. ₱0.00 was added to your wallet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: gcashBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: _resetToAmountPicker,
              icon: const Icon(LucideIcons.rotateCcw, size: 17),
              label: const Text('Try Again'),
            ),
          ],
        );

      case _CheckoutStage.cancelled:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: BrandColors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: BrandColors.amber.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.cancel_outlined,
                    color: BrandColors.amber,
                    size: 46,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Top-Up Cancelled',
                    textAlign: TextAlign.center,
                    style: AppTheme.displayStyle(
                      fontSize: 18,
                      color: BrandColors.amber,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage ??
                        'Payment was cancelled or not completed. ₱0.00 was added.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                backgroundColor: gcashBlue,
                foregroundColor: Colors.white,
              ),
              onPressed: _resetToAmountPicker,
              icon: const Icon(LucideIcons.wallet, size: 17),
              label: const Text('Start New GCash Top-Up'),
            ),
          ],
        );
    }
  }
}

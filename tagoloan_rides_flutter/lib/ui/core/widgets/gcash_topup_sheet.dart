import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../data/models/models.dart';
import '../../../data/services/api_client.dart';
import '../theme/app_theme.dart';
import 'modern_ux_kit.dart';
import 'photo_upload_helper.dart';

/// Real-money GCash Top-Up sheet for Passengers.
/// Requires an actual GCash transfer, valid numeric GCash Reference Number,
/// and a clear uploaded GCash receipt screenshot. Wallet balance is NEVER
/// credited until real money receipt is verified in real time.
Future<bool?> showGcashTopupSheet(
  BuildContext context, {
  required ApiClient api,
  required GcashMerchantConfig? merchant,
  required String defaultSenderName,
  required String defaultSenderNumber,
  double initialAmount = 100.0,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _GcashTopupSheet(
      api: api,
      merchant: merchant,
      defaultSenderName: defaultSenderName,
      defaultSenderNumber: defaultSenderNumber,
      initialAmount: initialAmount,
    ),
  );
}

class _GcashTopupSheet extends StatefulWidget {
  const _GcashTopupSheet({
    required this.api,
    required this.merchant,
    required this.defaultSenderName,
    required this.defaultSenderNumber,
    required this.initialAmount,
  });

  final ApiClient api;
  final GcashMerchantConfig? merchant;
  final String defaultSenderName;
  final String defaultSenderNumber;
  final double initialAmount;

  @override
  State<_GcashTopupSheet> createState() => _GcashTopupSheetState();
}

class _GcashTopupSheetState extends State<_GcashTopupSheet> {
  late final TextEditingController _amountCtrl;
  final _refCtrl = TextEditingController();
  late final TextEditingController _senderNameCtrl;
  late final TextEditingController _senderPhoneCtrl;

  String? _proofImageUrl;
  bool _uploading = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.initialAmount.toStringAsFixed(0),
    );
    _senderNameCtrl = TextEditingController(text: widget.defaultSenderName);
    final digits = widget.defaultSenderNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final local11 = digits.length == 12 && digits.startsWith('63')
        ? '0${digits.substring(2)}'
        : (digits.length > 11 ? digits.substring(digits.length - 11) : digits);
    _senderPhoneCtrl = TextEditingController(text: local11);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _senderNameCtrl.dispose();
    _senderPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadReceipt() async {
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await pickAndUploadClearPhoto(
        api: widget.api,
        purpose: 'gcash_receipt',
      );
      if (url != null && url.isNotEmpty && mounted) {
        setState(() => _proofImageUrl = url);
        showModernToast(
          context,
          'GCash receipt screenshot attached!',
          isSuccess: true,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final ref = _refCtrl.text.trim();
    final senderPhone = _senderPhoneCtrl.text.trim();

    if (amount < 20 || amount > 10000) {
      setState(
        () => _error = 'Enter a real transfer amount between ₱20 and ₱10,000.',
      );
      return;
    }
    if (!RegExp(r'^\d{9,16}$').hasMatch(ref)) {
      setState(
        () => _error =
            'Enter the 9–16 digit GCash Reference Number from your receipt.',
      );
      return;
    }
    if (senderPhone.isNotEmpty && !RegExp(r'^\d{11}$').hasMatch(senderPhone)) {
      setState(
        () => _error = 'Sender GCash mobile number must be exactly 11 digits.',
      );
      return;
    }
    if (_proofImageUrl == null || _proofImageUrl!.isEmpty) {
      setState(
        () => _error =
            'Please upload a clear screenshot of your real GCash transfer receipt.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.api.submitGcashTopup(
        amount: amount,
        gcashReferenceNumber: ref,
        proofImageUrl: _proofImageUrl!,
        gcashSenderName: _senderNameCtrl.text.trim(),
        gcashSenderNumber: senderPhone,
      );
      if (!mounted) return;
      showModernToast(
        context,
        res.message,
        isSuccess: true,
        title: res.credited ? 'GCash Payment Verified!' : 'GCash Proof Received',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final m = widget.merchant;
    const gcashBlue = Color(0xFF007DFE);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.90,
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
                          'GCash Real-Money Top-Up',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.displayStyle(
                            fontSize: 16.5,
                            color: isDark ? Colors.white : BrandColors.navy,
                          ),
                        ),
                        Text(
                          '0% fee · Automatically scanned & credited in real time',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Step 1: Official GCash Receiving Account
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: gcashBlue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: gcashBlue.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'STEP 1 · SEND REAL MONEY VIA GCASH TO:',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: gcashBlue,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (m != null && m.qrImageUrl.trim().isNotEmpty) ...[
                            Center(
                              child: GestureDetector(
                                onTap: () => showImageInspectionDialog(
                                  context,
                                  title: 'Official Tagoloan Rides GCash QR',
                                  subtitle:
                                      '${m.accountName} · ${m.mobileNumber}',
                                  imageUrl: m.qrImageUrl,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: BrandImage(
                                    url: m.qrImageUrl,
                                    width: 170,
                                    height: 170,
                                    borderRadius: BorderRadius.circular(14),
                                    fallbackIcon: Icons.qr_code_2_rounded,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m?.accountName.isNotEmpty == true
                                          ? m!.accountName
                                          : 'Tagoloan Rides Official',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      m?.mobileNumber.isNotEmpty == true
                                          ? m!.mobileNumber
                                          : 'Ask Admin to set GCash # in Settings',
                                      style: AppTheme.monoStyle(
                                        fontSize: 13,
                                        color: gcashBlue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (m?.mobileNumber.isNotEmpty == true)
                                FilledButton.tonalIcon(
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: m!.mobileNumber),
                                    );
                                    if (!context.mounted) return;
                                    showModernToast(
                                      context,
                                      'Copied GCash number ${m.mobileNumber}',
                                      isSuccess: true,
                                    );
                                  },
                                  icon: const Icon(LucideIcons.copy, size: 15),
                                  label: const Text('Copy'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'STEP 2 · ENTER YOUR REAL GCASH RECEIPT DETAILS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final preset in const [50, 100, 250, 500])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 3),
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () => setState(
                                  () => _amountCtrl.text = '$preset',
                                ),
                                child: Text(
                                  '₱$preset',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Exact Amount Sent via GCash (₱) *',
                        prefixIcon: Icon(LucideIcons.philippinePeso, size: 17),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _refCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 16,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(16),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'GCash Reference Number (9–16 digits) *',
                        hintText: 'e.g. 9012345678901',
                        counterText: '',
                        prefixIcon: Icon(LucideIcons.hash, size: 17),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _senderNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Your GCash Account Name',
                        prefixIcon: Icon(LucideIcons.user, size: 17),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _senderPhoneCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 11,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(11),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Your 11-Digit GCash Number',
                        counterText: '',
                        prefixIcon: Icon(LucideIcons.phone, size: 17),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: _uploading ? null : _uploadReceipt,
                      icon: _uploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.imagePlus, size: 17),
                      label: Text(
                        _proofImageUrl == null
                            ? 'Upload GCash Receipt Screenshot *'
                            : 'GCash Receipt Attached ✓ (Tap to Replace)',
                      ),
                    ),
                    if (_proofImageUrl != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: BrandImage(
                          url: _proofImageUrl!,
                          width: double.infinity,
                          height: 150,
                          borderRadius: BorderRadius.circular(14),
                          fallbackIcon: Icons.receipt_long_rounded,
                        ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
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
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: BrandColors.emerald.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: BrandColors.emerald.withValues(alpha: 0.28),
                        ),
                      ),
                      child: const Text(
                        'Automated Real-Money Verification: Our system scans your GCash receipt screenshot, Reference #, amount, and recipient automatically in real time — no Admin wait. Fake, duplicate, or mismatched receipts are rejected automatically.',
                        style: TextStyle(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: gcashBlue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.shieldCheck, size: 18),
                      label: Text(
                        _submitting
                            ? 'Scanning & Verifying GCash Receipt...'
                            : 'Verify GCash Receipt & Credit Now',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

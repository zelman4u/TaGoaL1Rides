import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../data/models/models.dart';
import '../../../data/services/api_client.dart';
import '../../../data/services/app_update_service.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';
import 'modern_ux_kit.dart';

/// Authenticated-only in-app Customer Service & App Upgrade Data Gathering card.
/// Rendered strictly inside Passenger and Rider portals after account creation & sign-in
/// (never visible on public Login, Registration, or Landing screens).
class CustomerServicePromptCard extends StatelessWidget {
  const CustomerServicePromptCard({
    super.key,
    required this.api,
    required this.role,
    this.compact = false,
  });

  final ApiClient api;
  final String role; // 'passenger' | 'rider'
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GlassCard(
      padding: EdgeInsets.all(compact ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF6D28D9), Color(0xFFF59E0B)],
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  LucideIcons.messageSquarePlus,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customer Service & App Upgrades',
                      style: AppTheme.displayStyle(
                        fontSize: compact ? 14.5 : 15.5,
                        color: isDark ? Colors.white : BrandColors.navy,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      role == 'rider'
                          ? 'Help us improve Tagoloan Rides! Share rider comments, request new dispatch upgrades, or contact customer support.'
                          : 'Help us improve Tagoloan Rides! Share comments, suggest new features we should upgrade, or reach customer service.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              backgroundColor: BrandColors.violet,
              foregroundColor: Colors.white,
            ),
            onPressed: () => showCustomerServiceFeedbackSheet(
              context,
              api: api,
              role: role,
            ),
            icon: const Icon(LucideIcons.sparkles, size: 17),
            label: const Text(
              'Comment / Request App Upgrade',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the authenticated in-app Customer Service, User Comments & App Upgrade sheet.
Future<void> showCustomerServiceFeedbackSheet(
  BuildContext context, {
  required ApiClient api,
  required String role,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _CustomerServiceFeedbackSheet(api: api, role: role),
  );
}

class _CustomerServiceFeedbackSheet extends StatefulWidget {
  const _CustomerServiceFeedbackSheet({required this.api, required this.role});

  final ApiClient api;
  final String role;

  @override
  State<_CustomerServiceFeedbackSheet> createState() =>
      _CustomerServiceFeedbackSheetState();
}

class _CustomerServiceFeedbackSheetState
    extends State<_CustomerServiceFeedbackSheet> {
  int _tab = 0; // 0 = Submit, 1 = My Submissions
  String _category = 'app_upgrade';
  String _priority = 'normal';
  int _rating = 5;
  final _subjectCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  final _desiredCtrl = TextEditingController();
  bool _submitting = false;
  bool _loadingHistory = false;
  List<UserFeedbackModel> _myItems = const [];

  static const _categories = <({String id, String label, IconData icon})>[
    (id: 'app_upgrade', label: 'App Upgrade', icon: LucideIcons.sparkles),
    (
      id: 'customer_service',
      label: 'Customer Service',
      icon: LucideIcons.headset,
    ),
    (id: 'bug_report', label: 'Bug Report', icon: LucideIcons.bug),
    (
      id: 'service_feedback',
      label: 'Ride / Pasa-Buy',
      icon: LucideIcons.star,
    ),
    (id: 'safety', label: 'Safety', icon: LucideIcons.shieldAlert),
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _commentCtrl.dispose();
    _desiredCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    setState(() => _loadingHistory = true);
    try {
      final list = await widget.api.getMyFeedback();
      if (mounted) setState(() => _myItems = list);
    } catch (_) {
      // Non-fatal in offline/widget-test mode
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _submit() async {
    final subject = _subjectCtrl.text.trim();
    final comment = _commentCtrl.text.trim();
    if (subject.length < 3) {
      showModernToast(
        context,
        'Please enter a short subject (at least 3 characters).',
        isError: true,
      );
      return;
    }
    if (comment.length < 5) {
      showModernToast(
        context,
        'Please write your comment or upgrade suggestion.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await widget.api.submitUserFeedback(
        category: _category,
        rating: _rating,
        subject: subject,
        comment: comment,
        desiredFeature: _desiredCtrl.text.trim(),
        priority: _priority,
        appVersion: '$kAppVersion+$kAppBuildNumber',
      );
      if (!mounted) return;
      _subjectCtrl.clear();
      _commentCtrl.clear();
      _desiredCtrl.clear();
      setState(() {
        _myItems = [created, ..._myItems];
        _tab = 1;
      });
      showModernToast(
        context,
        'Thank you! Your comment has been sent to Tagoloan Rides Customer Service.',
        isSuccess: true,
      );
    } catch (e) {
      if (mounted) {
        showModernToast(context, e.toString(), isError: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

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
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: BrandColors.violet.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      LucideIcons.headset,
                      color: BrandColors.violet,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Customer Service & Upgrades',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.displayStyle(
                            fontSize: 16.5,
                            color: isDark ? Colors.white : BrandColors.navy,
                          ),
                        ),
                        Text(
                          'Signed-in ${widget.role == 'rider' ? 'Rider' : 'Passenger'} Feedback Hub',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: SegmentedButton<int>(
                segments: [
                  const ButtonSegment(
                    value: 0,
                    label: Text('New Comment'),
                    icon: Icon(LucideIcons.messageSquarePlus, size: 15),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('My History (${_myItems.length})'),
                    icon: const Icon(LucideIcons.history, size: 15),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (s) {
                  setState(() => _tab = s.first);
                  if (_tab == 1) _loadHistory();
                },
              ),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: _tab == 0 ? _buildComposeForm() : _buildHistoryList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposeForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'How is your Tagoloan Rides app experience so far?',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (int i = 1; i <= 5; i++)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _rating = i),
                  icon: Icon(
                    i <= _rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: i <= _rating ? BrandColors.amber : Colors.grey,
                    size: 28,
                  ),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$_rating / 5 Stars',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Topic / Category',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _categories)
                ChoiceChip(
                  avatar: Icon(c.icon, size: 14),
                  label: Text(c.label),
                  selected: _category == c.id,
                  onSelected: (_) => setState(() => _category = c.id),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _subjectCtrl,
            decoration: const InputDecoration(
              labelText: 'Subject / What do you need? *',
              hintText: 'e.g. Add GCash receipt upload or faster pickup pin',
              prefixIcon: Icon(LucideIcons.tag, size: 17),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _commentCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Your Comment or Issue Details *',
              hintText:
                  'Tell us what works well, what you need help with, or what we should improve...',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _desiredCtrl,
            decoration: const InputDecoration(
              labelText: 'Requested App Upgrade / Feature (Optional)',
              hintText: 'What upgrade would make this app better for you?',
              prefixIcon: Icon(LucideIcons.lightbulb, size: 17),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Urgency:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in const [
                      ('low', 'Low'),
                      ('normal', 'Normal'),
                      ('high', 'Urgent'),
                    ])
                      ChoiceChip(
                        label: Text(p.$2),
                        selected: _priority == p.$1,
                        onSelected: (_) => setState(() => _priority = p.$1),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: BrandColors.violet,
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
                : const Icon(LucideIcons.send, size: 17),
            label: Text(
              _submitting
                  ? 'Sending to Customer Service...'
                  : 'Submit Feedback & Upgrade Request',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryList() {
    if (_loadingHistory && _myItems.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_myItems.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.messageSquareHeart,
              size: 42,
              color: BrandColors.violet,
            ),
            const SizedBox(height: 10),
            const Text(
              'No comments submitted yet',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 4),
            Text(
              'Share what you need or suggest an app upgrade so we can improve Tagoloan Rides for you.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
      itemCount: _myItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final item = _myItems[idx];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.subject,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge(label: item.status),
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '${item.categoryLabel} · ★ ${item.rating}/5',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: BrandColors.amber,
                    ),
                  ),
                  Text(
                    item.priority.toUpperCase(),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(item.comment, style: const TextStyle(fontSize: 13)),
              if (item.desiredFeature != null &&
                  item.desiredFeature!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Requested Upgrade: ${item.desiredFeature}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: BrandColors.violet,
                  ),
                ),
              ],
              if (item.adminReply != null && item.adminReply!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: BrandColors.emerald.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: BrandColors.emerald.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tagoloan Rides Support Reply (${item.repliedBy ?? 'Admin'})',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: BrandColors.emerald,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.adminReply!,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

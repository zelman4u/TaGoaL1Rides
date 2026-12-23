import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../widgets/admin_table_kit.dart';

/// Admin Messenger Moderation, Audited Dispute Review & Policy Panel.
/// Built exclusively with `admin_table_kit.dart` for crisp full-width clickable tables.
class AdminMessengerPanel extends StatefulWidget {
  const AdminMessengerPanel({
    super.key,
    required this.api,
    required this.overview,
    required this.onRefresh,
    required this.onSnack,
  });

  final ApiClient api;
  final AdminMessengerOverview? overview;
  final Future<void> Function() onRefresh;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<AdminMessengerPanel> createState() => _AdminMessengerPanelState();
}

class _AdminMessengerPanelState extends State<AdminMessengerPanel> {
  int _subTab = 0; // 0 = Reported Conversations, 1 = Settings & Retention
  bool _saving = false;
  bool _synced = false;

  bool _photoEnabled = true;
  final _maxPhotoMbCtrl = TextEditingController();
  final _retentionDaysCtrl = TextEditingController();
  final _rateLimitCtrl = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncFields();
  }

  @override
  void didUpdateWidget(covariant AdminMessengerPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.overview?.config.updatedAt !=
        widget.overview?.config.updatedAt) {
      _synced = false;
      _syncFields();
    }
  }

  void _syncFields() {
    final cfg = widget.overview?.config;
    if (cfg == null || _synced) return;
    _photoEnabled = cfg.photoSharingEnabled;
    _maxPhotoMbCtrl.text = cfg.maxPhotoSizeMb.toString();
    _retentionDaysCtrl.text = cfg.retentionDays.toString();
    _rateLimitCtrl.text = cfg.rateLimitPerMinute.toString();
    _synced = true;
  }

  @override
  void dispose() {
    _maxPhotoMbCtrl.dispose();
    _retentionDaysCtrl.dispose();
    _rateLimitCtrl.dispose();
    super.dispose();
  }

  Future<void> _openAuditedReviewDialog(AdminMessageReportItem report) async {
    final reasonCtrl = TextEditingController(
      text: 'Investigating report ${report.id}: ${report.reason}',
    );
    final proceed = await showModernCrudModal<bool>(
      context,
      title: 'Authorized Dispute Review',
      subtitle: 'Audit-logged access to reported private conversation',
      icon: LucideIcons.shieldAlert,
      accentColor: BrandColors.amber,
      primaryLabel: 'Log & Inspect',
      primaryIcon: LucideIcons.eye,
      primaryColor: BrandColors.primary,
      primaryResult: true,
      maxWidth: 480,
      bodyBuilder: (_, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Private messages are protected by default. Accessing this reported conversation will be permanently recorded in Audit Logs.',
            style: TextStyle(fontSize: 12.5, height: 1.45),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: reasonCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Audit Justification (min 6 chars) *',
            ),
          ),
        ],
      ),
    );
    final auditReason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (proceed != true || !mounted) return;

    try {
      final inspected = await widget.api.adminInspectReportedConversation(
        report.conversationId,
        auditReason: auditReason,
      );
      if (!mounted) return;
      final notesCtrl = TextEditingController(text: report.resolutionNotes ?? '');
      String userAction = 'none';
      String nextStatus = 'resolved';

      await showModernCrudModal<void>(
        context,
        title: 'Reported Chat · ${inspected.conversation.title}',
        subtitle: 'Audited Moderation · Report ${report.id}',
        icon: LucideIcons.gavel,
        accentColor: BrandColors.rose,
        primaryLabel: 'Save Moderation Decision',
        primaryIcon: LucideIcons.shieldCheck,
        primaryColor: BrandColors.primary,
        cancelLabel: 'Close',
        maxWidth: 640,
        onPrimary: (_) async {
          await widget.api.adminResolveMessageReport(
            report.id,
            status: nextStatus,
            resolutionNotes: notesCtrl.text.trim(),
            actionOnReportedUser: userAction,
          );
          await widget.onRefresh();
          widget.onSnack('Report ${report.id} updated & audited.');
        },
        bodyBuilder: (_, setLocal) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: BrandColors.amber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Report by ${report.reporterName} against ${report.reportedUserName}: ${report.reason} ${report.details.isNotEmpty ? '(${report.details})' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: inspected.messages.length,
                separatorBuilder: (_, _) => const Divider(height: 10),
                itemBuilder: (_, i) {
                  final m = inspected.messages[i];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m.senderName} (${m.senderRole.toUpperCase()}) · ${formatAdminTimestamp(m.createdAt)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.grey,
                        ),
                      ),
                      if (m.body.isNotEmpty)
                        Text(m.body, style: const TextStyle(fontSize: 13)),
                      if (m.attachment != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              widget.api.authorizedAttachmentUrl(
                                m.attachment!.url,
                              ),
                              height: 110,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Text(
                                '[Private Photo Attachment]',
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const Divider(height: 18),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: nextStatus,
                    decoration: const InputDecoration(
                      labelText: 'Resolution',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'investigating',
                        child: Text('Investigating'),
                      ),
                      DropdownMenuItem(
                        value: 'resolved',
                        child: Text('Resolved'),
                      ),
                      DropdownMenuItem(
                        value: 'dismissed',
                        child: Text('Dismissed'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => nextStatus = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: userAction,
                    decoration: const InputDecoration(
                      labelText: 'Action on Reported User',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'none',
                        child: Text('No Account Action'),
                      ),
                      DropdownMenuItem(
                        value: 'warn',
                        child: Text('Send Safety Warning'),
                      ),
                      DropdownMenuItem(
                        value: 'suspend',
                        child: Text('Suspend User Account'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => userAction = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(
                labelText: 'Moderation Notes',
                isDense: true,
              ),
            ),
          ],
        ),
      );
      notesCtrl.dispose();
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    }
  }

  Future<void> _saveConfig() async {
    setState(() => _saving = true);
    try {
      await widget.api.adminUpdateMessengerConfig({
        'photoSharingEnabled': _photoEnabled,
        'maxPhotoSizeMb': double.tryParse(_maxPhotoMbCtrl.text.trim()) ?? 5,
        'retentionDays': int.tryParse(_retentionDaysCtrl.text.trim()) ?? 180,
        'rateLimitPerMinute': int.tryParse(_rateLimitCtrl.text.trim()) ?? 25,
      });
      await widget.onRefresh();
      widget.onSnack('Messenger policy & upload restrictions updated!');
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ov = widget.overview;
    if (ov == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminModuleHeader(
          title: 'In-App Messenger Moderation & Policy',
          subtitle:
              'Text & photo messaging stats, privacy-preserving audited dispute review, spam/abuse handling, and retention settings (voice & video calls strictly disabled).',
          trailing: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.flag_rounded, size: 16),
                label: Text('Reports & Disputes'),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.tune_rounded, size: 16),
                label: Text('Policy & Limits'),
              ),
            ],
            selected: {_subTab},
            onSelectionChanged: (s) => setState(() => _subTab = s.first),
          ),
        ),
        const SizedBox(height: 16),
        AdminSummaryStrip(
          items: [
            (
              label: 'Conversations',
              value: '${ov.totalConversations} (${ov.activeConversations} active)',
              icon: Icons.forum_rounded,
              color: BrandColors.primary,
            ),
            (
              label: 'Total Messages',
              value: '${ov.totalMessages}',
              icon: Icons.chat_rounded,
              color: BrandColors.emerald,
            ),
            (
              label: 'Shared Photos',
              value: '${ov.photoMessages}',
              icon: Icons.photo_library_rounded,
              color: BrandColors.violet,
            ),
            (
              label: 'Open Reports',
              value: '${ov.openReports}',
              icon: Icons.report_problem_rounded,
              color: ov.openReports > 0 ? BrandColors.rose : BrandColors.amber,
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (_subTab == 0)
          AdminDataTableCard(
            title: 'Reported Conversations & Moderation Queue',
            subtitle:
                'Click any report row to view details and launch an audited conversation review.',
            icon: Icons.security_rounded,
            countLabel: '${ov.reports.length} reports',
            minTableWidth: 1080,
            onRowTap: (idx) {
              if (idx < ov.reports.length) _openReportModal(ov.reports[idx]);
            },
            columns: const [
              'Report ID',
              'Conversation',
              'Reporter',
              'Reported User',
              'Reason',
              'Status',
              'Audited Action',
            ],
            rows: ov.reports.map((r) {
              return [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.id, style: AppTheme.monoStyle(fontSize: 11.5)),
                    Text(
                      formatAdminTimestamp(r.createdAt),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.conversationTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      '${r.contextType.toUpperCase()} · ${r.contextId}',
                      style: AppTheme.monoStyle(
                        fontSize: 10.5,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
                Text(r.reporterName),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.reportedUserName,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    AdminPillBadge(label: r.reportedUserStatus),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.reason,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (r.details.isNotEmpty)
                      Text(
                        r.details,
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                  ],
                ),
                AdminPillBadge(label: r.status),
                FilledButton.icon(
                  onPressed: () => _openAuditedReviewDialog(r),
                  icon: const Icon(Icons.gavel_rounded, size: 15),
                  label: const Text('Audited Review'),
                ),
              ];
            }).toList(),
            emptyTitle: 'No abuse or dispute reports',
            emptySubtitle:
                'Private passenger-rider conversations remain completely private unless reported.',
          )
        else
          AdminSurfacePanel(
            title: 'Messaging Restrictions, Photo Limits & Retention Policy',
            subtitle:
                'Voice calls, video calls, audio, and video uploads are permanently blocked at both API and UI layers.',
            icon: Icons.tune_rounded,
            trailing: FilledButton.icon(
              onPressed: _saving ? null : _saveConfig,
              icon: _saving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 16),
              label: const Text('Save Policy'),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow Photo Sharing in Conversations'),
                  subtitle: const Text(
                    'Only JPEG, PNG, and WEBP images are accepted; video and audio remain blocked.',
                  ),
                  value: _photoEnabled,
                  onChanged: (v) => setState(() => _photoEnabled = v),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    SizedBox(
                      width: 210,
                      child: TextField(
                        controller: _maxPhotoMbCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max Photo Size (MB)',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 210,
                      child: TextField(
                        controller: _retentionDaysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Message Retention (Days)',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 210,
                      child: TextField(
                        controller: _rateLimitCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Rate Limit (Msgs / Min)',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _openReportModal(AdminMessageReportItem r) {
    showAdminRecordModal(
      context,
      title: r.conversationTitle,
      subtitle: 'Report ${r.id} · ${r.contextType.toUpperCase()} (${r.contextId})',
      statusBadge: r.status,
      icon: Icons.gavel_rounded,
      accentColor: BrandColors.rose,
      fields: [
        AdminDetailField(label: 'Reporter', value: r.reporterName),
        AdminDetailField(
          label: 'Reported User',
          value: '${r.reportedUserName} (${r.reportedUserStatus.toUpperCase()})',
        ),
        AdminDetailField(label: 'Report Reason', value: r.reason),
        AdminDetailField(
          label: 'Filed At',
          value: formatAdminTimestamp(r.createdAt),
          monospace: true,
        ),
        AdminDetailField(
          label: 'Report Details',
          value: r.details.isNotEmpty ? r.details : 'No extra details provided.',
          fullWidth: true,
        ),
      ],
      actions: [
        AdminModalAction(
          label: 'Open Audited Review',
          icon: Icons.gavel_rounded,
          tone: AdminModalActionTone.primary,
          onPressed: () async {
            await _openAuditedReviewDialog(r);
          },
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/onboarding_models.dart';
import '../../../../data/services/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../widgets/admin_table_kit.dart';

/// Section 9 Administrator Onboarding Controls:
/// - Manage tutorial titles, descriptions (EN & Cebuano), step ordering, images, enabled flags
/// - Manage Passenger (13 steps) and Rider (14 steps) independently
/// - Toggle global onboarding on/off & bump tutorial version for incremental new-feature tutorials
/// - Live completion/skip/in-progress analytics
class AdminOnboardingPanel extends StatefulWidget {
  const AdminOnboardingPanel({
    super.key,
    required this.api,
    required this.overview,
    required this.onRefresh,
    required this.onSnack,
  });

  final ApiClient api;
  final AdminOnboardingOverview? overview;
  final Future<void> Function() onRefresh;
  final void Function(String msg, {bool isError}) onSnack;

  @override
  State<AdminOnboardingPanel> createState() => _AdminOnboardingPanelState();
}

class _AdminOnboardingPanelState extends State<AdminOnboardingPanel> {
  String _roleTab = 'passenger'; // passenger | rider
  bool _busy = false;

  Future<void> _saveConfigPatch(
    Map<String, dynamic> patch,
    String successMsg,
  ) async {
    setState(() => _busy = true);
    try {
      await widget.api.updateAdminOnboardingConfig(patch);
      await widget.onRefresh();
      widget.onSnack(successMsg);
    } catch (e) {
      widget.onSnack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editStep(
    AdminOnboardingOverview data,
    List<OnboardingStepModel> steps,
    int index,
  ) async {
    final step = steps[index];
    final titleEnCtrl = TextEditingController(text: step.titleEn);
    final titleCebCtrl = TextEditingController(text: step.titleCeb);
    final descEnCtrl = TextEditingController(text: step.descriptionEn);
    final descCebCtrl = TextEditingController(text: step.descriptionCeb);
    final whereCtrl = TextEditingController(text: step.whereToGo);
    final imgCtrl = TextEditingController(text: step.imageAsset ?? '');
    final minVerCtrl = TextEditingController(text: step.minVersion.toString());
    bool enabled = step.enabled;

    await showModernCrudModal<void>(
      context,
      title: 'Edit Tutorial Step #${step.order}',
      subtitle: '${step.role.toUpperCase()} · ${step.id}',
      icon: LucideIcons.pencil,
      accentColor: BrandColors.primary,
      primaryLabel: 'Save Step',
      maxWidth: 580,
      validate: () {
        if (titleEnCtrl.text.trim().isEmpty || descEnCtrl.text.trim().isEmpty) {
          widget.onSnack('English title and description are required.', isError: true);
          return false;
        }
        return true;
      },
      bodyBuilder: (_, setModalState) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            dense: true,
            value: enabled,
            onChanged: (v) => setModalState(() => enabled = v),
            title: const Text('Step Enabled'),
            subtitle: const Text('Disable to hide this step from users'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: titleEnCtrl,
            decoration: const InputDecoration(labelText: 'Title (English) *'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: titleCebCtrl,
            decoration: const InputDecoration(labelText: 'Title (Cebuano/Bisaya)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: descEnCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Description (English) *',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: descCebCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Description (Cebuano/Bisaya)',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: whereCtrl,
                  decoration: const InputDecoration(labelText: 'Where to Go Label'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: minVerCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Min Version'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: imgCtrl,
            decoration: const InputDecoration(
              labelText: 'Illustration / Asset Path (Optional)',
              hintText: 'assets/images/cartoon_fleet/tagoloan_promo.jpg',
            ),
          ),
        ],
      ),
      onPrimary: (_) async {
        final next = steps.map((e) => e.toJson()).toList();
        next[index] = {
          ...step.toJson(),
          'titleEn': titleEnCtrl.text.trim(),
          'titleCeb': titleCebCtrl.text.trim(),
          'descriptionEn': descEnCtrl.text.trim(),
          'descriptionCeb': descCebCtrl.text.trim(),
          'whereToGo': whereCtrl.text.trim(),
          'imageAsset': imgCtrl.text.trim().isEmpty ? null : imgCtrl.text.trim(),
          'enabled': enabled,
          'minVersion': (int.tryParse(minVerCtrl.text.trim()) ?? step.minVersion)
              .clamp(1, 999),
        };
        await _saveConfigPatch(
          {
            _roleTab == 'rider' ? 'riderSteps' : 'passengerSteps': next,
          },
          'Updated onboarding step #${step.order}.',
        );
      },
    );

    titleEnCtrl.dispose();
    titleCebCtrl.dispose();
    descEnCtrl.dispose();
    descCebCtrl.dispose();
    whereCtrl.dispose();
    imgCtrl.dispose();
    minVerCtrl.dispose();
  }

  Future<void> _moveStep(
    List<OnboardingStepModel> steps,
    int from,
    int to,
  ) async {
    if (to < 0 || to >= steps.length) return;
    final list = List<OnboardingStepModel>.from(steps);
    final moved = list.removeAt(from);
    list.insert(to, moved);
    final reordered = [
      for (int i = 0; i < list.length; i++)
        {...list[i].toJson(), 'order': i + 1},
    ];
    await _saveConfigPatch(
      {_roleTab == 'rider' ? 'riderSteps' : 'passengerSteps': reordered},
      'Reordered tutorial step to position ${to + 1}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.overview;
    if (data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final steps = _roleTab == 'rider' ? data.riderSteps : data.passengerSteps;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSummaryStrip(
          items: [
            (
              label: 'Tutorial Version',
              value: 'v${data.version} · ${data.enabled ? 'ACTIVE' : 'PAUSED'}',
              icon: LucideIcons.sparkles,
              color: data.enabled ? BrandColors.emerald : BrandColors.rose,
            ),
            (
              label: 'Completed Users',
              value: '${data.completedCount} / ${data.totalTrackedUsers}',
              icon: LucideIcons.circleCheck,
              color: BrandColors.primary,
            ),
            (
              label: 'In Progress / Skipped',
              value: '${data.inProgressCount} / ${data.skippedCount}',
              icon: LucideIcons.clock,
              color: BrandColors.amber,
            ),
            (
              label: 'UI Tour / Practice',
              value:
                  '${data.guidedTourCompletedCount} / ${data.practiceCompletedCount}',
              icon: LucideIcons.flaskConical,
              color: BrandColors.violet,
            ),
          ],
        ),
        const SizedBox(height: 14),
        AdminDataTableCard(
          title: 'First-Time Onboarding & Step-by-Step Tutorial Manager',
          subtitle:
              'Edit titles, Cebuano translations, ordering, enabled status, and version bumps (click any step row to edit)',
          countLabel: '${steps.length} $_roleTab steps',
          minTableWidth: 1120,
          toolbar: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: Text('Passenger (${data.passengerSteps.length})'),
                selected: _roleTab == 'passenger',
                onSelected: (_) => setState(() => _roleTab = 'passenger'),
              ),
              ChoiceChip(
                label: Text('Rider (${data.riderSteps.length})'),
                selected: _roleTab == 'rider',
                onSelected: (_) => setState(() => _roleTab = 'rider'),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _saveConfigPatch(
                        {'enabled': !data.enabled},
                        data.enabled
                            ? 'Onboarding temporarily disabled.'
                            : 'Onboarding enabled for new accounts.',
                      ),
                icon: Icon(
                  data.enabled ? LucideIcons.pauseCircle : LucideIcons.playCircle,
                  size: 15,
                ),
                label: Text(data.enabled ? 'Disable Globally' : 'Enable Globally'),
              ),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _saveConfigPatch(
                        {'bumpVersion': true},
                        'Tutorial version bumped to v${data.version + 1}!',
                      ),
                icon: const Icon(LucideIcons.arrowUpCircle, size: 15),
                label: Text('Bump Version (v${data.version + 1})'),
              ),
            ],
          ),
          columns: const [
            'Order',
            'Title (EN / Cebuano)',
            'Category',
            'Target Screen',
            'Min Ver',
            'Status',
          ],
          onRowTap: (idx) {
            final s = steps[idx];
            showAdminRecordModal(
              context,
              title: '#${s.order} ${s.titleEn}',
              subtitle: '${s.role.toUpperCase()} · ${s.stepTag}',
              statusBadge: s.enabled ? 'active' : 'inactive',
              fields: [
                AdminDetailField(label: 'English Description', value: s.descriptionEn),
                AdminDetailField(label: 'Cebuano Title', value: s.titleCeb),
                AdminDetailField(
                  label: 'Cebuano Description',
                  value: s.descriptionCeb,
                ),
                AdminDetailField(label: 'Where to Go', value: s.whereToGo),
                AdminDetailField(
                  label: 'Minimum Tutorial Version',
                  value: 'v${s.minVersion}',
                  monospace: true,
                ),
              ],
              actions: [
                AdminModalAction(
                  label: 'Edit Step Content',
                  icon: LucideIcons.pencil,
                  tone: AdminModalActionTone.primary,
                  closeOnComplete: true,
                  onPressed: () async => _editStep(data, steps, idx),
                ),
                if (idx > 0)
                  AdminModalAction(
                    label: 'Move Up',
                    icon: LucideIcons.arrowUp,
                    tone: AdminModalActionTone.secondary,
                    onPressed: () async => _moveStep(steps, idx, idx - 1),
                  ),
                if (idx < steps.length - 1)
                  AdminModalAction(
                    label: 'Move Down',
                    icon: LucideIcons.arrowDown,
                    tone: AdminModalActionTone.secondary,
                    onPressed: () async => _moveStep(steps, idx, idx + 1),
                  ),
              ],
            );
          },
          rows: steps
              .map(
                (s) => [
                  Text(
                    '#${s.order}',
                    style: AppTheme.monoStyle(fontSize: 12.5),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.titleEn,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        s.titleCeb,
                        style: const TextStyle(fontSize: 11.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  AdminPillBadge(label: s.category),
                  Text(s.whereToGo),
                  Text('v${s.minVersion}', style: AppTheme.monoStyle(fontSize: 12)),
                  AdminPillBadge(label: s.enabled ? 'active' : 'inactive'),
                ],
              )
              .toList(),
        ),
      ],
    );
  }
}

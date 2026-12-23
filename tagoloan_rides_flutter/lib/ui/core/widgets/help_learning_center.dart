import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../data/models/onboarding_models.dart';
import '../../../data/services/api_client.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

/// Complete Help & Learning Center (Section 8) accessible from Top Bar & Profile:
/// - Displays synced onboarding status (Not Started / In Progress / Completed / Skipped)
/// - Resume unfinished tutorial, Restart full tutorial, Launch Interactive UI Tour, Try Practice Mode
/// - Jump to individual feature lessons (Getting Started, Booking, Messenger, Location, Safety)
/// - Searchable Role-Specific Frequently Asked Questions (EN & Cebuano)
class HelpLearningCenterScreen extends StatefulWidget {
  const HelpLearningCenterScreen({
    super.key,
    required this.api,
    required this.role,
    required this.initialData,
    required this.onResumeOrReplayTutorial,
    required this.onRestartTutorial,
    required this.onLaunchGuidedTour,
    required this.onLaunchPracticeMode,
    required this.onOpenSingleStep,
  });

  final ApiClient api;
  final String role;
  final OnboardingMeResponse? initialData;
  final VoidCallback onResumeOrReplayTutorial;
  final VoidCallback onRestartTutorial;
  final VoidCallback onLaunchGuidedTour;
  final VoidCallback onLaunchPracticeMode;
  final ValueChanged<OnboardingStepModel> onOpenSingleStep;

  @override
  State<HelpLearningCenterScreen> createState() =>
      _HelpLearningCenterScreenState();
}

class _HelpLearningCenterScreenState extends State<HelpLearningCenterScreen> {
  OnboardingMeResponse? _data;
  bool _loading = false;
  String _lang = 'en';
  String _faqQuery = '';

  @override
  void initState() {
    super.initState();
    _data = widget.initialData;
    _lang = widget.initialData?.progress.language ?? 'en';
    if (_data == null) _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.getMyOnboarding();
      if (mounted) {
        setState(() {
          _data = res;
          _lang = res.progress.language;
        });
      }
    } catch (_) {
      // Offline fallback
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final data = _data;
    final status = data?.progress.status ?? 'not_started';
    final currentStep = data?.progress.currentStep ?? 0;
    final steps = data?.steps ?? const <OnboardingStepModel>[];
    final faqs = (data?.faqs ?? const <OnboardingFaqModel>[]).where((f) {
      if (_faqQuery.trim().isEmpty) return true;
      final q = _faqQuery.trim().toLowerCase();
      return f.questionFor(_lang).toLowerCase().contains(q) ||
          f.answerFor(_lang).toLowerCase().contains(q) ||
          f.category.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _lang == 'ceb' ? 'Help ug Learning Center' : 'Help & Learning Center',
          style: AppTheme.displayStyle(fontSize: 17),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ChoiceChip(
              label: Text(_lang == 'ceb' ? 'Cebuano' : 'English'),
              selected: true,
              onSelected: (_) =>
                  setState(() => _lang = _lang == 'en' ? 'ceb' : 'en'),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Onboarding Progress & Quick Launch Card
                GlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            widget.role == 'rider'
                                ? LucideIcons.bike
                                : LucideIcons.compass,
                            color: BrandColors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.role == 'rider'
                                  ? 'Rider Onboarding & Learning Hub'
                                  : 'Passenger Onboarding & Learning Hub',
                              style: AppTheme.displayStyle(fontSize: 16),
                            ),
                          ),
                          StatusBadge(label: status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        status == 'in_progress'
                            ? 'Paused at Step ${currentStep + 1} of ${steps.length}. Pick up right where you left off!'
                            : (status == 'completed'
                                  ? 'Tutorial completed (v${data?.progress.completedVersion ?? 1}). Replay anytime or try Practice Mode.'
                                  : 'Learn every screen, button, and Tagoloan Rush booking step at your own pace.'),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onResumeOrReplayTutorial();
                            },
                            icon: const Icon(LucideIcons.play, size: 15),
                            label: Text(
                              status == 'in_progress'
                                  ? 'Resume Tutorial'
                                  : 'View Introduction Again',
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onRestartTutorial();
                            },
                            icon: const Icon(LucideIcons.rotateCcw, size: 15),
                            label: const Text('Restart Complete Tutorial'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onLaunchGuidedTour();
                            },
                            icon: const Icon(LucideIcons.sparkles, size: 15),
                            label: const Text('Interactive Screen Tour'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onLaunchPracticeMode();
                            },
                            icon: const Icon(
                              LucideIcons.flaskConical,
                              size: 15,
                            ),
                            label: const Text('Hands-On Practice Mode'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),
                Text(
                  _lang == 'ceb'
                      ? 'Indibidwal nga Mga Leksiyon (${steps.length})'
                      : 'Individual Feature Tutorials (${steps.length})',
                  style: AppTheme.displayStyle(fontSize: 16),
                ),
                const SizedBox(height: 8),
                for (final step in steps)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: step.accentColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          step.icon,
                          size: 18,
                          color: step.accentColor,
                        ),
                      ),
                      title: Text(
                        '${step.order}. ${step.titleFor(_lang)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        step.whereToGo,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: const Icon(LucideIcons.chevronRight, size: 17),
                      onTap: () => widget.onOpenSingleStep(step),
                    ),
                  ),

                const SizedBox(height: 18),
                Text(
                  _lang == 'ceb'
                      ? 'Kanunay Gipangutana (FAQ)'
                      : 'Frequently Asked Questions',
                  style: AppTheme.displayStyle(fontSize: 16),
                ),
                const SizedBox(height: 8),
                TextField(
                  onChanged: (v) => setState(() => _faqQuery = v),
                  decoration: const InputDecoration(
                    labelText: 'Search FAQs...',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                  ),
                ),
                const SizedBox(height: 10),
                if (faqs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('No matching FAQs found.'),
                  )
                else
                  for (final f in faqs)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ExpansionTile(
                        title: Text(
                          f.questionFor(_lang),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          f.category,
                          style: const TextStyle(fontSize: 11),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          16,
                          0,
                          16,
                          14,
                        ),
                        children: [
                          Text(
                            f.answerFor(_lang),
                            style: const TextStyle(fontSize: 12.5, height: 1.45),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
    );
  }
}

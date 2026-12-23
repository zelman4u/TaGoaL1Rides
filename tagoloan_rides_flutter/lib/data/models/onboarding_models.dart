import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../ui/core/theme/app_theme.dart';

String _s(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

int _i(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

bool _b(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is String) return v.toLowerCase() == 'true';
  return fallback;
}

List<String> _sl(dynamic v) =>
    v is List ? v.map((e) => e.toString()).toList() : const [];

Color _hexToColor(String hex, Color fallback) {
  final clean = hex.replaceAll('#', '').trim();
  if (clean.length == 6) {
    final parsed = int.tryParse('FF$clean', radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return fallback;
}

IconData resolveOnboardingIcon(String key) {
  switch (key) {
    case 'sparkles':
      return LucideIcons.sparkles;
    case 'layoutDashboard':
      return LucideIcons.layoutDashboard;
    case 'shoppingBag':
      return LucideIcons.shoppingBag;
    case 'send':
      return LucideIcons.send;
    case 'users':
      return LucideIcons.users;
    case 'userCheck':
      return LucideIcons.userCheck;
    case 'messageCircle':
      return LucideIcons.messageCircle;
    case 'badgeCheck':
      return LucideIcons.badgeCheck;
    case 'mapPin':
      return LucideIcons.mapPin;
    case 'bell':
      return LucideIcons.bell;
    case 'user':
      return LucideIcons.user;
    case 'shieldAlert':
      return LucideIcons.shieldAlert;
    case 'shieldCheck':
      return LucideIcons.shieldCheck;
    case 'rocket':
      return LucideIcons.rocket;
    case 'bike':
      return LucideIcons.bike;
    case 'radio':
      return LucideIcons.radio;
    case 'clipboardList':
      return LucideIcons.clipboardList;
    case 'packageCheck':
      return LucideIcons.package;
    case 'chartColumn':
      return LucideIcons.chartColumn;
    default:
      return LucideIcons.compass;
  }
}

@immutable
class OnboardingStepModel {
  const OnboardingStepModel({
    required this.id,
    required this.role,
    required this.order,
    required this.category,
    required this.stepTag,
    required this.titleEn,
    required this.titleCeb,
    required this.descriptionEn,
    required this.descriptionCeb,
    required this.bulletsEn,
    required this.bulletsCeb,
    required this.whereToGo,
    required this.targetTabIndex,
    required this.iconKey,
    required this.accentHex,
    this.imageAsset,
    required this.enabled,
    required this.minVersion,
  });

  final String id;
  final String role;
  final int order;
  final String category;
  final String stepTag;
  final String titleEn;
  final String titleCeb;
  final String descriptionEn;
  final String descriptionCeb;
  final List<String> bulletsEn;
  final List<String> bulletsCeb;
  final String whereToGo;
  final int targetTabIndex;
  final String iconKey;
  final String accentHex;
  final String? imageAsset;
  final bool enabled;
  final int minVersion;

  String titleFor(String lang) =>
      lang == 'ceb' && titleCeb.isNotEmpty ? titleCeb : titleEn;
  String descriptionFor(String lang) =>
      lang == 'ceb' && descriptionCeb.isNotEmpty
          ? descriptionCeb
          : descriptionEn;
  List<String> bulletsFor(String lang) =>
      lang == 'ceb' && bulletsCeb.isNotEmpty ? bulletsCeb : bulletsEn;

  Color get accentColor => _hexToColor(accentHex, BrandColors.primary);
  IconData get icon => resolveOnboardingIcon(iconKey);

  factory OnboardingStepModel.fromJson(Map<String, dynamic> j) =>
      OnboardingStepModel(
        id: _s(j['id']),
        role: _s(j['role'], 'passenger'),
        order: _i(j['order'], 1),
        category: _s(j['category'], 'getting_started'),
        stepTag: _s(j['stepTag']),
        titleEn: _s(j['titleEn']),
        titleCeb: _s(j['titleCeb'], _s(j['titleEn'])),
        descriptionEn: _s(j['descriptionEn']),
        descriptionCeb: _s(j['descriptionCeb'], _s(j['descriptionEn'])),
        bulletsEn: _sl(j['bulletsEn']),
        bulletsCeb: _sl(j['bulletsCeb']),
        whereToGo: _s(j['whereToGo'], 'Dashboard'),
        targetTabIndex: _i(j['targetTabIndex'], 0),
        iconKey: _s(j['iconKey'], 'sparkles'),
        accentHex: _s(j['accentHex'], '#2563EB'),
        imageAsset: j['imageAsset']?.toString(),
        enabled: _b(j['enabled'], true),
        minVersion: _i(j['minVersion'], 1),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'order': order,
    'category': category,
    'stepTag': stepTag,
    'titleEn': titleEn,
    'titleCeb': titleCeb,
    'descriptionEn': descriptionEn,
    'descriptionCeb': descriptionCeb,
    'bulletsEn': bulletsEn,
    'bulletsCeb': bulletsCeb,
    'whereToGo': whereToGo,
    'targetTabIndex': targetTabIndex,
    'iconKey': iconKey,
    'accentHex': accentHex,
    'imageAsset': imageAsset,
    'enabled': enabled,
    'minVersion': minVersion,
  };
}

@immutable
class OnboardingFaqModel {
  const OnboardingFaqModel({
    required this.id,
    required this.role,
    required this.category,
    required this.questionEn,
    required this.answerEn,
    required this.questionCeb,
    required this.answerCeb,
    required this.enabled,
  });

  final String id;
  final String role;
  final String category;
  final String questionEn;
  final String answerEn;
  final String questionCeb;
  final String answerCeb;
  final bool enabled;

  String questionFor(String lang) =>
      lang == 'ceb' && questionCeb.isNotEmpty ? questionCeb : questionEn;
  String answerFor(String lang) =>
      lang == 'ceb' && answerCeb.isNotEmpty ? answerCeb : answerEn;

  factory OnboardingFaqModel.fromJson(Map<String, dynamic> j) =>
      OnboardingFaqModel(
        id: _s(j['id']),
        role: _s(j['role'], 'all'),
        category: _s(j['category'], 'General'),
        questionEn: _s(j['questionEn']),
        answerEn: _s(j['answerEn']),
        questionCeb: _s(j['questionCeb'], _s(j['questionEn'])),
        answerCeb: _s(j['answerCeb'], _s(j['answerEn'])),
        enabled: _b(j['enabled'], true),
      );
}

@immutable
class OnboardingProgressModel {
  const OnboardingProgressModel({
    required this.userId,
    required this.role,
    required this.status,
    required this.completedVersion,
    required this.currentStep,
    required this.completedStepIds,
    required this.guidedTourCompleted,
    required this.practiceCompleted,
    required this.language,
    required this.updatedAt,
  });

  final String userId;
  final String role;
  final String status; // not_started | in_progress | completed | skipped
  final int completedVersion;
  final int currentStep;
  final List<String> completedStepIds;
  final bool guidedTourCompleted;
  final bool practiceCompleted;
  final String language; // en | ceb
  final String updatedAt;

  factory OnboardingProgressModel.fromJson(Map<String, dynamic> j) =>
      OnboardingProgressModel(
        userId: _s(j['userId']),
        role: _s(j['role'], 'passenger'),
        status: _s(j['status'], 'not_started'),
        completedVersion: _i(j['completedVersion'], 0),
        currentStep: _i(j['currentStep'], 0),
        completedStepIds: _sl(j['completedStepIds']),
        guidedTourCompleted: _b(j['guidedTourCompleted']),
        practiceCompleted: _b(j['practiceCompleted']),
        language: _s(j['language'], 'en'),
        updatedAt: _s(j['updatedAt']),
      );
}

@immutable
class OnboardingMeResponse {
  const OnboardingMeResponse({
    required this.enabled,
    required this.configVersion,
    required this.shouldAutoShow,
    required this.isUpdateOnly,
    required this.steps,
    required this.unseenNewSteps,
    required this.progress,
    required this.faqs,
    required this.safetyBannerEn,
    required this.safetyBannerCeb,
  });

  final bool enabled;
  final int configVersion;
  final bool shouldAutoShow;
  final bool isUpdateOnly;
  final List<OnboardingStepModel> steps;
  final List<OnboardingStepModel> unseenNewSteps;
  final OnboardingProgressModel progress;
  final List<OnboardingFaqModel> faqs;
  final String safetyBannerEn;
  final String safetyBannerCeb;

  factory OnboardingMeResponse.fromJson(Map<String, dynamic> j) =>
      OnboardingMeResponse(
        enabled: _b(j['enabled'], true),
        configVersion: _i(j['configVersion'], 1),
        shouldAutoShow: _b(j['shouldAutoShow']),
        isUpdateOnly: _b(j['isUpdateOnly']),
        steps: (j['steps'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OnboardingStepModel.fromJson)
            .toList(),
        unseenNewSteps: (j['unseenNewSteps'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OnboardingStepModel.fromJson)
            .toList(),
        progress: OnboardingProgressModel.fromJson(
          (j['progress'] as Map<String, dynamic>?) ?? const {},
        ),
        faqs: (j['faqs'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(OnboardingFaqModel.fromJson)
            .toList(),
        safetyBannerEn: _s(j['safetyBannerEn']),
        safetyBannerCeb: _s(j['safetyBannerCeb']),
      );
}

@immutable
class AdminOnboardingOverview {
  const AdminOnboardingOverview({
    required this.version,
    required this.enabled,
    required this.passengerSteps,
    required this.riderSteps,
    required this.faqs,
    required this.safetyBannerEn,
    required this.safetyBannerCeb,
    required this.totalTrackedUsers,
    required this.completedCount,
    required this.inProgressCount,
    required this.skippedCount,
    required this.notStartedCount,
    required this.guidedTourCompletedCount,
    required this.practiceCompletedCount,
  });

  final int version;
  final bool enabled;
  final List<OnboardingStepModel> passengerSteps;
  final List<OnboardingStepModel> riderSteps;
  final List<OnboardingFaqModel> faqs;
  final String safetyBannerEn;
  final String safetyBannerCeb;
  final int totalTrackedUsers;
  final int completedCount;
  final int inProgressCount;
  final int skippedCount;
  final int notStartedCount;
  final int guidedTourCompletedCount;
  final int practiceCompletedCount;

  factory AdminOnboardingOverview.fromJson(Map<String, dynamic> j) {
    final cfg = (j['config'] as Map<String, dynamic>?) ?? const {};
    final an = (j['analytics'] as Map<String, dynamic>?) ?? const {};
    return AdminOnboardingOverview(
      version: _i(cfg['version'], 1),
      enabled: _b(cfg['enabled'], true),
      passengerSteps: (cfg['passengerSteps'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OnboardingStepModel.fromJson)
          .toList(),
      riderSteps: (cfg['riderSteps'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OnboardingStepModel.fromJson)
          .toList(),
      faqs: (cfg['faqs'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(OnboardingFaqModel.fromJson)
          .toList(),
      safetyBannerEn: _s(cfg['safetyBannerEn']),
      safetyBannerCeb: _s(cfg['safetyBannerCeb']),
      totalTrackedUsers: _i(an['totalTrackedUsers']),
      completedCount: _i(an['completedCount']),
      inProgressCount: _i(an['inProgressCount']),
      skippedCount: _i(an['skippedCount']),
      notStartedCount: _i(an['notStartedCount']),
      guidedTourCompletedCount: _i(an['guidedTourCompletedCount']),
      practiceCompletedCount: _i(an['practiceCompletedCount']),
    );
  }
}

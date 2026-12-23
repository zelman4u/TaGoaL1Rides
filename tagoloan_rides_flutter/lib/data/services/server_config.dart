import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ServerConfig {
  static const String productionBaseUrl =
      'https://tagoal1rides-production.up.railway.app';

  static const _keyBaseUrl = 'tagoloan_api_base_url';
  static const _keyToken = 'tagoloan_auth_token';
  static const _keyUserRole = 'tagoloan_user_role';
  static const _keyDarkMode = 'tagoloan_dark_mode';
  static const _keyBgSyncEnabled = 'tagoloan_bg_sync_enabled';
  static const _keySeenNotifIds = 'tagoloan_seen_notif_ids';
  static const _keyPermPromptShown = 'tagoloan_perm_prompt_shown';
  static const _keyLastAdminEmail = 'tagoloan_last_admin_email';

  static bool _isLocalDevUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('10.0.2.2') ||
        lower.contains('localhost') ||
        lower.contains('127.0.0.1');
  }

  static String defaultBaseUrl() {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) return _normalizeUrl(envUrl);
    if (kIsWeb) {
      final base = Uri.base;
      final isLocalDevPreview =
          (base.host == 'localhost' || base.host == '127.0.0.1') &&
          base.port != 3001 &&
          base.port != 3000;
      if (!isLocalDevPreview &&
          (base.scheme == 'http' || base.scheme == 'https') &&
          base.host.isNotEmpty) {
        return _normalizeUrl(base.origin);
      }
      return 'http://localhost:3001';
    }
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      return productionBaseUrl;
    }
    return 'http://localhost:3001';
  }

  static String _normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static Future<String> loadBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyBaseUrl);
    final def = defaultBaseUrl();
    if (saved != null && saved.trim().isNotEmpty) {
      final normalized = _normalizeUrl(saved);
      // On real mobile phones running production builds, never stay stuck on stale emulator/localhost URLs
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS) &&
          !_isLocalDevUrl(def) &&
          _isLocalDevUrl(normalized)) {
        await prefs.setString(_keyBaseUrl, def);
        return def;
      }
      return normalized;
    }
    return def;
  }

  static Future<String> saveBaseUrl(String url) async {
    final normalized = _normalizeUrl(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBaseUrl, normalized);
    return normalized;
  }

  static Uri buildWebSocketUri(String baseUrl, String token) {
    final httpUri = Uri.parse(baseUrl);
    final wsScheme = httpUri.scheme == 'https' ? 'wss' : 'ws';
    return httpUri.replace(
      scheme: wsScheme,
      path: '/ws',
      queryParameters: {'token': token},
    );
  }

  static Future<String?> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_keyToken);
    return (token != null && token.isNotEmpty) ? token : null;
  }

  static Future<void> saveToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await prefs.remove(_keyToken);
    } else {
      await prefs.setString(_keyToken, token);
    }
  }

  static Future<bool> loadDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDarkMode) ?? false;
  }

  static Future<void> saveDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, value);
  }

  static Future<String?> loadUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString(_keyUserRole);
    return (role != null && role.isNotEmpty) ? role : null;
  }

  static Future<void> saveUserRole(String? role) async {
    final prefs = await SharedPreferences.getInstance();
    if (role == null || role.isEmpty) {
      await prefs.remove(_keyUserRole);
    } else {
      await prefs.setString(_keyUserRole, role);
    }
  }

  static Future<bool> loadBackgroundSyncEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBgSyncEnabled) ?? true;
  }

  static Future<void> saveBackgroundSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBgSyncEnabled, enabled);
  }

  static Future<Set<String>> loadSeenNotificationIds() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return (prefs.getStringList(_keySeenNotifIds) ?? const []).toSet();
  }

  static Future<void> saveSeenNotificationIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = ids.length > 250 ? ids.toList().sublist(ids.length - 250) : ids.toList();
    await prefs.setStringList(_keySeenNotifIds, trimmed);
  }

  static Future<bool> loadPermissionPromptShown() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyPermPromptShown) ?? false;
  }

  static Future<void> markPermissionPromptShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyPermPromptShown, true);
  }

  static Future<String?> loadLastAdminEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_keyLastAdminEmail);
    return (email != null && email.trim().isNotEmpty) ? email.trim() : null;
  }

  static Future<void> saveLastAdminEmail(String email) async {
    final clean = email.trim();
    if (clean.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastAdminEmail, clean);
  }
}

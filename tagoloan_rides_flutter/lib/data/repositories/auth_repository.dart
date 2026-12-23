import '../models/models.dart';
import '../services/api_client.dart';
import '../services/mobile_device_service.dart';
import '../services/realtime_service.dart';
import '../services/server_config.dart';

/// Single source of truth for authentication, session persistence,
/// 2FA email OTP challenges, and realtime socket lifecycle.
class AuthRepository {
  AuthRepository({
    required ApiClient api,
    required RealtimeService realtime,
  }) : _api = api,
       _realtime = realtime;

  final ApiClient _api;
  final RealtimeService _realtime;

  ApiClient get api => _api;
  RealtimeService get realtime => _realtime;

  Future<String> loadBaseUrl() => ServerConfig.loadBaseUrl();
  Future<String> saveBaseUrl(String url) async {
    final normalized = await ServerConfig.saveBaseUrl(url);
    _api.setBaseUrl(normalized);
    return normalized;
  }

  Future<bool> loadDarkMode() => ServerConfig.loadDarkMode();
  Future<void> saveDarkMode(bool dark) => ServerConfig.saveDarkMode(dark);

  Future<AuthSession?> restoreSession() async {
    final token = await ServerConfig.loadToken();
    if (token == null || token.isEmpty) return null;
    _api.setToken(token);
    try {
      final restored = await _api.me();
      await ServerConfig.saveUserRole(restored.user.role);
      _realtime.connect(baseUrl: _api.baseUrl, token: restored.token);
      return restored;
    } catch (_) {
      _api.setToken(null);
      await ServerConfig.saveToken(null);
      return null;
    }
  }

  Future<void> persistSession(AuthSession session) async {
    _api.setToken(session.token);
    await ServerConfig.saveToken(session.token);
    await ServerConfig.saveUserRole(session.user.role);
    if (session.user.role == 'admin' && session.user.email.isNotEmpty) {
      await ServerConfig.saveLastAdminEmail(session.user.email);
    }
    _realtime.connect(baseUrl: _api.baseUrl, token: session.token);
  }

  Future<void> clearSession() async {
    await _api.logout();
    _realtime.disconnect();
    _api.setToken(null);
    await ServerConfig.saveToken(null);
    await ServerConfig.saveUserRole(null);
    await MobileDeviceService.instance.stopBackgroundUpdates();
  }

  Future<LoginResult> loginWithChallenge(String identifier, String password) =>
      _api.loginWithChallenge(identifier, password);

  Future<AuthSession> verifyChallengeOtp({
    required String challengeToken,
    required String code,
  }) => _api.verifyChallengeOtp(challengeToken: challengeToken, code: code);

  Future<OtpChallengeResponse> resendChallengeOtp(String challengeToken) =>
      _api.resendChallengeOtp(challengeToken);

  Future<AuthSession> updateSecuritySettings({
    required bool twoFactorEnabled,
  }) => _api.updateSecuritySettings(twoFactorEnabled: twoFactorEnabled);
}

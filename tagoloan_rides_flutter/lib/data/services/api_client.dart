import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import '../models/onboarding_models.dart';
import '../models/pasugo_recommendations_model.dart';
import '../models/rush_models.dart';
import 'server_config.dart';

class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.data = const {},
  });

  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, dynamic> data;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({String? baseUrl, http.Client? httpClient})
    : _baseUrl = baseUrl ?? ServerConfig.defaultBaseUrl(),
      _http = httpClient ?? http.Client();

  String _baseUrl;
  String? _token;
  final http.Client _http;

  String get baseUrl => _baseUrl;
  String? get token => _token;

  void setBaseUrl(String url) {
    _baseUrl = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }

  void setToken(String? token) {
    _token = token;
  }

  Map<String, String> _headers() {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      'Accept': 'application/json',
    };
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final parsed = Uri.parse('$_baseUrl$path');
    if (query == null || query.isEmpty) return parsed;
    return parsed.replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = _uri(path, query);
    late http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _http
              .get(uri, headers: _headers())
              .timeout(const Duration(seconds: 12));
          break;
        case 'POST':
          response = await _http
              .post(
                uri,
                headers: _headers(),
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 12));
          break;
        case 'PUT':
          response = await _http
              .put(
                uri,
                headers: _headers(),
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 12));
          break;
        case 'PATCH':
          response = await _http
              .patch(
                uri,
                headers: _headers(),
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(const Duration(seconds: 12));
          break;
        default:
          throw ApiException('Unsupported HTTP method: $method');
      }
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException(
        'Cannot reach Tagoloan Ride backend at $_baseUrl. Ensure the Express server is running ($e).',
      );
    }

    Map<String, dynamic> decoded = const {};
    if (response.body.isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        // Non-JSON error body
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errMsg =
          decoded['error']?.toString() ??
          'Request failed (${response.statusCode})';
      throw ApiException(
        errMsg,
        statusCode: response.statusCode,
        code: decoded['code']?.toString(),
        data: decoded,
      );
    }
    return decoded;
  }

  // ==================== HEALTH & CONFIG ====================

  Future<bool> healthCheck() async {
    final data = await _requestJson('GET', '/api/health');
    return data['ok'] == true;
  }

  Future<BootstrapConfig> getBootstrapConfig() async {
    final data = await _requestJson('GET', '/api/config/bootstrap');
    return BootstrapConfig.fromJson(data);
  }

  Future<AppReleaseInfo> getAppVersion() async {
    final data = await _requestJson('GET', '/api/app-version');
    return AppReleaseInfo.fromJson(data);
  }

  Future<AppReleaseInfo> adminUpdateAppRelease({
    required String latestVersion,
    required String minSupportedVersion,
    required int buildNumber,
    required int minBuildNumber,
    required bool forceUpdate,
    required String releaseNotes,
    String? apkDownloadUrl,
  }) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/app-release',
      body: {
        'latestVersion': latestVersion,
        'minSupportedVersion': minSupportedVersion,
        'buildNumber': buildNumber,
        'minBuildNumber': minBuildNumber,
        'forceUpdate': forceUpdate,
        'releaseNotes': releaseNotes,
        if (apkDownloadUrl != null && apkDownloadUrl.isNotEmpty)
          'apkDownloadUrl': apkDownloadUrl,
      },
    );
    return AppReleaseInfo.fromJson(
      (data['appRelease'] as Map<String, dynamic>?) ?? const {},
    );
  }

  // ==================== IN-APP CUSTOMER SERVICE & APP UPGRADE FEEDBACK ====================

  Future<UserFeedbackModel> submitUserFeedback({
    required String category,
    required int rating,
    required String subject,
    required String comment,
    String? desiredFeature,
    String priority = 'normal',
    String? appVersion,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/feedback',
      body: {
        'category': category,
        'rating': rating,
        'subject': subject,
        'comment': comment,
        if (desiredFeature != null && desiredFeature.trim().isNotEmpty)
          'desiredFeature': desiredFeature.trim(),
        'priority': priority,
        if (appVersion != null && appVersion.isNotEmpty)
          'appVersion': appVersion,
      },
    );
    return UserFeedbackModel.fromJson(
      (data['feedback'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<UserFeedbackModel>> getMyFeedback() async {
    final data = await _requestJson('GET', '/api/feedback/my');
    return (data['feedback'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(UserFeedbackModel.fromJson)
        .toList();
  }

  Future<AdminFeedbackOverview> adminGetFeedback({
    String role = 'all',
    String category = 'all',
    String status = 'all',
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/admin/feedback',
      query: {
        if (role != 'all') 'role': role,
        if (category != 'all') 'category': category,
        if (status != 'all') 'status': status,
      },
    );
    return AdminFeedbackOverview.fromJson(data);
  }

  Future<UserFeedbackModel> adminReplyFeedback(
    String id, {
    String? status,
    String? adminReply,
  }) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/feedback/$id',
      body: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (adminReply != null && adminReply.trim().isNotEmpty)
          'adminReply': adminReply.trim(),
      },
    );
    return UserFeedbackModel.fromJson(
      (data['feedback'] as Map<String, dynamic>?) ?? const {},
    );
  }

  // ==================== AUTH ====================

  Future<AuthStatusResponse> authStatus() async {
    final data = await _requestJson('GET', '/api/auth/status');
    return AuthStatusResponse.fromJson(data);
  }

  Future<void> logout() async {
    try {
      await _requestJson('POST', '/api/auth/logout');
    } catch (_) {
      // Best-effort server checkpoint flush before local logout
    }
  }

  Future<AuthSession> bootstrapAdmin({
    required String fullName,
    required String email,
    String? phone,
    required String password,
    String? passcode,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/bootstrap-admin',
      body: {
        'fullName': fullName,
        'email': email,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        'password': password,
        if (passcode != null && passcode.isNotEmpty) 'passcode': passcode,
      },
    );
    return AuthSession.fromJson(data);
  }

  Future<LoginResult> loginWithChallenge(
    String identifier,
    String password,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/login',
      body: {'identifier': identifier, 'password': password},
    );
    if (data['requiresOtp'] == true) {
      return LoginResult(otpChallenge: OtpChallengeResponse.fromJson(data));
    }
    return LoginResult(session: AuthSession.fromJson(data));
  }

  Future<AuthSession> verifyChallengeOtp({
    required String challengeToken,
    required String code,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/verify-challenge-otp',
      body: {'challengeToken': challengeToken, 'code': code},
    );
    return AuthSession.fromJson(data);
  }

  Future<OtpChallengeResponse> resendChallengeOtp(String challengeToken) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/resend-challenge-otp',
      body: {'challengeToken': challengeToken},
    );
    return OtpChallengeResponse.fromJson(data);
  }

  Future<AuthSession> updateSecuritySettings({
    required bool twoFactorEnabled,
  }) async {
    final data = await _requestJson(
      'PATCH',
      '/api/profile/security',
      body: {'twoFactorEnabled': twoFactorEnabled},
    );
    return AuthSession.fromJson(data);
  }

  Future<AuthSession> login(String identifier, String password) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/login',
      body: {'identifier': identifier, 'password': password},
    );
    return AuthSession.fromJson(data);
  }

  Future<OtpRequestResponse> requestOtp(
    String identifier,
    String purpose,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/request-otp',
      body: {'identifier': identifier, 'purpose': purpose},
    );
    return OtpRequestResponse.fromJson(data);
  }

  Future<AuthSession> verifyOtp(
    String identifier,
    String code, {
    String purpose = 'login',
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/verify-otp',
      body: {'identifier': identifier, 'code': code, 'purpose': purpose},
    );
    return AuthSession.fromJson(data);
  }

  Future<String> resetPassword({
    required String identifier,
    required String code,
    required String newPassword,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/reset-password',
      body: {
        'identifier': identifier,
        'code': code,
        'newPassword': newPassword,
      },
    );
    return data['message']?.toString() ?? 'Password updated.';
  }

  Future<RegistrationResult> register(Map<String, dynamic> body) async {
    final data = await _requestJson('POST', '/api/auth/register', body: body);
    if (data['requiresOtp'] == true) {
      return RegistrationResult(
        pendingApproval: false,
        otpChallenge: OtpChallengeResponse.fromJson(data),
        message: data['message']?.toString(),
      );
    }
    if (data['pendingApproval'] == true) {
      return RegistrationResult(
        pendingApproval: true,
        message: data['message']?.toString(),
        pendingUser: data['user'] is Map<String, dynamic>
            ? PublicUser.fromJson(data['user'] as Map<String, dynamic>)
            : null,
        compliance: data['compliance'] is Map<String, dynamic>
            ? RiderComplianceSummary.fromJson(
                data['compliance'] as Map<String, dynamic>,
              )
            : null,
        documents: (data['documents'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(RiderDocument.fromJson)
            .toList(),
      );
    }
    return RegistrationResult(
      pendingApproval: false,
      session: AuthSession.fromJson(data),
    );
  }

  Future<
    ({
      bool approved,
      RiderComplianceSummary compliance,
      List<RiderDocument> documents,
      PublicUser? user,
    })
  >
  checkLockedRiderCompliance({
    required String identifier,
    required String password,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/rider-compliance/status',
      body: {'identifier': identifier, 'password': password},
    );
    return (
      approved: data['approved'] == true,
      compliance: RiderComplianceSummary.fromJson(
        (data['compliance'] as Map<String, dynamic>?) ?? const {},
      ),
      documents: (data['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RiderDocument.fromJson)
          .toList(),
      user: data['user'] is Map<String, dynamic>
          ? PublicUser.fromJson(data['user'] as Map<String, dynamic>)
          : null,
    );
  }

  Future<
    ({
      String message,
      RiderComplianceSummary compliance,
      List<RiderDocument> documents,
    })
  >
  submitLockedRiderCompliance({
    required String identifier,
    required String password,
    required String docType,
    required String documentNumber,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/auth/rider-compliance/submit',
      body: {
        'identifier': identifier,
        'password': password,
        'docType': docType,
        'documentNumber': documentNumber,
      },
    );
    return (
      message: data['message']?.toString() ?? 'Document submitted.',
      compliance: RiderComplianceSummary.fromJson(
        (data['compliance'] as Map<String, dynamic>?) ?? const {},
      ),
      documents: (data['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RiderDocument.fromJson)
          .toList(),
    );
  }

  Future<AuthSession> me() async {
    final data = await _requestJson('GET', '/api/auth/me');
    return AuthSession.fromJson(data);
  }

  Future<AuthSession> updateProfile(Map<String, dynamic> body) async {
    final data = await _requestJson('PATCH', '/api/auth/profile', body: body);
    return AuthSession.fromJson(data);
  }

  // ==================== DISCOVERY & PASSENGER ====================

  Future<
    ({
      double distanceKm,
      List<NearbyDriverOption> options,
      bool fallbackUsed,
      int nearestCount,
    })
  >
  getNearbyDrivers({
    String? categoryId,
    required double pickupLat,
    required double pickupLng,
    required double destLat,
    required double destLng,
    required String rideMode,
    bool includeFallback = true,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/drivers/nearby',
      query: {
        'categoryId': categoryId ?? '',
        'pickupLat': pickupLat.toString(),
        'pickupLng': pickupLng.toString(),
        'destLat': destLat.toString(),
        'destLng': destLng.toString(),
        'rideMode': rideMode,
        'includeFallback': includeFallback ? 'true' : 'false',
      },
    );
    return (
      distanceKm: (data['distanceKm'] as num?)?.toDouble() ?? 0.0,
      options: (data['options'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NearbyDriverOption.fromJson)
          .toList(),
      fallbackUsed: data['fallbackUsed'] == true,
      nearestCount: (data['nearestCount'] as num?)?.toInt() ?? 0,
    );
  }

  Future<
    ({
      double distanceKm,
      int estimatedMinutes,
      FareBreakdown fareBreakdown,
      RideCategory category,
    })
  >
  estimateFare({
    required GeoPoint pickup,
    required GeoPoint destination,
    required String categoryId,
    required String rideMode,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/bookings/estimate',
      body: {
        'pickup': pickup.toJson(),
        'destination': destination.toJson(),
        'categoryId': categoryId,
        'rideMode': rideMode,
      },
    );
    return (
      distanceKm: (data['distanceKm'] as num?)?.toDouble() ?? 0.0,
      estimatedMinutes: (data['estimatedMinutes'] as num?)?.toInt() ?? 5,
      fareBreakdown: FareBreakdown.fromJson(
        (data['fareBreakdown'] as Map<String, dynamic>?) ?? const {},
      ),
      category: RideCategory.fromJson(
        (data['category'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<EnrichedBooking> createBooking(Map<String, dynamic> body) async {
    final data = await _requestJson('POST', '/api/bookings', body: body);
    return EnrichedBooking.fromJson(data);
  }

  Future<List<EnrichedBooking>> getMyBookings() async {
    final data = await _requestJson('GET', '/api/bookings/my');
    return (data['bookings'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(EnrichedBooking.fromJson)
        .toList();
  }

  Future<EnrichedBooking> cancelBooking(String id, String reason) async {
    final data = await _requestJson(
      'POST',
      '/api/bookings/$id/cancel',
      body: {'reason': reason},
    );
    return EnrichedBooking.fromJson(data);
  }

  Future<
    ({
      bool requiresGatewayConfirmation,
      PaymentRecord? payment,
      EnrichedBooking booking,
      double? walletBalance,
    })
  >
  payBooking(String id, String method) async {
    final data = await _requestJson(
      'POST',
      '/api/bookings/$id/pay',
      body: {'method': method},
    );
    return (
      requiresGatewayConfirmation: data['requiresGatewayConfirmation'] == true,
      payment: data['payment'] is Map<String, dynamic>
          ? PaymentRecord.fromJson(data['payment'] as Map<String, dynamic>)
          : null,
      booking: EnrichedBooking.fromJson(
        (data['booking'] as Map<String, dynamic>?) ?? const {},
      ),
      walletBalance: (data['walletBalance'] as num?)?.toDouble(),
    );
  }

  Future<
    ({
      PaymentRecord payment,
      String checkoutSessionId,
      String checkoutUrl,
      String mode,
      String message,
    })
  >
  startGcashCheckout(double amount) async {
    final data = await _requestJson(
      'POST',
      '/api/wallet/gcash-checkout',
      body: {'amount': amount},
    );
    return (
      payment: PaymentRecord.fromJson(
        (data['payment'] as Map<String, dynamic>?) ?? const {},
      ),
      checkoutSessionId: data['checkoutSessionId']?.toString() ?? '',
      checkoutUrl: data['checkoutUrl']?.toString() ?? '',
      mode: data['mode']?.toString() ?? 'live',
      message: data['message']?.toString() ?? 'Opening GCash Checkout...',
    );
  }

  Future<
    ({
      String status,
      bool credited,
      String? failureCode,
      String? failureReason,
      double walletBalance,
      PaymentRecord payment,
      String message,
    })
  >
  verifyGcashTopup(String paymentId) async {
    final data = await _requestJson(
      'GET',
      '/api/wallet/topup/$paymentId/verify',
    );
    return (
      status: data['status']?.toString() ?? 'pending_gateway',
      credited: data['credited'] == true,
      failureCode: data['failureCode']?.toString(),
      failureReason: data['failureReason']?.toString(),
      walletBalance: (data['walletBalance'] as num?)?.toDouble() ?? 0.0,
      payment: PaymentRecord.fromJson(
        (data['payment'] as Map<String, dynamic>?) ?? const {},
      ),
      message: data['message']?.toString() ?? '',
    );
  }

  Future<({String status, double walletBalance, String message})>
  cancelGcashTopup(String paymentId) async {
    final data = await _requestJson(
      'POST',
      '/api/wallet/topup/$paymentId/cancel',
    );
    return (
      status: data['status']?.toString() ?? 'cancelled',
      walletBalance: (data['walletBalance'] as num?)?.toDouble() ?? 0.0,
      message: data['message']?.toString() ?? 'Top-up cancelled.',
    );
  }

  Future<
    ({
      bool pendingVerification,
      bool credited,
      PaymentRecord payment,
      double walletBalance,
      String message,
    })
  >
  submitGcashTopup({
    required double amount,
    required String gcashReferenceNumber,
    required String proofImageUrl,
    String? gcashSenderName,
    String? gcashSenderNumber,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/wallet/topup',
      body: {
        'amount': amount,
        'gcashReferenceNumber': gcashReferenceNumber.trim(),
        'proofImageUrl': proofImageUrl.trim(),
        if (gcashSenderName != null && gcashSenderName.trim().isNotEmpty)
          'gcashSenderName': gcashSenderName.trim(),
        if (gcashSenderNumber != null && gcashSenderNumber.trim().isNotEmpty)
          'gcashSenderNumber': gcashSenderNumber.trim(),
      },
    );
    return (
      pendingVerification: data['pendingVerification'] == true,
      credited: data['credited'] == true,
      payment: PaymentRecord.fromJson(
        (data['payment'] as Map<String, dynamic>?) ?? const {},
      ),
      walletBalance: (data['walletBalance'] as num?)?.toDouble() ?? 0.0,
      message: data['message']?.toString() ?? 'GCash top-up submitted.',
    );
  }

  Future<({PaymentRecord payment, double walletBalance, String decision})>
  adminReviewGcashTopup(
    String paymentId, {
    required String decision,
    double? verifiedAmount,
    String? notes,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/wallet/topups/$paymentId/review',
      body: {
        'decision': decision,
        if (verifiedAmount != null) 'verifiedAmount': verifiedAmount,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return (
      payment: PaymentRecord.fromJson(
        (data['payment'] as Map<String, dynamic>?) ?? const {},
      ),
      walletBalance: (data['walletBalance'] as num?)?.toDouble() ?? 0.0,
      decision: data['decision']?.toString() ?? decision,
    );
  }

  Future<
    ({
      PaymentRecord payment,
      EnrichedBooking? booking,
      double? walletBalance,
    })
  >
  confirmGatewayPayment(
    String paymentId, {
    required String gatewayReference,
    required String authorizationCode,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/payments/$paymentId/confirm-gateway',
      body: {
        'gatewayReference': gatewayReference,
        'authorizationCode': authorizationCode,
      },
    );
    return (
      payment: PaymentRecord.fromJson(
        (data['payment'] as Map<String, dynamic>?) ?? const {},
      ),
      booking: data['booking'] is Map<String, dynamic>
          ? EnrichedBooking.fromJson(data['booking'] as Map<String, dynamic>)
          : null,
      walletBalance: (data['walletBalance'] as num?)?.toDouble(),
    );
  }

  Future<
    ({List<PaymentRecord> payments, List<TransactionRecord> transactions})
  >
  getMyPayments() async {
    final data = await _requestJson('GET', '/api/payments/my');
    return (
      payments: (data['payments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PaymentRecord.fromJson)
          .toList(),
      transactions: (data['transactions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TransactionRecord.fromJson)
          .toList(),
    );
  }

  Future<EnrichedBooking> rateBooking(
    String id, {
    required int stars,
    required String comment,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/bookings/$id/rate',
      body: {'stars': stars, 'comment': comment},
    );
    return EnrichedBooking.fromJson(data);
  }

  Future<SupportTicket> createSupportTicket({
    String? bookingId,
    required String category,
    required String subject,
    required String description,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/support/tickets',
      body: {
        if (bookingId != null && bookingId.isNotEmpty) 'bookingId': bookingId,
        'category': category,
        'subject': subject,
        'description': description,
      },
    );
    return SupportTicket.fromJson(data);
  }

  Future<List<SupportTicket>> getMyTickets() async {
    final data = await _requestJson('GET', '/api/support/tickets/my');
    return (data['tickets'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SupportTicket.fromJson)
        .toList();
  }

  // ==================== RIDER ====================

  Future<({bool isOnline, bool cooldownOverridden, RiderProfile riderProfile})>
  setRiderAvailability(
    bool isOnline, {
    bool? rulesAccepted,
    bool overrideCooldown = false,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/availability',
      body: {
        'isOnline': isOnline,
        if (rulesAccepted != null) 'rulesAccepted': rulesAccepted,
        if (overrideCooldown) 'overrideCooldown': true,
      },
    );
    return (
      isOnline: data['isOnline'] == true,
      cooldownOverridden: data['cooldownOverridden'] == true,
      riderProfile: RiderProfile.fromJson(
        (data['riderProfile'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<PasugoRecommendationsResponse> getPasugoRecommendations({
    double? lat,
    double? lng,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/pasugo/recommendations',
      query: {
        if (lat != null) 'lat': lat.toString(),
        if (lng != null) 'lng': lng.toString(),
      },
    );
    return PasugoRecommendationsResponse.fromJson(data);
  }

  Future<RiderLocation> updateRiderLocation({
    required double lat,
    required double lng,
    required double mapX,
    required double mapY,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/location',
      body: {'lat': lat, 'lng': lng, 'mapX': mapX, 'mapY': mapY},
    );
    return RiderLocation.fromJson(
      (data['currentLocation'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<RiderRequestsResponse> getRiderRequests() async {
    final data = await _requestJson('GET', '/api/rider/requests');
    return RiderRequestsResponse.fromJson(data);
  }

  Future<EnrichedBooking> acceptBooking(
    String id, {
    double? gpsLat,
    double? gpsLng,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/bookings/$id/accept',
      body: {
        if (gpsLat != null) 'gpsLat': gpsLat,
        if (gpsLng != null) 'gpsLng': gpsLng,
      },
    );
    return EnrichedBooking.fromJson(data);
  }

  Future<void> rejectBooking(String id) async {
    await _requestJson('POST', '/api/rider/bookings/$id/reject');
  }

  Future<EnrichedBooking> updateTripStatus(
    String id, {
    required String status,
    bool? confirmCompletion,
    bool? cashCollected,
    int? waitingMinutes,
    double? gpsLat,
    double? gpsLng,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/bookings/$id/status',
      body: {
        'status': status,
        if (confirmCompletion != null) 'confirmCompletion': confirmCompletion,
        if (cashCollected != null) 'cashCollected': cashCollected,
        if (waitingMinutes != null) 'waitingMinutes': waitingMinutes,
        if (gpsLat != null) 'gpsLat': gpsLat,
        if (gpsLng != null) 'gpsLng': gpsLng,
      },
    );
    return EnrichedBooking.fromJson(data);
  }

  Future<EnrichedBooking> riderCancelBooking(String id, String reason) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/bookings/$id/cancel',
      body: {'reason': reason},
    );
    return EnrichedBooking.fromJson(data);
  }

  Future<RiderEarningsResponse> getRiderEarnings() async {
    final data = await _requestJson('GET', '/api/rider/earnings');
    return RiderEarningsResponse.fromJson(data);
  }

  Future<String> uploadImage({
    required Uint8List bytes,
    String mimeType = 'image/jpeg',
    String purpose = 'document',
  }) async {
    final safeMime = mimeType.toLowerCase().contains('png')
        ? 'image/png'
        : (mimeType.toLowerCase().contains('webp') ? 'image/webp' : 'image/jpeg');
    final dataUrl = 'data:$safeMime;base64,${base64Encode(bytes)}';
    final data = await _requestJson(
      'POST',
      '/api/uploads/image',
      body: {'dataUrl': dataUrl, 'purpose': purpose},
    );
    return data['url']?.toString() ?? '';
  }

  Future<
    ({
      RiderProfile riderProfile,
      Vehicle vehicle,
      List<RiderDocument> documents,
      RiderComplianceSummary? compliance,
    })
  >
  submitRiderOnboarding({
    required String categoryId,
    required String vehicleMakeModel,
    required String plateNumber,
    required String vehicleColor,
    required String licenseNumber,
    required String govIdNumber,
    String? profilePhotoUrl,
    String? govIdPhotoUrl,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/onboarding',
      body: {
        'categoryId': categoryId,
        'vehicleMakeModel': vehicleMakeModel,
        'plateNumber': plateNumber,
        'vehicleColor': vehicleColor,
        'licenseNumber': licenseNumber,
        'govIdNumber': govIdNumber,
        if (profilePhotoUrl != null && profilePhotoUrl.isNotEmpty)
          'profilePhotoUrl': profilePhotoUrl,
        if (govIdPhotoUrl != null && govIdPhotoUrl.isNotEmpty)
          'govIdPhotoUrl': govIdPhotoUrl,
      },
    );
    return (
      riderProfile: RiderProfile.fromJson(
        (data['riderProfile'] as Map<String, dynamic>?) ?? const {},
      ),
      vehicle: Vehicle.fromJson(
        (data['vehicle'] as Map<String, dynamic>?) ?? const {},
      ),
      documents: (data['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RiderDocument.fromJson)
          .toList(),
      compliance: data['compliance'] is Map<String, dynamic>
          ? RiderComplianceSummary.fromJson(
              data['compliance'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  Future<
    ({
      String verificationStatus,
      List<RiderDocument> documents,
      RiderComplianceSummary? compliance,
    })
  >
  submitRiderDocument({
    required String docType,
    required String documentNumber,
    String? fileUrl,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rider/documents',
      body: {
        'docType': docType,
        'documentNumber': documentNumber,
        if (fileUrl != null && fileUrl.isNotEmpty) 'fileUrl': fileUrl,
      },
    );
    return (
      verificationStatus: data['verificationStatus']?.toString() ?? 'pending',
      documents: (data['documents'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RiderDocument.fromJson)
          .toList(),
      compliance: data['compliance'] is Map<String, dynamic>
          ? RiderComplianceSummary.fromJson(
              data['compliance'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  // ==================== NOTIFICATIONS ====================

  Future<List<NotificationRecord>> getNotifications() async {
    final data = await _requestJson('GET', '/api/notifications');
    return (data['notifications'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(NotificationRecord.fromJson)
        .toList();
  }

  Future<void> markNotificationsRead() async {
    await _requestJson('POST', '/api/notifications/read-all');
  }

  // ==================== ADMIN ====================

  Future<LiveFleetSnapshot> adminLiveFleet() async {
    final data = await _requestJson('GET', '/api/admin/live-fleet');
    return LiveFleetSnapshot.fromJson(data);
  }

  Future<AdminOverviewResponse> adminOverview() async {
    final data = await _requestJson('GET', '/api/admin/overview');
    return AdminOverviewResponse.fromJson(data);
  }

  Future<List<AdminUserItem>> adminUsers() async {
    final data = await _requestJson('GET', '/api/admin/users');
    return (data['users'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AdminUserItem.fromJson)
        .toList();
  }

  Future<PublicUser> adminUpdateUser(
    String id,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson('PATCH', '/api/admin/users/$id', body: body);
    return PublicUser.fromJson(
      (data['user'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> adminDeleteUser(String id) async {
    await _requestJson('DELETE', '/api/admin/users/$id');
  }

  Future<List<AdminRiderApplication>> adminRiderApplications() async {
    final data = await _requestJson('GET', '/api/admin/riders/applications');
    return (data['applications'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AdminRiderApplication.fromJson)
        .toList();
  }

  Future<void> adminReviewRider(
    String id, {
    required String decision,
    required String notes,
  }) async {
    await _requestJson(
      'POST',
      '/api/admin/riders/$id/review',
      body: {'decision': decision, 'notes': notes},
    );
  }

  Future<List<EnrichedBooking>> adminBookings() async {
    final data = await _requestJson('GET', '/api/admin/bookings');
    return (data['bookings'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(EnrichedBooking.fromJson)
        .toList();
  }

  Future<
    ({List<PaymentRecord> payments, List<TransactionRecord> transactions})
  >
  adminTransactions() async {
    final data = await _requestJson('GET', '/api/admin/transactions');
    return (
      payments: (data['payments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PaymentRecord.fromJson)
          .toList(),
      transactions: (data['transactions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TransactionRecord.fromJson)
          .toList(),
    );
  }

  Future<PaymentRecord> adminRefundPayment(String id) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/transactions/$id/refund',
    );
    return PaymentRecord.fromJson(
      (data['payment'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<FareRule> adminUpdateFareRules(Map<String, dynamic> body) async {
    final data = await _requestJson('PUT', '/api/admin/fare-rules', body: body);
    return FareRule.fromJson(
      (data['fareRule'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<RideCategory>> adminUpdateCategories(
    List<RideCategory> categories,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/categories',
      body: {'categories': categories.map((c) => c.toJson()).toList()},
    );
    return (data['categories'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RideCategory.fromJson)
        .toList();
  }

  Future<SystemSettings> adminUpdateSettings(Map<String, dynamic> body) async {
    final data = await _requestJson('PUT', '/api/admin/settings', body: body);
    return SystemSettings.fromJson(
      (data['settings'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<SupportTicket>> adminTickets() async {
    final data = await _requestJson('GET', '/api/admin/tickets');
    return (data['tickets'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SupportTicket.fromJson)
        .toList();
  }

  Future<SupportTicket> adminUpdateTicket(
    String id, {
    String? status,
    String? resolutionNotes,
  }) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/tickets/$id',
      body: {
        if (status != null) 'status': status,
        if (resolutionNotes != null) 'resolutionNotes': resolutionNotes,
      },
    );
    return SupportTicket.fromJson(
      (data['ticket'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<AuditLog>> adminAuditLogs() async {
    final data = await _requestJson('GET', '/api/admin/audit-logs');
    return (data['auditLogs'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AuditLog.fromJson)
        .toList();
  }

  Future<String> adminExportCsv() async {
    final uri = _uri('/api/admin/reports/export');
    final response = await _http
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        'CSV export failed (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    return response.body;
  }

  // ==================== GAMIFICATION, REWARDS & LEADERBOARDS ====================

  Future<GamificationDashboard> getMyGamification() async {
    final data = await _requestJson('GET', '/api/gamification/me');
    return GamificationDashboard.fromJson(data);
  }

  Future<({VoucherRedemption redemption, RewardAccount account})> redeemVoucher(
    String voucherId,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/gamification/vouchers/$voucherId/redeem',
    );
    return (
      redemption: VoucherRedemption.fromJson(
        (data['redemption'] as Map<String, dynamic>?) ?? const {},
      ),
      account: RewardAccount.fromJson(
        (data['account'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<VoucherRedemption> useRedeemedVoucher(String redemptionId) async {
    final data = await _requestJson(
      'POST',
      '/api/gamification/redemptions/$redemptionId/use',
    );
    return VoucherRedemption.fromJson(
      (data['redemption'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<LeaderboardResponse> getLeaderboard({
    required String role,
    required String category,
    String? monthKey,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/gamification/leaderboards',
      query: {
        'role': role,
        'category': category,
        if (monthKey != null && monthKey.isNotEmpty) 'monthKey': monthKey,
      },
    );
    return LeaderboardResponse.fromJson(data);
  }

  Future<List<MonthlyAward>> getMonthlyAwards() async {
    final data = await _requestJson('GET', '/api/gamification/awards');
    return (data['monthlyAwards'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MonthlyAward.fromJson)
        .toList();
  }

  // ==================== ADMIN GAMIFICATION ====================

  Future<AdminGamificationOverview> adminGamificationOverview() async {
    final data = await _requestJson('GET', '/api/admin/gamification/overview');
    return AdminGamificationOverview.fromJson(data);
  }

  Future<GamificationConfigModel> adminUpdateGamificationConfig(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/gamification/config',
      body: body,
    );
    return GamificationConfigModel.fromJson(
      (data['config'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<MembershipTier>> adminUpdateMembershipTiers(
    List<MembershipTier> tiers,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/gamification/tiers',
      body: {'tiers': tiers.map((t) => t.toJson()).toList()},
    );
    return (data['tiers'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MembershipTier.fromJson)
        .toList();
  }

  Future<RewardVoucher> adminCreateVoucher(Map<String, dynamic> body) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/gamification/vouchers',
      body: body,
    );
    return RewardVoucher.fromJson(
      (data['voucher'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<RewardVoucher> adminUpdateVoucher(
    String id,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/gamification/vouchers/$id',
      body: body,
    );
    return RewardVoucher.fromJson(
      (data['voucher'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<GamificationChallenge> adminCreateChallenge(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/gamification/challenges',
      body: body,
    );
    return GamificationChallenge.fromJson(
      (data['challenge'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<GamificationChallenge> adminUpdateChallenge(
    String id,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/gamification/challenges/$id',
      body: body,
    );
    return GamificationChallenge.fromJson(
      (data['challenge'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<({String monthKey, List<MonthlyAward> awards})>
  adminFinalizeMonthlyAwards({String? monthKey}) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/gamification/awards/finalize',
      body: {
        if (monthKey != null && monthKey.isNotEmpty) 'monthKey': monthKey,
      },
    );
    return (
      monthKey: data['monthKey']?.toString() ?? '',
      awards: (data['awards'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MonthlyAward.fromJson)
          .toList(),
    );
  }

  Future<void> adminReviewSuspiciousReward(
    String txId, {
    required String action,
  }) async {
    await _requestJson(
      'POST',
      '/api/admin/gamification/suspicious/$txId/review',
      body: {'action': action},
    );
  }

  Future<PublicUser> adminValidateRiderPhoto(String riderId) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/riders/$riderId/validate-photo',
    );
    return PublicUser.fromJson(
      (data['user'] as Map<String, dynamic>?) ?? const {},
    );
  }

  // ==================== PA-SUGO (BUY & DELIVER) ====================

  Future<({List<PasugoStore> stores, PasugoConfig config})>
  getPasugoDirectory({String? query, String? category}) async {
    final data = await _requestJson(
      'GET',
      '/api/pasugo/directory',
      query: {
        if (query != null && query.isNotEmpty) 'q': query,
        if (category != null && category.isNotEmpty) 'category': category,
      },
    );
    return (
      stores: (data['stores'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoStore.fromJson)
          .toList(),
      config: PasugoConfig.fromJson(
        (data['config'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<PasugoRequest> createPasugoRequest(Map<String, dynamic> body) async {
    final data = await _requestJson('POST', '/api/pasugo/requests', body: body);
    return PasugoRequest.fromJson(data);
  }

  Future<List<PasugoRequest>> getMyPasugoRequests() async {
    final data = await _requestJson('GET', '/api/pasugo/requests/my');
    return (data['requests'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PasugoRequest.fromJson)
        .toList();
  }

  Future<PasugoRequest> respondPasugoSubstitution(
    String requestId,
    String subId, {
    required bool approved,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/requests/$requestId/substitutions/$subId/respond',
      body: {'approved': approved},
    );
    return PasugoRequest.fromJson(data);
  }

  Future<PasugoRequest> confirmPasugoDelivery(String requestId) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/requests/$requestId/confirm-delivery',
    );
    return PasugoRequest.fromJson(data);
  }

  Future<PasugoRequest> cancelPasugoRequest(
    String requestId,
    String reason,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/requests/$requestId/cancel',
      body: {'reason': reason},
    );
    return PasugoRequest.fromJson(data);
  }

  Future<PasugoMessage> sendPasugoMessage(
    String requestId,
    String message,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/requests/$requestId/messages',
      body: {'message': message},
    );
    return PasugoMessage.fromJson(
      (data['message'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<
    ({
      bool verificationBlocked,
      List<PasugoRequest> availableRequests,
      List<PasugoRequest> myRequests,
    })
  >
  getRiderPasugoRequests() async {
    final data = await _requestJson('GET', '/api/pasugo/rider/requests');
    return (
      verificationBlocked: data['verificationBlocked'] == true,
      availableRequests:
          (data['availableRequests'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(PasugoRequest.fromJson)
              .toList(),
      myRequests: (data['myRequests'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PasugoRequest.fromJson)
          .toList(),
    );
  }

  Future<PasugoRequest> acceptPasugoRequest(String requestId) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/rider/requests/$requestId/accept',
    );
    return PasugoRequest.fromJson(data);
  }

  Future<void> declinePasugoRequest(String requestId) async {
    await _requestJson('POST', '/api/pasugo/rider/requests/$requestId/decline');
  }

  Future<PasugoRequest> updatePasugoStatus(
    String requestId, {
    required String status,
    String? note,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/rider/requests/$requestId/status',
      body: {'status': status, if (note != null && note.isNotEmpty) 'note': note},
    );
    return PasugoRequest.fromJson(data);
  }

  Future<PasugoRequest> reportPasugoUnavailable(
    String requestId,
    String itemId, {
    String? proposedName,
    double? proposedPrice,
    String? notes,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/rider/requests/$requestId/items/$itemId/unavailable',
      body: {
        if (proposedName != null && proposedName.isNotEmpty)
          'proposedName': proposedName,
        if (proposedPrice != null) 'proposedPrice': proposedPrice,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
    );
    return PasugoRequest.fromJson(data);
  }

  Future<PasugoRequest> submitPasugoReceipt(
    String requestId, {
    required String receiptImageUrl,
    required double actualPurchaseAmount,
    String? storeName,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/pasugo/rider/requests/$requestId/receipt',
      body: {
        'receiptImageUrl': receiptImageUrl,
        'actualPurchaseAmount': actualPurchaseAmount,
        if (storeName != null && storeName.isNotEmpty) 'storeName': storeName,
      },
    );
    return PasugoRequest.fromJson(data);
  }

  Future<AdminPasugoOverview> adminPasugoOverview({
    String? status,
    String? barangay,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/admin/pasugo/overview',
      query: {
        if (status != null && status.isNotEmpty && status != 'all')
          'status': status,
        if (barangay != null && barangay.isNotEmpty) 'barangay': barangay,
      },
    );
    return AdminPasugoOverview.fromJson(data);
  }

  Future<PasugoConfig> adminUpdatePasugoConfig(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/pasugo/config',
      body: body,
    );
    return PasugoConfig.fromJson(
      (data['config'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<PasugoRequest> adminVerifyPasugoReceipt(
    String requestId, {
    required bool verified,
    bool? discrepancyFlagged,
    String? adminNotes,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/pasugo/receipts/$requestId/verify',
      body: {
        'verified': verified,
        if (discrepancyFlagged != null)
          'discrepancyFlagged': discrepancyFlagged,
        if (adminNotes != null) 'adminNotes': adminNotes,
      },
    );
    return PasugoRequest.fromJson(data);
  }

  Future<PasugoRequest> adminRefundPasugoRequest(
    String requestId, {
    String notes = '',
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/pasugo/requests/$requestId/refund',
      body: {'notes': notes},
    );
    return PasugoRequest.fromJson(data);
  }

  Future<String> adminExportPasugoCsv() async {
    final uri = _uri('/api/admin/pasugo/reports/export');
    final response = await _http
        .get(uri, headers: _headers())
        .timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        'Pa-Sugo CSV export failed (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    return response.body;
  }

  // ==================== LIVE TAGOLOAN WEATHER ====================

  Future<WeatherUpdate> getCurrentWeather({bool refresh = false}) async {
    final data = await _requestJson(
      'GET',
      '/api/weather/current',
      query: {if (refresh) 'refresh': '1'},
    );
    return WeatherUpdate.fromJson(data);
  }

  // ==================== REAL-TIME MESSENGER (TEXT & PHOTO ONLY) ====================

  /// Builds an authenticated absolute URL for a private conversation photo attachment.
  String authorizedAttachmentUrl(String relativePath) {
    if (relativePath.isEmpty) return '';
    final full = relativePath.startsWith('http')
        ? relativePath
        : '$_baseUrl$relativePath';
    if (_token == null || _token!.isEmpty) return full;
    final sep = full.contains('?') ? '&' : '?';
    return '$full${sep}token=${Uri.encodeQueryComponent(_token!)}';
  }

  Future<
    ({
      List<ChatConversationModel> conversations,
      int totalUnread,
      MessengerConfigModel config,
    })
  >
  getMessengerConversations({
    String? search,
    bool includeArchived = false,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/messenger/conversations',
      query: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (includeArchived) 'includeArchived': '1',
      },
    );
    return (
      conversations: (data['conversations'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatConversationModel.fromJson)
          .toList(),
      totalUnread: (data['totalUnread'] as num?)?.toInt() ?? 0,
      config: MessengerConfigModel.fromJson(
        (data['config'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<ChatConversationModel> openMessengerByContext({
    required String contextType, // 'ride' | 'pasugo'
    required String contextId,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/messenger/conversations/context',
      body: {'contextType': contextType, 'contextId': contextId},
    );
    return ChatConversationModel.fromJson(
      (data['conversation'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<
    ({
      ChatConversationModel conversation,
      List<ChatMessageModel> messages,
      bool hasMore,
    })
  >
  getConversationMessages(
    String conversationId, {
    int limit = 80,
    String? beforeId,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/messenger/conversations/$conversationId/messages',
      query: {
        'limit': '$limit',
        if (beforeId != null && beforeId.isNotEmpty) 'beforeId': beforeId,
      },
    );
    return (
      conversation: ChatConversationModel.fromJson(
        (data['conversation'] as Map<String, dynamic>?) ?? const {},
      ),
      messages: (data['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatMessageModel.fromJson)
          .toList(),
      hasMore: data['hasMore'] == true,
    );
  }

  Future<({ChatMessageModel message, ChatConversationModel conversation})>
  sendMessengerMessage(
    String conversationId, {
    String? body,
    String? photoDataUrl,
    String? clientTempId,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/messenger/conversations/$conversationId/messages',
      body: {
        if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
        if (photoDataUrl != null && photoDataUrl.isNotEmpty)
          'photoDataUrl': photoDataUrl,
        if (clientTempId != null && clientTempId.isNotEmpty)
          'clientTempId': clientTempId,
      },
    );
    return (
      message: ChatMessageModel.fromJson(
        (data['message'] as Map<String, dynamic>?) ?? const {},
      ),
      conversation: ChatConversationModel.fromJson(
        (data['conversation'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<({ChatConversationModel conversation, List<String> readMessageIds})>
  markConversationRead(String conversationId) async {
    final data = await _requestJson(
      'POST',
      '/api/messenger/conversations/$conversationId/read',
    );
    return (
      conversation: ChatConversationModel.fromJson(
        (data['conversation'] as Map<String, dynamic>?) ?? const {},
      ),
      readMessageIds: (data['readMessageIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Future<ChatMessageModel> reactToMessage(
    String conversationId,
    String messageId,
    String reactionKey,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/messenger/conversations/$conversationId/messages/$messageId/react',
      body: {'reactionKey': reactionKey},
    );
    return ChatMessageModel.fromJson(
      (data['message'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<ChatConversationModel> updateConversationPreferences(
    String conversationId, {
    bool? muted,
    bool? archived,
    bool? notificationsEnabled,
  }) async {
    final data = await _requestJson(
      'PATCH',
      '/api/messenger/conversations/$conversationId/preferences',
      body: {
        if (muted != null) 'muted': muted,
        if (archived != null) 'archived': archived,
        if (notificationsEnabled != null)
          'notificationsEnabled': notificationsEnabled,
      },
    );
    return ChatConversationModel.fromJson(
      (data['conversation'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> reportConversation(
    String conversationId, {
    String? messageId,
    required String reason,
    String details = '',
  }) async {
    await _requestJson(
      'POST',
      '/api/messenger/conversations/$conversationId/report',
      body: {
        if (messageId != null && messageId.isNotEmpty) 'messageId': messageId,
        'reason': reason,
        'details': details,
      },
    );
  }

  // ==================== ADMIN MESSENGER MODERATION ====================

  Future<AdminMessengerOverview> adminMessengerOverview() async {
    final data = await _requestJson('GET', '/api/admin/messenger/overview');
    return AdminMessengerOverview.fromJson(data);
  }

  Future<({ChatConversationModel conversation, List<ChatMessageModel> messages})>
  adminInspectReportedConversation(
    String conversationId, {
    required String auditReason,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/messenger/conversations/$conversationId/inspect',
      body: {'auditReason': auditReason},
    );
    return (
      conversation: ChatConversationModel.fromJson(
        (data['conversation'] as Map<String, dynamic>?) ?? const {},
      ),
      messages: (data['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatMessageModel.fromJson)
          .toList(),
    );
  }

  Future<void> adminResolveMessageReport(
    String reportId, {
    required String status,
    String resolutionNotes = '',
    String actionOnReportedUser = 'none',
  }) async {
    await _requestJson(
      'PATCH',
      '/api/admin/messenger/reports/$reportId',
      body: {
        'status': status,
        'resolutionNotes': resolutionNotes,
        'actionOnReportedUser': actionOnReportedUser,
      },
    );
  }

  Future<MessengerConfigModel> adminUpdateMessengerConfig(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/messenger/config',
      body: body,
    );
    return MessengerConfigModel.fromJson(
      (data['config'] as Map<String, dynamic>?) ?? const {},
    );
  }

  // ==================== TAGOLOAN RUSH COMMUNITY OPERATIONS & DIRECTORIES ====================

  Future<RushDirectoryResponse> getRushDirectory() async {
    final data = await _requestJson('GET', '/api/rush/directory');
    return RushDirectoryResponse.fromJson(data);
  }

  Future<List<AnnouncementRecord>> getRushAnnouncements() async {
    final data = await _requestJson('GET', '/api/rush/announcements');
    return (data['announcements'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AnnouncementRecord.fromJson)
        .toList();
  }

  Future<RushServiceRequest> createRushRequest(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson('POST', '/api/rush/requests', body: body);
    return RushServiceRequest.fromJson(
      (data['request'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<RushServiceRequest>> getMyRushRequests() async {
    final data = await _requestJson('GET', '/api/rush/requests/my');
    return (data['requests'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RushServiceRequest.fromJson)
        .toList();
  }

  Future<List<RushServiceRequest>> getRiderRushRequests() async {
    final data = await _requestJson('GET', '/api/rush/rider/requests');
    return (data['requests'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(RushServiceRequest.fromJson)
        .toList();
  }

  Future<RushServiceRequest> respondToRushRequest(
    String requestId, {
    required String reportedBarangay,
    required String reportedLandmark,
    String? etaNote,
    String? message,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rush/rider/requests/$requestId/respond',
      body: {
        'reportedBarangay': reportedBarangay,
        'reportedLandmark': reportedLandmark,
        if (etaNote != null && etaNote.isNotEmpty) 'etaNote': etaNote,
        if (message != null && message.isNotEmpty) 'message': message,
      },
    );
    return RushServiceRequest.fromJson(
      (data['request'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<Map<String, dynamic>> reportRiderLocation({
    required String reportedBarangay,
    required String reportedLandmark,
    double? lat,
    double? lng,
    String locationSource = 'manual',
  }) async {
    return _requestJson(
      'POST',
      '/api/rush/rider/location-report',
      body: {
        'reportedBarangay': reportedBarangay,
        'reportedLandmark': reportedLandmark,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        'locationSource': locationSource,
      },
    );
  }

  Future<ChatConversationModel> openRushResponseChat(
    String requestId,
    String responseId,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/rush/requests/$requestId/responses/$responseId/chat',
    );
    return ChatConversationModel.fromJson(
      (data['conversation'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<RushServiceRequest> confirmRushRider(
    String requestId,
    String responseId,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/rush/requests/$requestId/confirm-rider',
      body: {'responseId': responseId},
    );
    return RushServiceRequest.fromJson(
      (data['request'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<RushServiceRequest> updateRushRequestStatus(
    String requestId, {
    required String status,
    String? note,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/rush/requests/$requestId/status',
      body: {'status': status, if (note != null && note.isNotEmpty) 'note': note},
    );
    return RushServiceRequest.fromJson(
      (data['request'] as Map<String, dynamic>?) ?? const {},
    );
  }

  // ==================== ADMIN TAGOLOAN RUSH COMMAND CENTER ====================

  Future<RushAdminOverview> getAdminRushOverview() async {
    final data = await _requestJson('GET', '/api/admin/rush/overview');
    return RushAdminOverview.fromJson(data);
  }

  Future<TerminalRecord> adminCreateTerminal(Map<String, dynamic> body) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/rush/terminals',
      body: body,
    );
    return TerminalRecord.fromJson(
      (data['terminal'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<TerminalRecord> adminUpdateTerminal(
    String id,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/rush/terminals/$id',
      body: body,
    );
    return TerminalRecord.fromJson(
      (data['terminal'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> adminDeleteTerminal(String id) async {
    await _requestJson('DELETE', '/api/admin/rush/terminals/$id');
  }

  Future<ServiceAreaRecord> adminUpdateServiceArea(
    String barangayId,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/rush/service-areas/$barangayId',
      body: body,
    );
    return ServiceAreaRecord.fromJson(
      (data['serviceArea'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<FarePolicyRecord> adminUpdateFarePolicy(
    String serviceType,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/rush/fare-policies/$serviceType',
      body: body,
    );
    return FarePolicyRecord.fromJson(
      (data['farePolicy'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<AnnouncementRecord> adminCreateAnnouncement(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/rush/announcements',
      body: body,
    );
    return AnnouncementRecord.fromJson(
      (data['announcement'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<AnnouncementRecord> adminUpdateAnnouncement(
    String id,
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PATCH',
      '/api/admin/rush/announcements/$id',
      body: body,
    );
    return AnnouncementRecord.fromJson(
      (data['announcement'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> adminDeleteAnnouncement(String id) async {
    await _requestJson('DELETE', '/api/admin/rush/announcements/$id');
  }

  Future<VerificationSourceRecord> adminUpsertVerificationSource(
    Map<String, dynamic> body, {
    String? existingId,
  }) async {
    final data = await _requestJson(
      existingId == null ? 'POST' : 'PATCH',
      existingId == null
          ? '/api/admin/rush/verification-sources'
          : '/api/admin/rush/verification-sources/$existingId',
      body: body,
    );
    return VerificationSourceRecord.fromJson(
      (data['record'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> adminUpdateRiderCredentials(
    String riderId,
    Map<String, dynamic> body,
  ) async {
    await _requestJson(
      'PATCH',
      '/api/admin/rush/riders/$riderId/credentials',
      body: body,
    );
  }

  // ==================== INTERACTIVE FIRST-TIME ONBOARDING & TUTORIALS ====================

  Future<OnboardingMeResponse> getMyOnboarding() async {
    final data = await _requestJson('GET', '/api/onboarding/me');
    return OnboardingMeResponse.fromJson(data);
  }

  Future<OnboardingProgressModel> updateOnboardingProgress(
    Map<String, dynamic> body,
  ) async {
    final data = await _requestJson(
      'PATCH',
      '/api/onboarding/progress',
      body: body,
    );
    return OnboardingProgressModel.fromJson(
      (data['progress'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<OnboardingProgressModel> resetOnboardingProgress() async {
    final data = await _requestJson('POST', '/api/onboarding/reset');
    return OnboardingProgressModel.fromJson(
      (data['progress'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<AdminOnboardingOverview> getAdminOnboardingConfig() async {
    final data = await _requestJson('GET', '/api/admin/onboarding/config');
    return AdminOnboardingOverview.fromJson(data);
  }

  Future<void> updateAdminOnboardingConfig(Map<String, dynamic> body) async {
    await _requestJson('PUT', '/api/admin/onboarding/config', body: body);
  }
}

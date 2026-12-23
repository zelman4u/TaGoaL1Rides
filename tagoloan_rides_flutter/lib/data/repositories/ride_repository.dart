import '../models/models.dart';
import '../services/api_client.dart';

/// Repository for bootstrap config, Pa-Ride bookings, nearby drivers, and live weather.
class RideRepository {
  RideRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;
  BootstrapConfig? _cachedConfig;
  WeatherUpdate? _cachedWeather;

  BootstrapConfig? get cachedConfig => _cachedConfig;
  WeatherUpdate? get cachedWeather => _cachedWeather;

  Future<BootstrapConfig> fetchBootstrapConfig({bool force = false}) async {
    if (!force && _cachedConfig != null) return _cachedConfig!;
    final cfg = await _api.getBootstrapConfig();
    _cachedConfig = cfg;
    return cfg;
  }

  Future<WeatherUpdate> fetchCurrentWeather({bool force = false}) async {
    if (!force && _cachedWeather != null) return _cachedWeather!;
    final latest = await _api.getCurrentWeather(refresh: force);
    _cachedWeather = latest;
    return latest;
  }

  Future<List<EnrichedBooking>> fetchPassengerBookings() => _api.getMyBookings();

  Future<RiderRequestsResponse> fetchRiderRequests() => _api.getRiderRequests();
}

import '../models/models.dart';
import '../services/api_client.dart';

/// Repository for Pa-Sugo Buy & Deliver directory, customer errands, and rider errands.
class PasugoRepository {
  PasugoRepository({required ApiClient api}) : _api = api;

  final ApiClient _api;
  List<PasugoStore>? _cachedStores;
  PasugoConfig? _cachedConfig;

  Future<({List<PasugoStore> stores, PasugoConfig config})> fetchDirectory({
    bool force = false,
  }) async {
    if (!force && _cachedStores != null && _cachedConfig != null) {
      return (stores: _cachedStores!, config: _cachedConfig!);
    }
    final res = await _api.getPasugoDirectory();
    _cachedStores = res.stores;
    _cachedConfig = res.config;
    return res;
  }

  Future<List<PasugoRequest>> fetchMyRequests() => _api.getMyPasugoRequests();

  Future<
    ({
      bool verificationBlocked,
      List<PasugoRequest> availableRequests,
      List<PasugoRequest> myRequests,
    })
  >
  fetchRiderRequests() => _api.getRiderPasugoRequests();
}

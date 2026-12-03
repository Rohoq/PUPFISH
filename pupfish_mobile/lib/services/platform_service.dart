import '../config/api_config.dart';
import 'api_client.dart';
import 'paginated_list.dart';

class PlatformService {
  PlatformService({ApiClient? client}) : _client = client ?? ApiClient.instance;
  final ApiClient _client;
  String get baseUrl => ApiConfig.baseUrl;
  Future<List<dynamic>> getPlatforms() => fetchPaginatedList(
    Uri.parse('$baseUrl/platforms/'),
    _client,
    authenticated: false,
  );
  Future<List<dynamic>> getUserPlatforms() =>
      fetchPaginatedList(Uri.parse('$baseUrl/user-platforms/'), _client);
  Future<void> addUserPlatform(int platformId) async => _client.data(
    'POST',
    Uri.parse('$baseUrl/user-platforms/'),
    body: {'platform': platformId},
    expectedStatus: 201,
  );
  Future<void> removeUserPlatform(int entryId) async => _client.data(
    'DELETE',
    Uri.parse('$baseUrl/user-platforms/$entryId/'),
    expectedStatus: 204,
  );
}

import '../config/api_config.dart';
import 'api_client.dart';

class AchievementService {
  AchievementService({ApiClient? client}) : _client = client ?? ApiClient.instance;

  final ApiClient _client;

  Future<Map<String, dynamic>> getAchievements() async =>
      Map<String, dynamic>.from(
        await _client.data('GET', Uri.parse('${ApiConfig.baseUrl}/achievements/')),
      );
}

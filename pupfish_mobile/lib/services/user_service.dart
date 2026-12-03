import '../config/api_config.dart';
import 'auth_service.dart';
import 'api_client.dart';
import 'api_error.dart' as api;

class UserService {
  UserService({ApiClient? client, AuthService? authService})
    : _client =
          client ??
          (authService == null
              ? ApiClient.instance
              : ApiClient(
                  accessToken: authService.getToken,
                  refreshToken: authService.refreshToken,
                )),
      _auth = authService ?? AuthService();
  final ApiClient _client;
  final AuthService _auth;

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    try {
      return await _client.data(
        method,
        Uri.parse(
          '${ApiConfig.baseUrl}/users/$path',
        ).replace(queryParameters: query),
        body: body,
        expectedStatus: method == 'DELETE'
            ? 204
            : method == 'POST'
            ? 201
            : 200,
      );
    } on api.ApiException catch (error) {
      throw UserServiceException(
        error.statusCode == 404
            ? 'Nie znaleziono użytkownika lub zaproszenia.'
            : error.message,
      );
    }
  }

  Future<Map<String, dynamic>> getProfile({int? userId}) async =>
      Map<String, dynamic>.from(
        await _request('GET', userId == null ? 'me/' : '$userId/'),
      );

  Future<Map<String, dynamic>> updateUsername(String username) async {
    final profile = Map<String, dynamic>.from(
      await _request('PATCH', 'me/', body: {'username': username.trim()}),
    );
    await _auth.saveUsername(profile['username'] as String);
    return profile;
  }

  Future<Map<String, dynamic>> getLibrary(int userId, {int page = 1}) async =>
      Map<String, dynamic>.from(
        await _request('GET', '$userId/library/', query: {'page': '$page'}),
      );

  Future<Map<String, dynamic>> searchUsers(
    String search, {
    int page = 1,
  }) async => Map<String, dynamic>.from(
    await _request('GET', '', query: {'search': search, 'page': '$page'}),
  );

  Future<Map<String, dynamic>> getFriends({
    String tab = 'accepted',
    int page = 1,
  }) async => Map<String, dynamic>.from(
    await _request(
      'GET',
      'friends/',
      query: {
        'page': '$page',
        'status': tab == 'accepted' ? 'accepted' : 'pending',
        if (tab != 'accepted') 'direction': tab,
      },
    ),
  );

  Future<void> sendFriendRequest(int userId) async {
    await _request('POST', '$userId/friendship/');
  }

  Future<void> acceptFriendRequest(int userId) async {
    await _request('PATCH', '$userId/friendship/', body: {'action': 'accept'});
  }

  Future<void> removeFriendship(int userId) async {
    await _request('DELETE', '$userId/friendship/');
  }
}

class UserServiceException extends api.ApiException {
  const UserServiceException(super.message);
}

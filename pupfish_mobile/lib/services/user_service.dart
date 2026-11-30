import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

class UserService {
  UserService({http.Client? client, AuthService? authService})
    : _client = client ?? http.Client(),
      _auth = authService ?? AuthService();

  final http.Client _client;
  final AuthService _auth;

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse(
      '${ApiConfig.baseUrl}/users/$path',
    ).replace(queryParameters: query);
    Future<http.Response> send(String? token) async {
      final request = http.Request(method, uri)
        ..headers.addAll({
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        });
      if (body != null) request.body = jsonEncode(body);
      return http.Response.fromStream(await _client.send(request));
    }

    var response = await send(await _auth.getToken());
    if (response.statusCode == 401) {
      final token = await _auth.refreshToken();
      if (token != null) response = await send(token);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    }
    var message = response.statusCode == 404
        ? 'Nie znaleziono użytkownika lub zaproszenia.'
        : 'Nie udało się wykonać operacji. Spróbuj ponownie.';
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map && data.isNotEmpty) {
        final error = data['detail'] ?? data.values.first;
        message = error is List ? error.join(' ') : error.toString();
      }
    } catch (_) {}
    throw UserServiceException(message);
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

class UserServiceException implements Exception {
  const UserServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}
